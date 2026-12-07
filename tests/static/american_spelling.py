"""CLAUDE.md, code style: American spelling everywhere, including code and comments (color, not colour; center; gray).

Each British word from WORDS, matched as a whole word and in any case, is a break in scripts/. A word with a `_` or a letter before it is not
matched (so `colour_name` is not a hit on its own); a whole word inside a comment or a string IS a hit, because players and readers see those too.

The scan prints the findings; it does not fix them. Over 40 lines are grouped by word, and the first 40 are shown.

Run alone:  python -I tests/static/american_spelling.py     (exit code 0 means none found; each break prints "path:line: the word")
Standard library only.
"""

import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
WORDS = [
    "colour", "colours", "coloured", "centre", "centred", "grey", "greys", "armour", "behaviour", "neighbour", "neighbours", "defence", "favour",
    "honour", "labour", "flavour", "harbour", "vapour", "odour", "rumour", "tyre", "metre", "metres", "theatre", "fibre", "litre", "manoeuvre",
    "ageing", "cosy", "travelled", "travelling", "cancelled", "cancelling", "modelled", "modelling", "signalled", "jewellery", "catalogue",
    "programme", "sceptre", "plough", "mould", "smoulder", "practise", "licence", "judgement",
]
PATTERN = re.compile(r"(?<![\w])(%s)(?![\w])" % "|".join(WORDS), re.IGNORECASE)
SHOWN = 40


def main() -> int:
    found = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        relative = path.relative_to(ROOT).as_posix()
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            for match in PATTERN.finditer(line):
                found.append((match.group(1).lower(), "%s:%d: %s" % (relative, number, match.group(1))))
    if len(found) <= SHOWN:
        for _, text in found:
            print(text)
    else:
        by_word = defaultdict(list)
        for word, text in found:
            by_word[word].append(text)
        print("%d British spellings found, grouped by word (first %d shown):" % (len(found), SHOWN))
        shown = 0
        for word in sorted(by_word):
            for text in by_word[word]:
                if shown < SHOWN:
                    print(text)
                    shown += 1
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
