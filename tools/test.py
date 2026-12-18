#!/usr/bin/env python3
"""THE test command. Runs every layer of the suite in parallel and prints one summary.

    python tools/test.py                  everything (the 10-minute run)
    python tools/test.py --fast           rule scans, asset audits, lint, units, data audits (about a minute; --unit is the old name for it)
    python tools/test.py --changed        the fast layers, plus the scene tests that mention a class or file you changed (git status)
    python tools/test.py geyser dice      only the jobs whose names contain one of these words
    python tools/test.py --layer soak     only one layer (static, lint, unit, audit, scene, spells, determinism, soak)
    python tools/test.py --seed 7         play from another seed (the default is 1; a check must hold for any seed)
    python tools/test.py --workers 3      how many Godot processes run at once (the default is 5)
    python tools/test.py --list           print every job and stop
    python tools/test.py --alone          every test file in a Godot process of its own (slower; to check that no file leaves something behind for the next)
    python tools/test.py --full           also the six soak biomes the everyday run leaves out (before a commit, or at the end of a big job)

Layers (folders under tests/): static (Python scans of the files), lint (gdlint, default rules), unit and audit and scene and spells and determinism and
soak (gdUnit4 suites, `*_test.gd`, each file is one job).

Standard tools only: gdUnit4 (addons/gdUnit4) runs the suites headless and writes JUnit XML; gdlint (gdtoolkit, pinned to 4.5.0: 4.8.0 adds rules that flag untouched code) is run through uv. This file reads the XML,
so it needs nothing but the Python standard library. Read docs/handoff/31_new_test_suite.md before you change it.

What it guarantees (the chapter says why):
- Every Godot process gets its own empty save folder (APPDATA is pointed at a folder of its own), so a test can never touch the person's real saves.
  The files of a pack share one process and one save folder: a file that writes a save cleans it up after itself.
- Every process starts from one seed (WIZARD_SEED) and fixed-length frames (--fixed-fps 60), so a run comes out the same every time.
- A job that has stood still (no processor time) for a while, or has used far more processor time than it can need, is stuck: it is killed and counted as a failure. The clock never decides it, so a busy computer makes a run slower, not red (tools/steady.py, Watch).
- A SCRIPT ERROR or an engine ERROR line anywhere in a job's output fails the job, unless it is in tests/engine_error_ignore.txt with a reason.
- A suite that ran no test at all fails.
- A red layer never stops the run: every layer always runs, and every failure is listed. The exit code is the number of failed jobs (at most 125).
"""

import argparse
import concurrent.futures
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

