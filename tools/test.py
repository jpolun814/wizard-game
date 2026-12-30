"""Unified parallel test runner for wizard-game.

Usage:
    python tools/test.py                  full suite (parallel across up to 6 cores)
    python tools/test.py --fast           static (the tools' own tests with it) + lint + unit/audit
    python tools/test.py --layer scene    one layer (static|lint|unit|scene|net|soak)
    python tools/test.py --seed 2         seed for soak jobs (default 1)
    python tools/test.py soak             substring filter on job names
"""

import argparse
import concurrent.futures
import functools
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from pathlib import Path

from godot_path import find_godot

ROOT = Path(__file__).resolve().parent.parent
ERROR_PATTERNS = re.compile(r"\b(?:SCRIPT ERROR|Parse Error|ERROR:)")
IGNORE_FILE = ROOT / "tests" / "engine_error_ignore.txt"
LOG_DIR = ROOT / "reports" / "test_logs"  # the last run's logs, written over by the next (Git ignores reports/)
CRASH_DIR = ROOT / "reports" / "crashed_logs"  # logs from crashed runs, kept across runs (#423)
NET_CHECK_SCENE = "res://tests/net/net_client_check.tscn"
SOAK_A_BIOMES = "graveyard,mountains,ashlands,castle,portals"
SOAK_B_BIOMES = "jungle,underground,ocean,sky"
SOAK_A_LIST = SOAK_A_BIOMES.split(",")
SOAK_B_LIST = SOAK_B_BIOMES.split(",")
NET_CLIENT_TIMEOUT = 150  # seconds the network check's client is given
SCRIPT_BUDGETS = {"audit": 3.0, "unit": 3.0, "scene": 8.0}  # seconds per script before warning


@dataclass
class JobResult:
    name: str
    layer: str
    passed: bool
    duration: float
    summary: str
    log_path: Path | None = None
    script_times: list[tuple[str, str, float]] = field(default_factory=list)


def _script_bucket(script_name: str) -> str:
    if script_name.startswith("tests/audit/"):
        return "audit"
    if script_name.startswith("tests/unit/"):
        return "unit"
    return "scene"


def parse_junit_times(xml_path: Path) -> list[tuple[str, str, float]]:
    if not xml_path.exists():
        return []
    try:
        root = ET.parse(xml_path).getroot()
    except ET.ParseError:
        return []
    times: list[tuple[str, str, float]] = []
    for ts in root.findall("testsuite"):
        sname = ts.attrib.get("name", "")
        if not sname:
            continue
        try:
            stime = float(ts.attrib.get("time", 0.0))
        except ValueError:
            continue
        times.append((sname, _script_bucket(sname), stime))
    return times


def load_ignore_patterns() -> list[str]:
    if not IGNORE_FILE.exists():
        return []
    out: list[str] = []
    for line in IGNORE_FILE.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if stripped and not stripped.startswith("#"):
            out.append(stripped)
    return out


def find_engine_errors(text: str, ignores: list[str]) -> list[str]:
    hits: list[str] = []
    for line in text.splitlines():
        if not ERROR_PATTERNS.search(line):
            continue
        if any(pat in line for pat in ignores):
            continue
        hits.append(line.strip())
    return hits


def _is_crash_exit(code: int) -> bool:
    """True for signal exits (< 0) and Windows NTSTATUS crash codes (>= 0xC0000000, e.g. heap corruption)."""
    return code < 0 or code >= 0xC0000000


def _keep_crash_log(name: str, exit_code: int, log_path: Path, crash_dir: Path = CRASH_DIR) -> Path | None:
    """Copy a crashed job's log to a folder the next run does not overwrite (#423)."""
    if not log_path.exists():
        return None
    crash_dir.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%d_%H%M%S")
    dest = crash_dir / f"{stamp}_{name}_exit{exit_code}.log"
    shutil.copy2(log_path, dest)
    return dest


