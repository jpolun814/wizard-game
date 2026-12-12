"""A node that keeps acting on a person's body must say what a replay is to ask of it (see Rewind).

A script that joins the group "touchers" or "pullers", or has a `touch` or `pull_on` hook, is asked
again for every tick a correction plays over. If what its hook reads changes (an age, a place) it
gives `rewind_state()` and `rewind_to()`, so the replay asks it as it was on that tick. If nothing it
reads changes, or it keeps its own record by tick, it says so in a line that starts `## Rewind:`.
A script with a hook and neither fails here, so a new spell cannot repeat the mistakes of the Geyser
and the Updraft (asked as it is now, for ticks it was not yet there).

Run alone:  python -I tests/static/rewinds_what_acts_on_a_body.py     (exit code 0 means none)
Standard library only.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
HOOK = re.compile(r"^func (touch|pull_on)\(", re.M)
JOINS = re.compile(r"add_to_group\(\s*[&\"']+(touchers|pullers)\b")
STATE = re.compile(r"^func rewind_state\(", re.M)
SAYS = re.compile(r"^## Rewind:", re.M)


def main() -> int:
    broken = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        text = path.read_text(encoding="utf-8")
        name = path.relative_to(ROOT).as_posix()
        hooked = bool(HOOK.search(text))
        joins = bool(JOINS.search(text))
        if joins and not hooked and "class_name" in text and "cast_spawn" not in name and "wizard_step" not in name:
            broken.append(f"{name}: joins the group of nodes a replay asks, and has no touch or pull_on")
        if hooked and not (STATE.search(text) or SAYS.search(text)):
            broken.append(f"{name}: has a replay hook and says nothing of what to rewind (rewind_state or a '## Rewind:' line)")
        if STATE.search(text) and not re.search(r"^func rewind_to\(", text, re.M):
            broken.append(f"{name}: has rewind_state and no rewind_to")
    for line in broken:
        print(line)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