import steady  # the one judge of a stuck job (work and stillness), shared with the steady runner

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get(
    "GODOT",
    r"C:\Users\Jordan Polun\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe",
)
BUDGET_SECONDS = 600  # the whole suite has to fit in this
KEEP_RUNS = 12  # how many run folders are kept in reports/suite/
GD_LAYERS = ["unit", "audit", "scene", "spells", "determinism", "soak"]
FAST_LAYERS = ["static", "lint", "unit", "audit"]
LAYER_ORDER = ["static", "lint"] + GD_LAYERS + ["network"]
# What a job probably costs in seconds before this machine has measured it (the real times, once seen, are kept in reports/suite/times.json).
GUESS = {"static": 3, "lint": 20, "unit": 8, "audit": 8, "scene": 20, "spells": 60, "determinism": 30, "soak": 120, "network": 90}
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
# A suite that is slow because it loops over a list can be cut into one job for each item, to run side by side: `suite name: (environment variable, values)`.
# Each job gets one value in that variable, and the suite reads it (see tests/soak/biome_soak_test.gd). A suite named here is still one file.
SHARDS = {
    "soak/biome_soak_test": ("SUITE_BIOMES", ["graveyard", "mountains", "jungle", "ashlands", "castle", "underground", "portals", "ocean", "sky"]),
    "spells/every_spell_test": ("SUITE_SCHOOLS", ["Fire,Water,Air", "Earth,Flora,Shadow,Blood"]),  # (about 55 s for all; split for the five-minute guard and the 60 s rule)
}
# The shard values the everyday run plays; --full plays every value in SHARDS. The owner, 2026-12-06: the soak is the only test of the AI and of a
# whole match, and it is about half of all the work, so the everyday run plays the three worlds with laws of their own and a full run (before a
# commit, or at the end of a big job) plays all nine. Nothing about the soak's bars changes.
EVERYDAY_SHARDS = {
    "soak/biome_soak_test": ["portals", "ocean", "sky"],
}
# Starting Godot with this project costs about 10 seconds (5.3 s alone, about 10 s with five at once: it loads some 290 files before any test
# runs), and most test files take under a second. So the files of a layer are PACKED: one Godot process runs several files, one after another
# (gdUnit4 takes several -a paths, and its XML still names each file, so each file keeps its own verdict). This says how many processes each
# layer's files are packed into. A layer not named here, and every shard, runs one process per file. docs/handoff/32_faster_tests.md says why.
PACKS = {"unit": 1, "audit": 1, "scene": 2, "spells": 2, "determinism": 1}
STARTUP_SECONDS = 10  # what starting one Godot process costs, for ordering the jobs (measured 2026-12-06)
SUITE_STARTED = re.compile(r"Run Test Suite: (res://\S+?\.gd)")  # the line gdUnit4 prints when it begins a file


class Job:
    def __init__(self, layer, name, kind, path, env=None):
        self.env = env or {}  # extra environment for this job (a shard's value)
        self.layer = layer
        self.name = name  # "layer/file", the word a filter matches
        self.kind = kind  # "static", "lint", "gd" or "pack"
        self.path = path  # the file the job runs (None for a pack)
        self.members = []  # a pack's file jobs, in the order they run
        self.seconds = 0.0
        self.problems = []  # one line for each thing that failed
        self.tests = 0  # how many tests ran (gd jobs)
        self.log = ""


def find_jobs(full):
    jobs = []
    for script in sorted((ROOT / "tests" / "static").glob("*.py")):
        jobs.append(Job("static", "static/" + script.stem, "static", script))
    jobs.append(Job("lint", "lint/gdlint", "lint", ROOT / "scripts"))
    for layer in GD_LAYERS:
        for suite in sorted((ROOT / "tests" / layer).rglob("*_test.gd")):
            base = layer + "/" + suite.stem
            if base in SHARDS:
                variable, values = SHARDS[base]
                if not full:
                    values = EVERYDAY_SHARDS.get(base, values)
                for value in values:
                    jobs.append(Job(layer, "%s[%s]" % (base, value), "gd", suite, {variable: value}))
            else:
                jobs.append(Job(layer, base, "gd", suite))
    # the checks of two copies of the game talking (a person and the dedicated server), run frame by frame together by tools/run_checks.py
    # in two jobs, so that the sweep (three games of about 30 s) and the rest run side by side and not one after the other
    sweep = "sweep_check:push,sweep_check:ground,sweep_check:more,sweep_check:w0,sweep_check:w1,sweep_check:w2,sweep_check:w4,sweep_check:dig,sweep_check:spring,sweep_check:s0,sweep_check:s1,sweep_check:g0,sweep_check:b_ocean,sweep_check:b_mountains,sweep_check:b_castle,sweep_check:b_portals,sweep_check:b_sky,sweep_check:push_lag,sweep_check:more_lag,sweep_check:w1_lag,sweep_check:sphere_hills,sweep_check:w4_lag,sweep_check:b_mountains_lag"
    jobs.append(Job("network", "network/server_checks", "net", ROOT / "tools" / "run_checks.py", {"NET_SKIP": sweep}))
    jobs.append(Job("network", "network/server_sweep", "net", ROOT / "tools" / "run_checks.py", {"NET_ONLY": "sweep_check"}))
    return jobs


