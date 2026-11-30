"""Fails where something typed by hand decides how often, or which spell, an AI wizard casts. The owner's aim: it works that out from what spells do and from
what is going on. Looks for: a wait written into a spell's data, a spell named in the brain's code, a wait or a pause set to a typed number, and the
stamina threshold that stops it attacking. It has no list of exceptions: one is the owner's to grant.

    python tools/ai_rules_check.py [--all]      (--all: every line found, not the first few of each kind)

It finds only these patterns. A hand rule written another way gets past it: tools/ai_follows_facts.py tests what the AI does, not how the code reads.
Not yet in tools/test.py: it fails on today's code, and goes in when it passes."""
import glob, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NUMBER = r"-?\d+(?:\.\d+)?"
WAITS = r"(?:rest|wait|cooldown|pause|gap)"


def lines_of(pattern):
    for path in sorted(glob.glob(os.path.join(ROOT, pattern))):
        with open(path, encoding="utf-8") as f:
            for number, line in enumerate(f, 1):
                yield os.path.relpath(path, ROOT).replace("\\", "/"), number, line.rstrip()


def main():
    names = []
    found = {"a wait written into a spell's data": [], "a spell named in the brain": [], "a wait or pause typed in the brain": [], "the stamina threshold on attacking": []}
    for path, number, line in lines_of("data/spells/*.tres"):
        named = re.match(r'spell_name = "([^"]+)"', line)
        if named:
            names.append(named.group(1))
        if line.startswith("helps") and re.search(r'"\w*%s\w*"\s*:' % WAITS, line):
            found["a wait written into a spell's data"].append((path, number, line))
    typed = [
        re.compile(r"^const\s+[A-Z_]*(?:REST|WAIT|COOLDOWN|PAUSE|GAP)[A-Z_]*\s*:?=\s*" + NUMBER),
        re.compile(r"\b\w*%s\w*(?:\[[^\]]*\])?\s*=\s*(?!0(?:\.0)?\s*$)(?:%s\s*$|float\(helps|WizardBrain\.[A-Z_]+|lerpf\()" % (WAITS, NUMBER)),
    ]
    for path, number, line in lines_of("scripts/brain/*.gd"):
        code = line.split("#")[0].rstrip()
        if any('"%s"' % name in code for name in names):
            found["a spell named in the brain"].append((path, number, line))
        if any(pattern.search(code.strip()) for pattern in typed):
            found["a wait or pause typed in the brain"].append((path, number, line))
        if re.search(r'recharging = true|knob\("res_(?:lo|hi|exit)"', code):
            found["the stamina threshold on attacking"].append((path, number, line))
    total = 0
    for kind, hits in found.items():
        total += len(hits)
        print("%s %s: %d" % ("FAIL" if hits else "ok  ", kind, len(hits)))
        for path, number, line in hits if "--all" in sys.argv else hits[:6]:
            print("       %s:%d  %s" % (path, number, line.strip()[:110]))
        if len(hits) > 6 and "--all" not in sys.argv:
            print("       ... and %d more (--all)" % (len(hits) - 6))
    print("%d lines break the rule" % total)
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
