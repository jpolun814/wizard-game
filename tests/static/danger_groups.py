"""CLAUDE.md, code style: every spell joins the group "danger" and implements danger_at(point); anything else in "danger" (lava) must too.

A script that puts itself in the group "danger" must also define `func danger_at(`, because the world asks every member of that group
"is this point dangerous?" and a member without the answer breaks that question.

Run alone:  python -I tests/static/danger_groups.py     (exit code 0 means every script obeys it; each break prints "path:line: what")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
JOINS = re.compile(r'add_to_group\(\s*&?"danger"\s*\)')
ANSWERS = re.compile(r"^func danger_at\(", re.MULTILINE)


def main() -> int:
    broken = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        text = path.read_text(encoding="utf-8", errors="replace")
        code = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))
        if JOINS.search(code) and not ANSWERS.search(text):
            name = path.relative_to(ROOT).as_posix()
            broken.append("%s:1: joins group \"danger\" but defines no danger_at(point)" % name)
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