def changed_tokens():
    """The names a changed script goes by: its file name and its class_name. A scene test that mentions one of them is run by --changed."""
    out = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT, capture_output=True, text=True).stdout
    tokens = set()
    for line in out.splitlines():
        status, path = line[:2], line[3:].strip().strip('"')
        if "D" in status or not path.endswith(".gd"):
            continue
        tokens.add(Path(path).stem)
        file = ROOT / path
        if file.exists():
            found = re.search(r"^class_name\s+(\w+)", file.read_text(encoding="utf-8", errors="replace"), re.M)
            if found:
                tokens.add(found.group(1))
    return tokens


def choose(jobs, args):
    chosen = jobs
    if args.layer:
        chosen = [j for j in chosen if j.layer == args.layer]
    if args.fast:
        chosen = [j for j in chosen if j.layer in FAST_LAYERS]
    if args.changed:
        tokens = changed_tokens()
        keep = []
        for j in chosen:
            if j.layer in FAST_LAYERS:
                keep.append(j)
            elif j.kind == "net" and any(t.lower().startswith(("net", "start_hold", "starthold", "steady", "lag", "wizard_hand", "wizardhand", "wizard_step", "wizardstep", "wizard_predict", "wizardpredict")) for t in tokens):
                keep.append(j)
            elif j.kind == "gd" and any(t in j.path.read_text(encoding="utf-8", errors="replace") for t in tokens):
                keep.append(j)
        chosen = keep
    if args.words:
        chosen = [j for j in chosen if any(w in j.name for w in args.words)]
    return chosen


def load_ignored():
    """The engine messages that are known noise, from tests/engine_error_ignore.txt: `text | reason`, one a line. A line with no reason is refused."""
    ignored = []
    file = ROOT / "tests" / "engine_error_ignore.txt"
    if file.exists():
        for line in file.read_text(encoding="utf-8").splitlines():
            if line.strip() and not line.startswith("#"):
                text, _, reason = line.partition("|")
                if not reason.strip():
                    sys.exit("tests/engine_error_ignore.txt: every line needs a reason after a '|': " + line)
                ignored.append(text.strip())
    return ignored


def error_lines(text, ignored):
    found = []
    for line in text.splitlines():
        if line.startswith(("SCRIPT ERROR:", "ERROR:", "USER ERROR:")) and not any(i in line for i in ignored):
            found.append(line.strip()[:200])
    return found


def run_process(argv, env, log_file, cwd, most_work=None):
    """Runs a command with its output in a file, judged by steady.Watch (work and stillness, not the clock). Returns (exit code, why it was stopped or "")."""
    if argv[0] == GODOT:
        argv = [steady.GODOT] + argv[1:]  # (the console program only starts the other one: steady.py says why, and the job must hold the program that runs)
    job = steady.Job()
    proc = job.start(argv, env, cwd, log_file)
    watch = steady.Watch(job, [log_file], most_work, after_error=False)  # (a script error stops Godot at its debugger, see below)
    try:
        while proc.poll() is None:
            time.sleep(1.0)
            size = log_file.stat().st_size
            if broke_into_debugger(log_file, size):
                proc.kill()  # Godot (a debug run) stops at its debugger on a script error and waits there for ever
                proc.wait()
                return -8, ""
            stuck = watch.check()
            if stuck:
                proc.kill()
                proc.wait()
                return -9, stuck
        return proc.returncode, ""
    finally:
        job.close()


def broke_into_debugger(log_file, size):
    """True when the end of the log says Godot stopped at its debugger (a script error, or a script that did not parse, in what it was running)."""
    with open(log_file, "rb") as f:
        f.seek(max(0, size - 600))
        return b"Debugger Break" in f.read()


