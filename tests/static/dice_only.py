"""Rule 8 of CLAUDE.md: everything left to chance comes from the world's seed.

Nothing in scripts/ throws a die of its own: no randf(), randi(), randf_range(), randi_range(), randfn(), randomize() or seed() on its own, and no
array.pick_random(), .shuffle() or .randomize() (they use the engine's one global dice, which no match owns). A method on a seeded
RandomNumberGenerator that came from Dice (`rng.randf()`) is fine. dice.gd and steady_run.gd are the two files that may.

Run alone:  python -I tests/static/dice_only.py     (exit code 0 means every script obeys it; each break prints "path:line: the line")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
THEIRS = {"scripts/core/dice.gd", "scripts/core/steady_run.gd"}
ROLL = re.compile(r"(?<![\w.])(randf|randi|randf_range|randi_range|randfn|randomize|seed)\(|\.(pick_random|shuffle|randomize)\(")


def code_of(line: str) -> str:
    """The line without its comment and without the text inside its quotes, so a word in a string or a note is not a throw."""
    line = re.sub(r'"(?:[^"\\]|\\.)*"', '""', line)
    line = re.sub(r"'(?:[^'\\]|\\.)*'", "''", line)
    return line.split("#", 1)[0]


def main() -> int:
    broken = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        name = path.relative_to(ROOT).as_posix()
        if name in THEIRS:
            continue
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if ROLL.search(code_of(line)):
                broken.append("%s:%d: %s" % (name, number, line.strip()[:120]))
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
