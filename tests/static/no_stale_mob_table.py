"""The creature table is `Mob.kinds` (a static var on the class), not a `KINDS` constant on each mob.

A script that asked a mob for `mob.KINDS[...]` broke when the table was renamed, and only a spell that met a
creature at that moment showed it (a Gust over the waiting room's turret raised a script error at every frame).
Any `.KINDS` on something that is not a class name fails here.

Run alone:  python -I tests/static/no_stale_mob_table.py     (exit code 0 means none; each break prints "path:line: the line")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
STALE = re.compile(r"\b[a-z_]\w*\.KINDS\b")


def main() -> int:
    broken = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        name = path.relative_to(ROOT).as_posix()
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if STALE.search(line.split("#", 1)[0]):
                broken.append(f"{name}:{number}: {line.strip()}")
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