def import_if_needed():
    """Runs `godot --import` when a script is newer than Godot's list of class names. A new class_name does not exist for the game until it has been imported
    (CLAUDE.md), and a test that uses one would stop at a parse error."""
    cache = ROOT / ".godot" / "global_script_class_cache.cfg"
    newest = max((p.stat().st_mtime for folder in ("scripts", "tests", "tools") for p in (ROOT / folder).rglob("*.gd")), default=0)
    if cache.exists() and cache.stat().st_mtime >= newest:
        return
    print("A script is newer than Godot's class list: importing first (about 20 seconds)...", flush=True)
    subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--import"], cwd=ROOT, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def run_job(job, run_dir, seed, ignored):
    started = time.time()
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", job.name)
    log_file = run_dir / "logs" / (safe + ".log")
    env = dict(os.environ)
    env["WIZARD_SEED"] = str(seed)
    env["WIZARD_CHECK"] = "1"  # the game itself knows this is a test (Library counts nothing)
    env["PYTHONIOENCODING"] = "utf-8"
    env.update(job.env)
    if job.kind == "static":
        # A scan that needs a package says so in a PEP 723 header (`# /// script` ... `# dependencies = ["soundfile"]` ... `# ///`), and runs under uv in a
        # throwaway environment: nothing is ever installed into the machine's own Python. A scan with no header runs on the standard library alone.
        if "# /// script" in job.path.read_text(encoding="utf-8", errors="replace"):
            argv = ["uv", "run", "--isolated", "--script", str(job.path)]
        else:
            argv = [sys.executable, "-I", str(job.path)]
        code, stuck = run_process(argv, env, log_file, ROOT)
        text = log_file.read_text(encoding="utf-8", errors="replace")
        lines = [l for l in text.splitlines() if l.strip()]
        if stuck:
            job.problems.append(stuck)
        elif code != 0:
            job.problems.extend(lines[:20] or ["exit code %d with no output" % code])
    elif job.kind == "net":
        argv = [sys.executable, str(job.path), "--full", job.env.get("NET_ONLY", "_check"), "--seeds", "%d-%d" % (seed, seed)]
        if "NET_SKIP" in job.env:
            argv += ["--skip", job.env["NET_SKIP"]]
        env.pop("WIZARD_SEED")  # (the runner gives each copy its own settings)
        env["CHECK_OUT"] = str(run_dir / "reports" / safe)
        os.makedirs(env["CHECK_OUT"], exist_ok=True)
        code, stuck = run_process(argv, env, log_file, ROOT)
        text = log_file.read_text(encoding="utf-8", errors="replace")
        job.tests = len(re.findall(r"^(?:ok|FAILED)\s", text, re.M))
        if stuck:
            job.problems.append(stuck)
        elif code != 0 or job.tests == 0:
            job.problems.extend([l for l in text.splitlines() if l.startswith("FAILED")][:8] or ["exit code %d, no checks ran" % code])
    elif job.kind == "lint":
        argv = ["uv", "run", "--isolated", "--with", "gdtoolkit==4.5.0", "gdlint", "scripts"]
        code, stuck = run_process(argv, env, log_file, ROOT)
        text = log_file.read_text(encoding="utf-8", errors="replace")
        if stuck:
            job.problems.append(stuck)
        elif code != 0:
            # gdlint prints one "path.gd:line: Error: message (rule)" line per problem, then a summary line;
            # show the first ones here so a red run says what is wrong without opening the log
            found = [l.strip() for l in text.splitlines() if re.search(r"\.gd:\d+:", l)]
            for line in found[:20]:
                job.problems.append(line[:220])
            if len(found) > 20:
                job.problems.append("... and %d more (see the log)" % (len(found) - 20))
            last = [l for l in text.splitlines() if l.strip()][-1:] or ["gdlint failed with no output"]
            job.problems.append(last[0] + "  (the rules are gdlint's defaults; full output: the log)")
    else:
        appdata = run_dir / "appdata" / safe
        appdata.mkdir(parents=True, exist_ok=True)
        env["APPDATA"] = str(appdata)  # Godot's user:// lives under it: an empty save folder of this job's own
        reports = run_dir / "reports" / safe
        code, stuck = run_process(gdunit_argv([job], reports), env, log_file, ROOT, steady.MOST_WORK)
        text = ANSI.sub("", log_file.read_text(encoding="utf-8", errors="replace"))
        if stuck:
            job.problems.append(stuck)
        if code == -8:
            reason = [l for l in text.splitlines() if "Debugger Break" in l][:1] or ["Debugger Break"]
            job.problems.append("a script error stopped Godot at its debugger (it waits there for ever): " + reason[0].strip()[:220])
        read_report(job, reports, code)
        for line in error_lines(text, ignored)[:5]:
            job.problems.append("engine or script error: " + line)
    job.seconds = time.time() - started
    job.log = str(log_file)