def isolated_env(run_dir: Path, job_name: str, extra: dict[str, str] | None = None) -> dict[str, str]:
    job_dir = run_dir / job_name
    appdata = job_dir / "appdata"
    xdg_data = job_dir / "xdg_data"
    xdg_config = job_dir / "xdg_config"
    xdg_cache = job_dir / "xdg_cache"
    for d in (appdata, xdg_data, xdg_config, xdg_cache):
        d.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["APPDATA"] = str(appdata)
    env["LOCALAPPDATA"] = str(appdata)
    env["XDG_DATA_HOME"] = str(xdg_data)
    env["XDG_CONFIG_HOME"] = str(xdg_config)
    env["XDG_CACHE_HOME"] = str(xdg_cache)
    if extra:
        env.update(extra)
    return env


def timeout_text(exc: subprocess.TimeoutExpired) -> str:
    """What a program that ran out of time had written. Each stream may be None, or bytes even when text was asked for (Linux)."""
    return "".join(
        part.decode("utf-8", "replace") if isinstance(part, bytes) else part or ""
        for part in (exc.stdout, exc.stderr)
    )


def pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return int(sock.getsockname()[1])


def run_static(log_dir: Path) -> JobResult:
    started = time.perf_counter()
    sys.path.insert(0, str(ROOT / "tools"))
    import test_static

    failed, results = test_static.run_all(ROOT)
    lines: list[str] = []
    for name, errs in results:
        if errs:
            lines.append(f"FAIL static/{name} ({len(errs)} issues)")
            lines.extend(f"  {e}" for e in errs[:20])
        else:
            lines.append(f"PASS static/{name}")
    log_path = log_dir / "static.log"
    log_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    summary = f"{len(results) - failed}/{len(results)} checks passed"
    if failed:
        bad = [n for n, errs in results if errs]
        summary += f" (failed: {', '.join(bad)})"
    return JobResult("static", "static", failed == 0, time.perf_counter() - started, summary, log_path)


def run_lint(log_dir: Path) -> JobResult:
    started = time.perf_counter()
    log_path = log_dir / "lint.log"
    cmd = ["uv", "run", "--isolated", "--with", "gdtoolkit", "gdlint", "scripts/", "tests/"]
    try:
        proc = subprocess.run(
            cmd, cwd=ROOT, capture_output=True, text=True, timeout=120, encoding="utf-8", errors="replace"
        )
    except (FileNotFoundError, subprocess.TimeoutExpired) as exc:
        log_path.write_text(str(exc), encoding="utf-8")
        return JobResult("lint", "lint", False, time.perf_counter() - started, str(exc), log_path)
    combined = proc.stdout + proc.stderr
    log_path.write_text(combined, encoding="utf-8")
    err_lines = [ln for ln in combined.splitlines() if ": Error:" in ln]
    test_errs = [ln for ln in err_lines if ln.replace("\\", "/").startswith("tests/")]
    if proc.returncode == 0:
        summary = "0 lint errors (scripts/ and tests/)"
    else:
        summary = f"{len(err_lines)} errors ({len(test_errs)} in tests/)"
    return JobResult("lint", "lint", proc.returncode == 0, time.perf_counter() - started, summary, log_path)


def run_tools(run_dir: Path, log_dir: Path) -> JobResult:
    """The unit tests of the Python tools (tools/tests), which run on small logs made in temporary folders."""
    started = time.perf_counter()
    log_path = log_dir / "tools.log"
    cmd = ["uv", "run", "--isolated", "--with", "zstandard", "python", "-B", "-m", "unittest", "discover", "-s", "tools/tests"]
    try:
        proc = subprocess.run(
            cmd, cwd=ROOT, env=isolated_env(run_dir, "tools"), capture_output=True, text=True,
            timeout=120, encoding="utf-8", errors="replace",
        )
    except (FileNotFoundError, subprocess.TimeoutExpired) as exc:
        text = f"{exc}\n" + (timeout_text(exc) if isinstance(exc, subprocess.TimeoutExpired) else "")
        log_path.write_text(text, encoding="utf-8")
        return JobResult("tools", "static", False, time.perf_counter() - started, str(exc), log_path)
    combined = proc.stdout + proc.stderr
    log_path.write_text(combined, encoding="utf-8")
    ran = re.search(r"^Ran (\d+) test", combined, re.M)
    summary = f"{ran.group(1)} tool tests run" if ran else "no tool tests ran"
    passed = proc.returncode == 0 and ran is not None
    return JobResult("tools", "static", passed, time.perf_counter() - started, summary, log_path)


