"""CLAUDE.md, audio: every sound asked for as Sfx.cue("owner", "event", ...) must be registered, under that owner and that event.

The game resolves an owner in two places (scripts/core/sfx.gd, `sound_of`):
- a spell, by its name: the spell's own `sounds` dictionary in data/spells/*.tres (for example `sounds = {"whoosh": "barbs__whoosh"}`);
- anything else, by a key of data/sounds.json, which has the shape {owner: {event: sound_name}}.
Both are checked here. A cue whose arguments are not both plain quoted strings cannot be read from the file, so it is skipped.

Run alone:  python -I tests/static/sound_cues_registered.py     (exit code 0 means every cue is registered; each break prints "path:line: what")
Standard library only.
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
CUE = re.compile(r'Sfx\.cue\(\s*"([^"]*)"\s*,\s*"([^"]*)"')
SPELL_NAME = re.compile(r'^spell_name = "([^"]+)"', re.MULTILINE)
SPELL_SOUNDS = re.compile(r"^sounds = \{(.*)\}\s*$", re.MULTILINE)
PAIR = re.compile(r'"([^"]+)"\s*:\s*"([^"]+)"')


def spell_sounds() -> dict:
    """{spell name: {event: sound name}} from every spell's data file."""
    found = {}
    for path in sorted((ROOT / "data" / "spells").glob("*.tres")):
        text = path.read_text(encoding="utf-8", errors="replace")
        name = SPELL_NAME.search(text)
        if not name:
            continue
        block = SPELL_SOUNDS.search(text)
        found[name.group(1)] = dict(PAIR.findall(block.group(1))) if block else {}
    return found


def main() -> int:
    table = json.loads((ROOT / "data" / "sounds.json").read_text(encoding="utf-8"))
    spells = spell_sounds()
    broken = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        relative = path.relative_to(ROOT).as_posix()
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            for owner, event in CUE.findall(line.split("#", 1)[0]):
                if owner in spells:
                    if event not in spells[owner]:
                        broken.append('%s:%d: Sfx.cue asks spell "%s" for the event "%s", which its sounds do not have' % (relative, number, owner, event))
                elif owner not in table:
                    broken.append('%s:%d: Sfx.cue names the owner "%s", which is neither a spell nor a key of data/sounds.json' % (relative, number, owner))
                elif event not in table[owner]:
                    broken.append('%s:%d: Sfx.cue names the event "%s" under "%s", which data/sounds.json does not have' % (relative, number, event, owner))
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
