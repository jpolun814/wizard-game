"""Makes ai_tools/yardstick/: a frozen copy of the AI wizards' deciding code, every class renamed with a "Was" in front, so that a changed brain can be set
against the one it replaced (ai_tools/arena/ai_arena.tscn). The copy is taken from a commit, not from the working files, so it can be made again exactly.
Made once from the commit before the 2026-11-30 rewrite of the AI's decisions; do not move it, or the opponent moves.

    python tools/make_yardstick.py COMMIT

Running it overwrites the copy, and the copy has been patched by hand since so that it still runs against the game. Carry those patches over afterwards
(git log -- ai_tools/yardstick).

Left shared, because they are the body, the eyes and the map of ways, not decisions: eyes, move_map, move_body,
room_scan. If one of those changes how it behaves, the yardstick changes with it.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "ai_tools", "yardstick")
SHARED = ["eyes", "move_map", "move_body", "room_scan"]
OTHERS = ["scripts/spells/spell_facts.gd", "scripts/wizard/wizard_route.gd"]  # (not in the brain's folder, but part of how it decides)


def git(*args):
    return subprocess.run(["git", "-C", ROOT] + list(args), check=True, capture_output=True).stdout.decode("utf-8")


def main():
    commit = sys.argv[1]
    paths = [p for p in git("ls-tree", "--name-only", commit, "scripts/brain/").split() if p.endswith(".gd")]
    paths = [p for p in paths if os.path.basename(p)[:-3] not in SHARED] + OTHERS
    texts = {p: git("show", "%s:%s" % (commit, p)) for p in paths}
    classes = []
    for text in texts.values():
        classes += re.findall(r"^class_name (\w+)", text, re.M)
    pattern = re.compile(r"\b(" + "|".join(classes) + r")\b")
    os.makedirs(OUT, exist_ok=True)
    for path, text in texts.items():
        text = text.replace('var key := "%d %s', 'var key := "was %d %s')  # (the cache in the shared map holds each planner's own kind of entry)
        with open(os.path.join(OUT, "was_" + os.path.basename(path)), "w", encoding="utf-8", newline="") as f:
            f.write(pattern.sub(lambda m: "Was" + m.group(1), text).replace("res://data/ai/knobs.json", "res://ai_tools/yardstick/knobs.json"))
    with open(os.path.join(OUT, "knobs.json"), "w", encoding="utf-8", newline="") as f:  # its stored settings, which the new brain has none of
        f.write(git("show", "%s:data/ai/knobs.json" % commit))
    print("wrote %d files from %s to %s (%d classes renamed)" % (len(texts), commit, OUT, len(classes)))


if __name__ == "__main__":
    main()