def res_path(job):
    return "res://" + job.path.relative_to(ROOT).as_posix()


def gdunit_argv(jobs, reports):
    """The command that runs these test files in one Godot process, one after another, in the order given."""
    argv = [GODOT, "--headless", "--fixed-fps", "60", "--path", str(ROOT), "-s", "-d", "res://addons/gdUnit4/bin/GdUnitCmdTool.gd"]
    for job in jobs:
        argv += ["-a", res_path(job)]
    return argv + ["-c", "-rd", str(reports), "--ignoreHeadlessMode"]


def make_packs(jobs, alone):
    """Puts the files of each layer named in PACKS into that many packs (one Godot process each). Which file goes in which pack follows the
    files' names alone (round robin over the sorted names), never their measured times: the same files always run together and in the same
    order, so a run comes out the same every time. A pack of one file is just that file's own job."""
    if alone:
        return list(jobs)
    out = []
    for layer in LAYER_ORDER:
        mine = [j for j in jobs if j.layer == layer]
        packable = [j for j in mine if j.kind == "gd" and not j.env and PACKS.get(layer, 0) > 0]
        out.extend(j for j in mine if j not in packable)
        count = min(PACKS.get(layer, 0), len(packable))
        if count == 0:
            continue
        packs = [Job(layer, "%s/pack%d" % (layer, i + 1), "pack", None) for i in range(count)]
        for index, job in enumerate(sorted(packable, key=lambda j: j.name)):
            packs[index % count].members.append(job)
        for pack in packs:
            out.extend(pack.members if len(pack.members) == 1 else [pack])
    return out