def dealt_out(folder: str, ways: int) -> list[list[str]]:
    """The test files under a folder (from the project's root), dealt out in turn to so many jobs. A
    new file is in one of them without being named anywhere."""
    files = sorted(path.relative_to(ROOT).as_posix() for path in (ROOT / folder).rglob("test_*.gd"))
    return [files[k::ways] for k in range(ways)]


def run_gut(
    name: str, layer: str, godot: str, files: list[str], run_dir: Path, log_dir: Path,
    ignores: list[str], timeout: int = 180
) -> JobResult:
    started = time.perf_counter()
    log_path = log_dir / f"{name}.log"
    env = isolated_env(run_dir, name)
    xml_path = run_dir / name / "junit.xml"
    cmd = [
        godot, "--headless", "--fixed-fps", "60", "--path", str(ROOT),
        # (no config file: with it, its folders are run as well as the files named)
        "-s", "res://addons/gut/gut_cmdln.gd", "-gconfig=", "-glog=1",
        "-gtest=" + ",".join(f"res://{file}" for file in files),
        f"-gjunit_xml_file={xml_path}", "-gexit",
    ]
    try:
        proc = subprocess.run(
            cmd, cwd=ROOT, env=env, capture_output=True, text=True,
            timeout=timeout, encoding="utf-8", errors="replace",
        )
    except subprocess.TimeoutExpired as exc:
        log_path.write_text(timeout_text(exc), encoding="utf-8")
        return JobResult(name, layer, False, time.perf_counter() - started, f"timeout after {timeout}s", log_path)
    combined = proc.stdout + proc.stderr
    log_path.write_text(combined, encoding="utf-8")
    eng_errs = find_engine_errors(combined, ignores)
    m_tests = re.search(r"Tests\s+(\d+)", combined)
    m_pass = re.search(r"Passing Tests\s+(\d+)", combined)
    m_fail = re.search(r"Failing Tests\s+(\d+)", combined)
    detail = ""
    if m_tests and m_pass:
        detail = f"{m_pass.group(1)}/{m_tests.group(1)} passed"
    elif m_fail:
        detail = f"{m_fail.group(1)} failed"
    passed = proc.returncode == 0 and not eng_errs
    if not passed:
        if eng_errs:
            detail = f"{detail}; {len(eng_errs)} engine/script errors (first: {eng_errs[0][:90]})"
        elif proc.returncode != 0:
            detail = f"{detail or 'failed'} (exit {proc.returncode})"
        if _is_crash_exit(proc.returncode):
            saved = _keep_crash_log(name, proc.returncode, log_path)
            if saved is not None:
                detail = f"{detail}; crash log saved: {saved}"
    return JobResult(
        name, layer, passed, time.perf_counter() - started, detail or "ok", log_path,
        parse_junit_times(xml_path),
    )


def _wait_for_server_ready(log_path: Path, proc: subprocess.Popen, ready: str, timeout: float = 30.0) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            return False
        if log_path.exists():
            content = log_path.read_text(encoding="utf-8", errors="replace")
            if ready in content:
                return True
        time.sleep(0.2)
    return False


def _stop_process(proc: subprocess.Popen | None) -> None:
    if proc is None or proc.poll() is not None:
        return
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=5)


