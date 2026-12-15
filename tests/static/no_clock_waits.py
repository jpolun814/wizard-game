"""Rule: a test never reads the computer's real clock, and a gdUnit test never waits on a timer (docs/handoff/07_testing.md, doc 31 rule 4).

Two kinds of call are banned:
  * the real clock anywhere in a layer folder (`Time.get_ticks_msec`, `get_ticks_usec`, `OS.delay_msec`, `OS.delay_usec`, `OS.delay_sec`):
    how long a thing took on this machine is never a rule a test can hold;
  * a timer (`create_timer`) in the gdUnit layer folders (unit, audit, scene, spells, determinism, soak) and in tests/support/suite_*.gd:
    those tests wait for frames (`SuiteRoom.frames`) or for the thing itself.

The network checks in tests/checks/ may use `create_timer`. They run with `--fixed-fps 60`, where a timer counts game frames, and the
network copies run in lockstep (scripts/core/steady_run.gd). Owner decision 2026-12-15 (#64): timers are allowed here because every
launch of these checks uses `--fixed-fps 60` (tools/run_checks.py), so a timer counts frames, not seconds.
tests/looks/ and tests/tools/ are not layers and are not scanned. tests/legacy_brain/ and tests/yardstick/ are kept by the owner and not run.

Run alone:  python -I tests/static/no_clock_waits.py     (exit code 0 means none; each break prints "path:line: the line")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
LAYERS = ["unit", "audit", "scene", "spells", "determinism", "soak"]
REAL_CLOCK = re.compile(r"\bTime\.get_(ticks|unix_time|datetime|date|time)_\w*\s*\(|\bOS\.delay_(msec|usec|sec)\s*\(")
TIMER = re.compile(r"\bcreate_timer\s*\(")


def code_of(line: str) -> str:
    """The line without its comment and without the text inside its quotes."""
    line = re.sub(r'"(?:[^"\\]|\\.)*"', '""', line)
    line = re.sub(r"'(?:[^'\\]|\\.)*'", "''", line)
    return line.split("#", 1)[0]


def scanned_files():
    for layer in LAYERS:
        for path in sorted((ROOT / "tests" / layer).rglob("*.gd")):
            yield path, True  # the timer rule applies here too
    checks = sorted((ROOT / "tests" / "checks").rglob("*.gd"))
    for path in checks:
        yield path, False  # the network checks: the real-clock rule only
    for path in sorted((ROOT / "tests" / "support").glob("suite_*.gd")):
        yield path, True


def main() -> int:
    broken = []
    seen = set()
    for path, timers_banned in scanned_files():
        if path in seen:
            continue
        seen.add(path)
        name = path.relative_to(ROOT).as_posix()
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = code_of(line)
            if REAL_CLOCK.search(code) or (timers_banned and TIMER.search(code)):
                broken.append("%s:%d: %s" % (name, number, line.strip()[:120]))
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
