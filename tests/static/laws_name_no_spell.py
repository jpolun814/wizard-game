"""CLAUDE.md rule 3: the world has laws, and they act on what a thing IS (wet, burning, oiled, a group), never on which spell made it.

The three law files (scripts/spells/elements.gd, damage.gd, substances.gd) must not name a spell: no quoted spell name from data/spells/*.tres, no
`.school ==` test, and no `is X` check on a class from scripts/spells/.

Run alone:  python -I tests/static/laws_name_no_spell.py     (exit code 0 means the laws are clean; each break prints "path:line: what")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
LAW_FILES = ["scripts/spells/elements.gd", "scripts/spells/damage.gd", "scripts/spells/substances.gd"]
SPELL_NAME = re.compile(r'^spell_name = "([^"]+)"', re.MULTILINE)
CLASS_NAME = re.compile(r"^class_name (\w+)", re.MULTILINE)
SCHOOL_TEST = re.compile(r"\.school\s*==")


def code_of(line: str) -> str:
    """The line without its comment. Quoted text is kept: the spell-name check looks inside quotes."""
    return line.split("#", 1)[0]


def spell_names() -> list:
    names = []
    for path in sorted((ROOT / "data" / "spells").glob("*.tres")):
        names += SPELL_NAME.findall(path.read_text(encoding="utf-8", errors="replace"))
    return names


def spell_classes() -> list:
    classes = []
    for path in sorted((ROOT / "scripts" / "spells").rglob("*.gd")):
        classes += CLASS_NAME.findall(path.read_text(encoding="utf-8", errors="replace"))
    return classes


def main() -> int:
    names = spell_names()
    classes = spell_classes()
    if not names:
        print("no spell names found in data/spells/*.tres: the scan has nothing to check against")
        return 1
    broken = []
    for relative in LAW_FILES:
        path = ROOT / relative
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = code_of(line)
            for name in names:
                if '"%s"' % name in code:
                    broken.append('%s:%d: names the spell "%s"' % (relative, number, name))
            if SCHOOL_TEST.search(code):
                broken.append("%s:%d: tests a spell's school" % (relative, number))
            for cls in classes:
                if re.search(r"\bis\s+%s\b" % re.escape(cls), code):
                    broken.append("%s:%d: checks for the spell class %s" % (relative, number, cls))
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
