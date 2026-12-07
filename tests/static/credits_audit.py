"""CLAUDE.md, art rule 4: every picture, font and sound in the project is credited in art/CREDITS.md (CC0 assets are listed too).

A picture or font under art/ is covered when a backticked path in the FIRST cell of a table row of art/CREDITS.md matches it. A path is a prefix:
`art/tiles/cemetery.png` covers that one file and `art/backgrounds/cemetery/` covers everything in the folder. A `<name>` or `*` in a path stands
for any text (`art/fx/fire_<height>` covers `art/fx/fire_3.png`).

A sound under audio/ is named `audio/<owner>__<event>_<n>`; the Sound tables credit it by EVENT, a backticked word in the first cell (`ice`,
`hurt_voice_*`). A sound is covered when its event (the part after the owner, without the trailing number) matches one of those words.

Files under art/wizard_parts and art/chars are made by the owner's own scripts and are skipped, as are .import and .uid sidecar files.
Uncovered files are printed by folder with a count, not one line per file.

Run alone:  python -I tests/static/credits_audit.py     (exit code 0 means every file is credited; each folder with a gap prints one line)
Standard library only.
"""

import re
import sys
from collections import Counter
from fnmatch import fnmatch
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
CREDITS = ROOT / "art" / "CREDITS.md"
FOLDERS = ["art", "audio"]
SKIPPED = ("art/wizard_parts/", "art/chars/")
SKIPPED_SUFFIXES = (".import", ".uid")
BACKTICKED = re.compile(r"`([^`]+)`")
EVENT_OF = re.compile(r"^(?:.+?__)?(.+?)(_\d+)?$")  # audio/<owner>__<event>_<n>: keep <event>; a file with no owner is <event>_<n>


def credited_words() -> tuple:
    """(path patterns, event patterns): every backticked word in the first cell of a table row."""
    paths, events = [], []
    for line in CREDITS.read_text(encoding="utf-8").splitlines():
        if not line.startswith("|"):
            continue
        cells = line.split("|")
        if len(cells) < 3:
            continue
        for word in BACKTICKED.findall(cells[1]):
            word = re.sub(r"<[^>]*>", "*", word.strip())
            if "/" in word:
                paths.append(word)
            else:
                events.append(word)
    return paths, events


def files_to_credit() -> list:
    found = []
    for folder in FOLDERS:
        base = ROOT / folder
        if not base.exists():
            continue
        for path in base.rglob("*"):
            if not path.is_file():
                continue
            relative = path.relative_to(ROOT).as_posix()
            if relative.startswith(SKIPPED) or path.name.endswith(SKIPPED_SUFFIXES):
                continue
            found.append(relative)
    return sorted(found)


def covered(relative: str, paths: list, events: list) -> bool:
    if any(fnmatch(relative, pattern + "*") for pattern in paths):
        return True
    if relative.startswith("audio/"):
        match = EVENT_OF.match(Path(relative).stem)
        if match:
            event = match.group(1)
            return any(fnmatch(event, word) for word in events)
    return False


def main() -> int:
    paths, events = credited_words()
    gaps = Counter()
    for relative in files_to_credit():
        if not covered(relative, paths, events):
            gaps[relative.rsplit("/", 1)[0] + "/"] += 1
    for folder, count in sorted(gaps.items()):
        print("%s  %d uncredited file(s)" % (folder, count))
    return 1 if gaps else 0


if __name__ == "__main__":
    sys.exit(main())
