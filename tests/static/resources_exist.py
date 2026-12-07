"""Every file a script, scene or resource points at (`res://...`) exists, is held by git, and, if it is a picture, sound or font, has its .import file.

A file that is left out of a commit works on the machine that made it and breaks everywhere else. A picture or sound with no .import file is not
imported, so the game cannot load it from an exported build.

Run alone:  python -I tests/static/resources_exist.py     (exit code 0 means all is well; each problem prints one line)
Standard library only. Paths that are only a start (ending in "/"), that hold a wildcard or a format code (%), or that are built at run time are skipped.
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
FOLDERS = ["scripts", "scenes", "data", "ui", "fonts", "music"]  # where the pointers are (not addons, not art_source, not tests)
EXTENSIONS = {".gd", ".tscn", ".tres", ".godot", ".cfg"}
IMPORTED = {".png", ".jpg", ".jpeg", ".svg", ".webp", ".ogg", ".wav", ".mp3", ".ttf", ".otf", ".woff", ".woff2"}
PATH = re.compile(r'res://[^"\'\s)\],;]+')


def tracked() -> set:
    out = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True).stdout
    return set(out.splitlines())


def main() -> int:
    held = tracked()
    problems = {}
    files = [ROOT / "project.godot"]
    for folder in FOLDERS:
        if (ROOT / folder).exists():
            files += [p for p in (ROOT / folder).rglob("*") if p.suffix in EXTENSIONS]
    for file in files:
        where = file.relative_to(ROOT).as_posix()
        for number, line in enumerate(file.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if file.suffix == ".gd" and line.strip().startswith("#"):
                continue
            for found in PATH.findall(line):
                target = found[len("res://"):]
                if target.endswith("/") or "*" in target or "%" in target or "{" in target or "." not in Path(target).name:
                    continue
                wrong = None
                if not (ROOT / target).exists():
                    wrong = "does not exist"
                elif target not in held:
                    wrong = "is not held by git"
                elif Path(target).suffix in IMPORTED and (target + ".import") not in held:
                    wrong = "has no .import file held by git"
                if wrong:
                    problems.setdefault("%s %s" % (found, wrong), "%s:%d" % (where, number))
    for what, first in sorted(problems.items()):
        print("%s  (first at %s)" % (what, first))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