def _run_net_pair(
    godot: str, run_dir: Path, log_dir: Path, ignores: list[str],
    name: str, serve: list[str], ready: str, roles: tuple[str, str],
) -> tuple[list[str], str]:
    """One machine that serves and one that joins it, on this computer. Returns what went wrong
    (nothing when all went well) and the two logs. A role is the check's NET_CHECK_ROLE; a
    serving machine with a role runs the check too, and must pass it and end by itself."""
    port = pick_free_port()
    srv_log = log_dir / f"{name}_server.log"
    cli_log = log_dir / f"{name}_client.log"
    srv_env = isolated_env(run_dir, f"{name}_server", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": roles[0]})
    cli_env = isolated_env(run_dir, f"{name}_client", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": roles[1]})
    srv_proc: subprocess.Popen | None = None
    problems: list[str] = []
    cli_text = ""
    srv_exit: int | None = None
    try:
        with srv_log.open("w", encoding="utf-8", errors="replace") as sf:
            srv_proc = subprocess.Popen(
                # No --fixed-fps here: NetInput.Gate uses wall-clock msec, and the server sets max_fps=60.
                [godot, "--headless", "--path", str(ROOT), *serve],
                cwd=ROOT, env=srv_env, stdout=sf, stderr=subprocess.STDOUT, text=True,
            )
            if not _wait_for_server_ready(srv_log, srv_proc, ready, timeout=30.0):
                problems.append("server did not become ready within 30s")
            else:
                cli_proc = subprocess.run(
                    [godot, "--headless", "--path", str(ROOT), NET_CHECK_SCENE],
                    cwd=ROOT, env=cli_env, capture_output=True, text=True,
                    timeout=NET_CLIENT_TIMEOUT, encoding="utf-8", errors="replace",
                )
                cli_text = cli_proc.stdout + cli_proc.stderr
                if "NET_CHECK PASS" not in cli_text:
                    problems.append("missing NET_CHECK PASS")
                if cli_proc.returncode != 0:
                    problems.append(f"client exit {cli_proc.returncode}")
                if roles[0]:
                    srv_exit = srv_proc.wait(timeout=NET_CLIENT_TIMEOUT)
    except subprocess.TimeoutExpired as exc:
        problems.append(f"client timeout ({NET_CLIENT_TIMEOUT}s)")
        cli_text = cli_text or timeout_text(exc)
    finally:
        _stop_process(srv_proc)

    srv_text = srv_log.read_text(encoding="utf-8", errors="replace") if srv_log.exists() else ""
    cli_log.write_text(cli_text, encoding="utf-8")
    if srv_exit is not None and (srv_exit != 0 or "NET_CHECK PASS" not in srv_text):
        problems.append(f"the host's own check failed (exit {srv_exit})")
    for who, text in (("server", srv_text), ("client", cli_text)):
        errs = find_engine_errors(text, ignores)
        if errs:
            problems.append(f"{len(errs)} {who} errors")
    logs = f"=== {name} SERVER (port {port}) ===\n{srv_text}\n=== {name} CLIENT ===\n{cli_text}"
    return problems, logs


def _run_net_seat_shift(
    godot: str, run_dir: Path, log_dir: Path, ignores: list[str],
) -> tuple[list[str], str]:
    """Two real clients join a dedicated server's Lab: Seat0 disconnects, Seat1 must shift to
    Seat0 with no ghost nodes, then enter World 1 cleanly (#475)."""
    port = pick_free_port()
    srv_log = log_dir / "net_shift_server.log"
    a_log = log_dir / "net_shift_a.log"
    b_log = log_dir / "net_shift_b.log"
    srv_env = isolated_env(run_dir, "net_shift_server", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": ""})
    a_env = isolated_env(run_dir, "net_shift_a", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": "seat_shift_leave"})
    b_env = isolated_env(run_dir, "net_shift_b", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": "seat_shift_stay"})
    srv_proc: subprocess.Popen | None = None
    a_proc: subprocess.Popen | None = None
    b_proc: subprocess.Popen | None = None
    problems: list[str] = []
    try:
        with (
            srv_log.open("w", encoding="utf-8", errors="replace") as sf,
            a_log.open("w", encoding="utf-8", errors="replace") as af,
            b_log.open("w", encoding="utf-8", errors="replace") as bf,
        ):
            srv_proc = subprocess.Popen(
                [godot, "--headless", "--path", str(ROOT), "--", "--netserver", "--seed=7"],
                cwd=ROOT, env=srv_env, stdout=sf, stderr=subprocess.STDOUT, text=True,
            )
            if not _wait_for_server_ready(srv_log, srv_proc, "server: waiting for wizards on port", timeout=30.0):
                problems.append("shift server did not become ready within 30s")
            else:
                a_proc = subprocess.Popen(
                    [godot, "--headless", "--path", str(ROOT), NET_CHECK_SCENE],
                    cwd=ROOT, env=a_env, stdout=af, stderr=subprocess.STDOUT, text=True,
                )
                if not _wait_for_log_line(srv_log, "server: 1 in the room", timeout=30.0):
                    problems.append("client A did not enter room within 30s")
                else:
                    b_proc = subprocess.Popen(
                        [godot, "--headless", "--path", str(ROOT), NET_CHECK_SCENE],
                        cwd=ROOT, env=b_env, stdout=bf, stderr=subprocess.STDOUT, text=True,
                    )
                    a_exit = a_proc.wait(timeout=NET_CLIENT_TIMEOUT)
                    b_exit = b_proc.wait(timeout=NET_CLIENT_TIMEOUT)
                    a_now = a_log.read_text(encoding="utf-8", errors="replace") if a_log.exists() else ""
                    b_now = b_log.read_text(encoding="utf-8", errors="replace") if b_log.exists() else ""
                    if "NET_CHECK PASS" not in a_now or a_exit != 0:
                        problems.append(f"shift client A failed (exit {a_exit})")
                    if "NET_CHECK PASS" not in b_now or b_exit != 0:
                        problems.append(f"shift client B failed (exit {b_exit})")
    except subprocess.TimeoutExpired:
        problems.append(f"shift timeout ({NET_CLIENT_TIMEOUT}s)")
    finally:
        _stop_process(a_proc)
        _stop_process(b_proc)
        _stop_process(srv_proc)

    srv_text = srv_log.read_text(encoding="utf-8", errors="replace") if srv_log.exists() else ""
    a_text = a_log.read_text(encoding="utf-8", errors="replace") if a_log.exists() else ""
    b_text = b_log.read_text(encoding="utf-8", errors="replace") if b_log.exists() else ""
    for who, text in (("shift server", srv_text), ("shift client A", a_text), ("shift client B", b_text)):
        errs = find_engine_errors(text, ignores)
        if errs:
            problems.append(f"{len(errs)} {who} errors")
    logs = (
        f"=== net_shift SERVER (port {port}) ===\n{srv_text}"
        f"\n=== net_shift CLIENT A ===\n{a_text}"
        f"\n=== net_shift CLIENT B ===\n{b_text}"
    )
    return problems, logs


def _wait_for_log_line(log_path: Path, needle: str, timeout: float = 30.0) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if log_path.exists() and needle in log_path.read_text(encoding="utf-8", errors="replace"):
            return True
        time.sleep(0.2)
    return False


def _run_net_world_pair(
    godot: str, run_dir: Path, log_dir: Path, ignores: list[str],
) -> tuple[list[str], str]:
    """Two real clients enter World 1 together on a dedicated server: checks uniform Seat<k>
    naming, Reveal/ask_insight safety, live telemetry, and clean disconnect (#475 Phase E)."""
    port = pick_free_port()
    srv_log = log_dir / "net_world_pair_server.log"
    a_log = log_dir / "net_world_pair_a.log"
    b_log = log_dir / "net_world_pair_b.log"
    srv_env = isolated_env(run_dir, "net_wp_server", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": ""})
    a_env = isolated_env(run_dir, "net_wp_a", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": "world_pair"})
    b_env = isolated_env(run_dir, "net_wp_b", {"WIZARD_PORT": str(port), "NET_CHECK_ROLE": "world_pair"})
    srv_proc: subprocess.Popen | None = None
    a_proc: subprocess.Popen | None = None
    b_proc: subprocess.Popen | None = None
    problems: list[str] = []
    try:
        with (
            srv_log.open("w", encoding="utf-8", errors="replace") as sf,
            a_log.open("w", encoding="utf-8", errors="replace") as af,
            b_log.open("w", encoding="utf-8", errors="replace") as bf,
        ):
            srv_proc = subprocess.Popen(
                [godot, "--headless", "--path", str(ROOT), "--", "--netserver", "--seed=7"],
                cwd=ROOT, env=srv_env, stdout=sf, stderr=subprocess.STDOUT, text=True,
            )
            if not _wait_for_server_ready(srv_log, srv_proc, "server: waiting for wizards on port", timeout=30.0):
                problems.append("world_pair server did not become ready within 30s")
            else:
                a_proc = subprocess.Popen(
                    [godot, "--headless", "--path", str(ROOT), NET_CHECK_SCENE],
                    cwd=ROOT, env=a_env, stdout=af, stderr=subprocess.STDOUT, text=True,
                )
                if not _wait_for_log_line(srv_log, "server: 1 in the room", timeout=30.0):
                    problems.append("world_pair client A did not enter room within 30s")
                else:
                    b_proc = subprocess.Popen(
                        [godot, "--headless", "--path", str(ROOT), NET_CHECK_SCENE],
                        cwd=ROOT, env=b_env, stdout=bf, stderr=subprocess.STDOUT, text=True,
                    )
                    a_exit = a_proc.wait(timeout=NET_CLIENT_TIMEOUT)
                    b_exit = b_proc.wait(timeout=NET_CLIENT_TIMEOUT)
                    a_now = a_log.read_text(encoding="utf-8", errors="replace") if a_log.exists() else ""
                    b_now = b_log.read_text(encoding="utf-8", errors="replace") if b_log.exists() else ""
                    if "NET_CHECK PASS" not in a_now or a_exit != 0:
                        problems.append(f"world_pair client A failed (exit {a_exit})")
                    if "NET_CHECK PASS" not in b_now or b_exit != 0:
                        problems.append(f"world_pair client B failed (exit {b_exit})")
    except subprocess.TimeoutExpired:
        problems.append(f"world_pair timeout ({NET_CLIENT_TIMEOUT}s)")
    finally:
        _stop_process(a_proc)
        _stop_process(b_proc)
        _stop_process(srv_proc)

    srv_text = srv_log.read_text(encoding="utf-8", errors="replace") if srv_log.exists() else ""
    a_text = a_log.read_text(encoding="utf-8", errors="replace") if a_log.exists() else ""
    b_text = b_log.read_text(encoding="utf-8", errors="replace") if b_log.exists() else ""
    for who, text in (("world_pair server", srv_text), ("world_pair client A", a_text), ("world_pair client B", b_text)):
        errs = find_engine_errors(text, ignores)
        if errs:
            problems.append(f"{len(errs)} {who} errors")
    logs = (
        f"=== net_world_pair SERVER (port {port}) ===\n{srv_text}"
        f"\n=== net_world_pair CLIENT A ===\n{a_text}"
        f"\n=== net_world_pair CLIENT B ===\n{b_text}"
    )
    return problems, logs


def run_net(godot: str, run_dir: Path, log_dir: Path, ignores: list[str]) -> JobResult:
    started = time.perf_counter()
    combined_log = log_dir / "net.log"
    dedicated, first = _run_net_pair(
        godot, run_dir, log_dir, ignores, "net", ["--", "--netserver", "--seed=7"],
        "server: waiting for wizards on port", ("", ""),
    )
    if dedicated:
        problems = dedicated
        combined_log.write_text(first, encoding="utf-8")
    else:
        shifted, second = _run_net_seat_shift(godot, run_dir, log_dir, ignores)
        if shifted:
            problems = shifted
            combined_log.write_text(f"{first}\n{second}", encoding="utf-8")
        else:
            paired, third = _run_net_world_pair(godot, run_dir, log_dir, ignores)
            problems = paired
            combined_log.write_text(f"{first}\n{second}\n{third}", encoding="utf-8")
    summary = "; ".join(problems) or "dedicated server + 2-client seat shift + 2-client World 1 pair on ENet loopback, 0 errors"
    return JobResult("net", "net", not problems, time.perf_counter() - started, summary, combined_log)


def run_soak(
    name: str, godot: str, biomes: list[str], seed: int, collapse_last: bool,
    run_dir: Path, log_dir: Path, ignores: list[str], brawl: bool = False, timeout: int = 180,
) -> JobResult:
    started = time.perf_counter()
    log_path = log_dir / f"{name}.log"
    env = isolated_env(run_dir, name)
    cmd = [
        godot, "--headless", "--fixed-fps", "60", "--path", str(ROOT),
        "res://tests/soak/biome_soak.tscn", "--",
        f"biomes={','.join(biomes)}",
        f"seed={seed}",
        "seconds=9",
        "players=4",
        "width=0.45",
        f"collapse_last={'1' if collapse_last else '0'}",
        f"brawl={'1' if brawl else '0'}",
    ]
    try:
        proc = subprocess.run(
            cmd, cwd=ROOT, env=env, capture_output=True, text=True,
            timeout=timeout, encoding="utf-8", errors="replace",
        )
    except subprocess.TimeoutExpired as exc:
        log_path.write_text(timeout_text(exc), encoding="utf-8")
        return JobResult(name, "soak", False, time.perf_counter() - started, f"timeout after {timeout}s", log_path)
    combined = proc.stdout + proc.stderr
    log_path.write_text(combined, encoding="utf-8")
    eng_errs = find_engine_errors(combined, ignores)
    ok_biomes = re.findall(r"SOAK_BIOME OK (\S+)", combined)
    missing = [b for b in biomes if b not in ok_biomes]
    has_pass = "SOAK PASS" in combined
    brawl_ok = (not brawl) or ("SOAK_BRAWL OK" in combined)
    passed = proc.returncode == 0 and has_pass and brawl_ok and not missing and not eng_errs
    if passed:
        summary = f"{len(ok_biomes)}/{len(biomes)} biomes ok (seed {seed})"
        if brawl:
            brawl_match = re.search(r"SOAK_BRAWL OK .*?casts=(\d+)", combined)
            if brawl_match:
                summary += f", brawl {brawl_match.group(1)} casts"
    else:
        parts: list[str] = []
        if missing:
            parts.append(f"missing biomes: {', '.join(missing)}")
        if not brawl_ok:
            parts.append("missing SOAK_BRAWL OK")
        if eng_errs:
            parts.append(f"{len(eng_errs)} engine/script errors (first: {eng_errs[0][:90]})")
        if not has_pass:
            parts.append("missing SOAK PASS")
        if proc.returncode != 0:
            parts.append(f"exit {proc.returncode}")
            if _is_crash_exit(proc.returncode):
                saved = _keep_crash_log(name, proc.returncode, log_path)
                if saved is not None:
                    parts.append(f"crash log saved: {saved}")
        summary = "; ".join(parts)
    return JobResult(name, "soak", passed, time.perf_counter() - started, summary, log_path)


def build_jobs(
    godot: str, run_dir: Path, log_dir: Path, ignores: list[str], seed: int
) -> list[tuple[str, str, callable]]:
    def gut_jobs(name: str, layer: str, folder: str, ways: int) -> list[tuple[str, str, callable]]:
        # (a job is dealt out in more ways when it nears its limit on GitHub's slower machines)
        return [
            (part, layer, functools.partial(
                run_gut, part, layer, godot, files, run_dir, log_dir, ignores
            ))
            for k, files in enumerate(dealt_out(folder, ways))
            for part in [name if ways == 1 else f"{name}_{k + 1}"]
        ]

    # (jobs start in this order as cores come free, so the long ones are first)
    return [
        ("net", "net", lambda: run_net(godot, run_dir, log_dir, ignores)),
        ("soak_a", "soak", lambda: run_soak(
            "soak_a", godot, SOAK_A_LIST, seed, False, run_dir, log_dir, ignores
        )),
        ("soak_b", "soak", lambda: run_soak(
            "soak_b", godot, SOAK_B_LIST, seed, True, run_dir, log_dir, ignores, brawl=True
        )),
        *gut_jobs("scene_a", "scene", "tests/scene/a", 3),
        *gut_jobs("scene_b", "scene", "tests/scene/b", 3),
        *gut_jobs("scene_c", "scene", "tests/scene/c", 3),
        *gut_jobs("unit", "unit", "tests/unit", 4),
        *gut_jobs("audit", "unit", "tests/audit", 1),
        ("lint", "lint", lambda: run_lint(log_dir)),
        ("tools", "static", lambda: run_tools(run_dir, log_dir)),
        ("static", "static", lambda: run_static(log_dir)),
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description="Run wizard-game automated test suite.")
    parser.add_argument("--fast", action="store_true", help="Run static, lint, and unit/audit only.")
    parser.add_argument(
        "--layer", choices=["static", "lint", "unit", "scene", "net", "soak"], help="Run one layer."
    )
    parser.add_argument("--seed", type=int, default=1, help="Seed for soak jobs (default 1).")
    parser.add_argument(
        "--log-dir", type=Path, default=LOG_DIR,
        help="Directory to write job .log files into (default reports/test_logs).",
    )
    parser.add_argument("filter", nargs="?", default="", help="Substring filter for job names.")
    args = parser.parse_args()
    # what the jobs' programs write (a user folder each) goes with the run, however it ends; the logs stay
    with tempfile.TemporaryDirectory(prefix="wizard_tests_", ignore_cleanup_errors=True) as made:
        run_dir = Path(made)
        failed = run(args, run_dir)
    if run_dir.exists():
        print(f"Could not remove all of {run_dir}: a program may still be using it.")
    return failed


def run(args: argparse.Namespace, run_dir: Path) -> int:
    """Runs the jobs asked for and says how they went. Gives how many failed."""
    godot = find_godot()
    ignores = load_ignore_patterns()
    log_dir = args.log_dir.resolve()
    log_dir.mkdir(parents=True, exist_ok=True)

    jobs = build_jobs(godot, run_dir, log_dir, ignores, args.seed)
    if args.fast:
        jobs = [j for j in jobs if j[1] in ("static", "lint", "unit")]
    if args.layer:
        jobs = [j for j in jobs if j[1] == args.layer]
    if args.filter:
        jobs = [j for j in jobs if args.filter.lower() in j[0].lower()]
    if not jobs:
        print("No jobs matched filters.")
        return 1

    workers = min(6, max(1, os.cpu_count() or 6), len(jobs))
    print(f"Running {len(jobs)} jobs (max {workers} parallel, seed {args.seed}) -> {log_dir}")
    wall_start = time.perf_counter()
    results: list[JobResult] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        future_map = {pool.submit(fn): name for name, _layer, fn in jobs}
        for fut in concurrent.futures.as_completed(future_map):
            res = fut.result()
            results.append(res)
            tag = "PASS" if res.passed else "FAIL"
            print(f"  [{tag}] {res.name:<12} ({res.duration:5.1f}s) {res.summary}", flush=True)
    wall = time.perf_counter() - wall_start

    results.sort(key=lambda r: r.name)
    failed = [r for r in results if not r.passed]
    print("\n=== Summary ===")
    for res in results:
        tag = "PASS" if res.passed else "FAIL"
        line = f"  {tag:<4} {res.name:<12} {res.duration:5.1f}s  {res.summary}"
        print(line)
        if not res.passed and res.log_path:
            print(f"       log: {res.log_path}")
    slowest = sorted(results, key=lambda r: -r.duration)[:3]
    print("Slowest: " + ", ".join(f"{r.name} ({r.duration:.1f}s)" for r in slowest))
    script_times = sorted(
        (item for res in results for item in res.script_times),
        key=lambda item: -item[2],
    )
    if script_times:
        top = script_times[:5]
        print("Slowest scripts: " + ", ".join(f"{name} ({sec:.1f}s)" for name, _, sec in top))
        over = [
            (name, bucket, sec) for name, bucket, sec in script_times
            if sec > SCRIPT_BUDGETS.get(bucket, 8.0)
        ]
        if over:
            print(f"Over budget ({len(over)}):")
            for name, bucket, sec in over[:10]:
                print(f"  WARN {sec:5.1f}s > {SCRIPT_BUDGETS[bucket]:.0f}s ({bucket}): {name}")
    print(f"Total: {len(results) - len(failed)}/{len(results)} passed in {wall:.1f}s wall")
    return len(failed)


if __name__ == "__main__":
    sys.exit(main())
