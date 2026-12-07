"""CLAUDE.md standing order 1 and rule 3: nothing in scripts/brain/ names a spell. A spell's facts live in its data (Spell.strikes, helps,
drawn, BodyStates.TABLE) and the AI reads them.

Any quoted spell name from data/spells/*.tres found under scripts/brain/ is a break.

Run alone:  python -I tests/static/brain_names_no_spell.py     (exit code 0 means the brain names no spell; each break prints "path:line: what")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SPELL_NAME = re.compile(r'^spell_name = "([^"]+)"', re.MULTILINE)


def spell_names() -> list:
    names = []
    for path in sorted((ROOT / "data" / "spells").glob("*.tres")):
        names += SPELL_NAME.findall(path.read_text(encoding="utf-8", errors="replace"))
    return names


def main() -> int:
    names = spell_names()
    if not names:
        print("no spell names found in data/spells/*.tres: the scan has nothing to check against")
        return 1
    broken = []
    for path in sorted((ROOT / "scripts" / "brain").rglob("*.gd")):
        relative = path.relative_to(ROOT).as_posix()
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = line.split("#", 1)[0]
            for name in names:
                if '"%s"' % name in code:
                    broken.append('%s:%d: names the spell "%s"' % (relative, number, name))
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
