"""CLAUDE.md, GDScript traps: never load() a texture inside _draw(); it reads the disk every frame. Use preload() at the top of the script.

A `func _draw(` body is the lines after it up to the next line that starts with `func ` or with no indent. Any `load(` in that body is a break.
`preload(` is fine.

Run alone:  python -I tests/static/no_load_in_draw.py     (exit code 0 means no _draw() loads; each break prints "path:line: the line")
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
LOAD = re.compile(r"(?<![\w.])load\(")


def main() -> int:
    broken = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        relative = path.relative_to(ROOT).as_posix()
        inside = False
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if line.startswith("func "):
                inside = line.startswith("func _draw(")
                continue
            if line and not line[0].isspace() and not line.startswith("#"):
                inside = False  # a line with no indent ends the function
            if inside and LOAD.search(line.split("#", 1)[0]):
                broken.append("%s:%d: %s" % (relative, number, line.strip()[:120]))
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