def run_pack(pack, run_dir, seed, ignored):
    """Runs every file of a pack in one Godot process and gives each file its own verdict, as if it had run alone.

    If the process gave no report (a script error stopped Godot at its debugger, or it was killed as stuck), the files have no verdicts. Then
    every file that did not hang is run in a process of its own, as --alone does, so each gets its own verdict and the one at fault is named
    by its own job. That is not a retry: nothing in the first process gave a verdict, and a red file stays red."""
    started = time.time()
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", pack.name)
    log_file = run_dir / "logs" / (safe + ".log")
    env = dict(os.environ)
    env["WIZARD_SEED"] = str(seed)
    env["WIZARD_CHECK"] = "1"
    appdata = run_dir / "appdata" / safe
    appdata.mkdir(parents=True, exist_ok=True)
    env["APPDATA"] = str(appdata)  # one empty save folder for the pack: a file that writes a save must clean it up (chapter 32)
    reports = run_dir / "reports" / safe
    code, stuck = run_process(gdunit_argv(pack.members, reports), env, log_file, ROOT, steady.MOST_WORK)
    text = ANSI.sub("", log_file.read_text(encoding="utf-8", errors="replace"))
    by_res = {res_path(m): m for m in pack.members}
    files = sorted(reports.rglob("results.xml"))
    if stuck or code == -8 or not files:
        begun = SUITE_STARTED.findall(text)
        culprit = by_res.get(begun[-1]) if (stuck and begun) else None
        if culprit is not None:
            culprit.problems.append("%s (it was running in %s: see that log)" % (stuck, pack.name))
            culprit.log = str(log_file)
        elif stuck:
            for m in pack.members:
                m.problems.append("stuck before any file began, in %s: read its log" % pack.name)
                m.log = str(log_file)
        if not stuck or culprit is not None:
            for m in pack.members:
                if m is not culprit:
                    run_job(m, run_dir, seed, ignored)
        pack.seconds = time.time() - started
        return
    root = ET.parse(files[-1]).getroot()
    for suite in root.iter("testsuite"):
        member = by_res.get("res://%s/%s.gd" % (suite.get("package", ""), suite.get("name", "")))
        if member is None:
            continue  # (gdUnit4 names every file it ran; a name it made up is not one of ours)
        member.seconds = float(suite.get("time", "0") or 0)
        for case in suite.iter("testcase"):
            member.tests += 1
            for kind in ("failure", "error"):
                node = case.find(kind)
                if node is not None:
                    message = " ".join((node.text or node.get("message") or "").split())
                    member.problems.append("%s: %s" % (case.get("name"), message[:300]))
    # An engine or script error belongs to the file that was running when it was printed. One printed before the first file began (while
    # Godot started) belongs to every file of the pack.
    current = None
    for line in text.splitlines():
        found = SUITE_STARTED.search(line)
        if found:
            current = by_res.get(found.group(1))
            continue
        for error in error_lines(line, ignored):
            for m in ([current] if current is not None else pack.members):
                if sum(p.startswith("engine or script error") for p in m.problems) < 5:
                    m.problems.append("engine or script error: " + error)
    for m in pack.members:
        m.log = str(log_file)
        if m.tests == 0:
            m.problems.append("the suite ran no test at all (it did not load, or it has no test): read %s" % log_file)
    if code != 0 and not any(m.problems for m in pack.members):
        for m in pack.members:
            m.problems.append("gdUnit4 exit code %d with no failed test: read the log" % code)
    pack.seconds = time.time() - started


def read_report(job, reports, code):
    """Reads gdUnit4's XML: one line for each failed test, and a failure if no test ran."""
    files = sorted(reports.rglob("results.xml"))
    if not files:
        job.problems.append("no report was written (the suite did not load, or the process died; exit code %d): read the log" % code)
        return
    root = ET.parse(files[-1]).getroot()
    for case in root.iter("testcase"):
        job.tests += 1
        for kind in ("failure", "error"):
            node = case.find(kind)
            if node is not None:
                message = " ".join((node.text or node.get("message") or "").split())
                job.problems.append("%s: %s" % (case.get("name"), message[:300]))
    if job.tests == 0:
        job.problems.append("the suite ran no test at all")
    elif code not in (0,) and not job.problems:
        job.problems.append("gdUnit4 exit code %d with no failed test: read the log" % code)


def order_by_cost(jobs):
    times = {}
    file = ROOT / "reports" / "suite" / "times.json"
    if file.exists():
        try:
            times = json.loads(file.read_text())
        except ValueError:
            times = {}
    def cost(j):
        if j.kind == "pack":  # a pack costs one start of Godot and the time of its files (a file's time, once packed, is its tests' own)
            return STARTUP_SECONDS + sum(times.get(m.name, GUESS.get(m.layer, 30)) for m in j.members)
        return times.get(j.name, GUESS.get(j.layer, 30))
    return sorted(jobs, key=lambda j: (-cost(j), j.name)), times


def save_times(jobs, times):
    for j in jobs:
        times[j.name] = round(j.seconds, 1)
    file = ROOT / "reports" / "suite" / "times.json"
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(json.dumps(times, indent=1, sort_keys=True))


def prune(base):
    folders = sorted(p for p in base.iterdir() if p.is_dir())
    for old in folders[:-KEEP_RUNS]:
        shutil.rmtree(old, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description="the test suite", add_help=True)
    ap.add_argument("words", nargs="*", help="run only the jobs whose names contain one of these")
    ap.add_argument("--fast", "--unit", action="store_true", help="--unit is the old name, kept so the pre-commit hook (tools/hooks/pre-commit) still runs")
    ap.add_argument("--changed", action="store_true")
    ap.add_argument("--layer", choices=LAYER_ORDER)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--workers", type=int, default=5)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--alone", action="store_true", help="run every file in a Godot process of its own (slower: to check no file leaves something behind)")
    ap.add_argument("--full", action="store_true", help="play every soak biome (the everyday run plays three): before a commit, or at the end of a big job")
    args = ap.parse_args()

    jobs = choose(find_jobs(args.full), args)
    if args.list:
        for j in jobs:
            print(j.name)
        return 0
    if not jobs:
        print("No job matches. Nothing was run.")
        return 1
    if not Path(GODOT).exists():
        sys.exit("Godot is not at %s (set GODOT)" % GODOT)

    import_if_needed()
    base = ROOT / "reports" / "suite"
    base.mkdir(parents=True, exist_ok=True)
    run_dir = base / datetime.datetime.now().strftime("run_%Y%m%d_%H%M%S")
    (run_dir / "logs").mkdir(parents=True)
    ignored = load_ignored()
    ordered, times = order_by_cost(make_packs(jobs, args.alone))
    processes = sum(1 for j in ordered if j.kind in ("gd", "pack"))
    print("Running %d jobs (%d Godot processes), %d at a time, seed %d. Logs: %s" % (len(jobs), processes, args.workers, args.seed, run_dir))
    started = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = {pool.submit(run_pack if j.kind == "pack" else run_job, j, run_dir, args.seed, ignored): j for j in ordered}
        for done in concurrent.futures.as_completed(futures):
            done.result()  # (a crash in this script is not hidden)
            j = futures[done]
            if j.kind == "pack":
                print("  ----  %-40s %5.1fs  (%d files in one process)" % (j.name, j.seconds, len(j.members)), flush=True)
                for m in j.members:
                    print("  %s    %-38s %5.1fs" % ("FAIL" if m.problems else "ok  ", m.name, m.seconds), flush=True)
            else:
                print("  %s  %-40s %5.1fs" % ("FAIL" if j.problems else "ok  ", j.name, j.seconds), flush=True)
    total = time.time() - started

    print("\n=== Summary ===")
    failed = [j for j in jobs if j.problems]
    for layer in LAYER_ORDER:
        mine = [j for j in jobs if j.layer == layer]
        if mine:
            tests = sum(j.tests for j in mine)
            print("%-12s %2d jobs, %3d red%s  (%.0fs of work)" % (
                layer, len(mine), sum(1 for j in mine if j.problems),
                ("," + " %d tests" % tests) if tests else "", sum(j.seconds for j in mine)))
    for j in failed:
        print("\nFAILED %s  (log: %s)" % (j.name, j.log))
        for p in j.problems[:8]:
            print("   - " + p)
        if len(j.problems) > 8:
            print("   ... and %d more in the log" % (len(j.problems) - 8))
    print("\nSlowest: " + ", ".join("%s %.0fs" % (j.name, j.seconds) for j in sorted(jobs, key=lambda j: -j.seconds)[:5]))
    print("Total %.0fs (the budget is %ds)%s" % (total, BUDGET_SECONDS, "  OVER THE BUDGET: tell the owner which layer is slow; do not shorten any test" if total > BUDGET_SECONDS and not (args.fast or args.changed or args.words or args.layer) else ""))
    print("%d of %d jobs failed." % (len(failed), len(jobs)) if failed else "All %d jobs passed." % len(jobs))
    save_times(jobs, times)
    prune(base)
    return min(len(failed), 125)


if __name__ == "__main__":
    sys.exit(main())
