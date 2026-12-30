"""Measures the limits of a person's body from the play recordings, for holding the AI wizards to them.

Reads every match and network log (the person's own in user://match_logs, written by MatchRecorder, and the ones other players sent from network matches in
user://received_logs) and prints, with the median and the middle half (25th to 75th percentile) of each:

- stroke time: a mouse button down to the last button up, for strokes that cast a spell (a `cast` of theirs just after), per spell;
- chord gap: in a stroke drawn with two or three buttons, the time from the first button down to the last one down;
- typing: seconds a letter, from the `typed` records (the chant words as they are typed);
- reading: from a new page in the book (a `book` record of theirs that adds a spell) to the first cast of that spell (mostly how long until it was wanted);
- look: how long the book stays open at a new page (Tab reads a page and opens the book at it; the next Tab or Escape shuts it);
- cast_gap: from a cast to the next mouse button down (no misfire between), split into repeating the same spell and switching to a different one;
- reaction: from a shot thrown by someone else appearing near the person (a `new` record, a shot, not by the person) or from being hurt
  (a `hit` record on them) to the person's next key or button going down.

Writes the figures as JSON (default data/ai/human_limits.json) for the brains to read.

    python -I tools/measure_human.py [--out data/ai/human_limits.json]
"""
import argparse
import json
import os
import statistics
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import log_reader


def user_dir():
    return os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "wizard-game")


def spread(values):
    values = sorted(v for v in values if v is not None)
    if not values:
        return None
    q = statistics.quantiles(values, n=4) if len(values) >= 4 else [values[0], statistics.median(values), values[-1]]
    return {"n": len(values), "median": round(statistics.median(values), 3), "p25": round(q[0], 3), "p75": round(q[2], 3)}


def this_persons_name(path):
    """The name of the wizard the log's person played, or None."""
    me = log_reader.this_person(path)
    return next((r["name"] for r in log_reader.read(path, only=('"wizard"',), report=False) if r["type"] == "wizard" and r["id"] == me), None)


def persons_logs(root):
    """This machine's own games, and those other machines sent it (received_logs/peer<id>_<their name for it>). A game played on this computer as
    both can be in the two folders: a sent one is left out if this folder's log of that name is of the same wizard."""
    own = log_reader.games(os.path.join(root, "match_logs"))
    named = {os.path.basename(path): path for path in own}
    for path in log_reader.find(os.path.join(root, "received_logs")):
        original = os.path.basename(path).partition("_")[2]
        if original not in named or this_persons_name(named[original]) != this_persons_name(path):
            own.append(path)
    return own


def measure(paths):
    strokes = {}      # spell -> [seconds]
    chord_gaps = []
    letters = []
    reading = []
    reactions = []
    looks = []
    cast_gaps = []
    cast_gaps_same = []
    cast_gaps_switch = []
    for path in paths:
        me = log_reader.this_person(path)
        if me is None:
            continue
        look_from = None  # a new page came into the book at this time, and the book has not been opened since
        held = set()
        stroke_start = None
        downs = []
        last_up = None
        stroke_time = None
        pending_gap = None
        last_cast_t = None
        last_cast_spell = None
        pending_cast_gap = None
        book = None
        new_pages = {}    # spell -> time it came into the book
        typing_prev = None
        stimuli = []      # times of things to react to, waiting for the next key down
        for r in log_reader.read(path):
            t, kind = r["t"], r["type"]
            if kind in ("key", "click"):
                down = r["down"]
                if kind == "key" and r["key"] in ("Tab", "Escape") and not down and look_from is not None and t - look_from > 0.2:
                    if t - look_from < 60.0:
                        looks.append(t - look_from)  # the book is shut again: the page has been read
                    look_from = None
                if down:
                    for s in stimuli:
                        if 0.08 <= t - s <= 1.5:
                            reactions.append(t - s)
                    stimuli = []
                if kind == "click" and r["button"] in (1, 2, 3):
                    code = r["button"]
                    if down:
                        if not held:
                            stroke_start = t
                            downs = []
                            if last_cast_t is not None:
                                if 0.0 <= t - last_cast_t <= 15.0:
                                    pending_cast_gap = (t - last_cast_t, last_cast_spell)
                                last_cast_t = None
                        held.add(code)
                        downs.append(t)
                    elif code in held:
                        held.discard(code)
                        if not held and stroke_start is not None:
                            stroke_time = t - stroke_start
                            last_up = t
                            gap = downs[-1] - downs[0] if len(downs) > 1 else None
                            stroke_start = None
                            pending_gap = gap
                            continue
            elif kind == "misfire" and r["id"] == me:
                last_cast_t = None
                pending_cast_gap = None
            elif kind == "cast" and r["id"] == me:
                spell = r["spell"]
                if last_up is not None and t - last_up < 0.2 and stroke_time is not None:
                    strokes.setdefault(spell, []).append(stroke_time)
                    if pending_gap is not None:
                        chord_gaps.append(pending_gap)
                    if pending_cast_gap is not None:
                        cg, prev_spell = pending_cast_gap
                        cast_gaps.append(cg)
                        if spell == prev_spell:
                            cast_gaps_same.append(cg)
                        else:
                            cast_gaps_switch.append(cg)
                        pending_cast_gap = None
                    last_up = None
                last_cast_t = t
                last_cast_spell = spell
                if spell in new_pages:
                    reading.append(t - new_pages.pop(spell))
            elif kind == "typed":
                words = r["text"]
                if typing_prev is not None and len(words) == len(typing_prev[1]) + 1 and t - typing_prev[0] < 2.0:
                    letters.append(t - typing_prev[0])
                typing_prev = (t, words)
            elif kind == "book" and r["id"] == me:
                pages = set(p for p in r["pages"] if not p.startswith("chant:"))
                for p in pages - (book or set()):
                    if book is not None:  # (the first record is the starting book: nothing new to read)
                        new_pages[p] = t
                        look_from = t
                book = pages
            elif kind == "new" and r["shot"]:
                if r["owner"] not in (None, me):
                    stimuli.append(t)
            elif kind == "hit" and r["victim"] == me:
                stimuli.append(t)
    return {
        "strokes": {k: spread(v) for k, v in sorted(strokes.items())},
        "chord_gap": spread(chord_gaps),
        "cast_gap": spread(cast_gaps),
        "cast_gap_same": spread(cast_gaps_same),
        "cast_gap_switch": spread(cast_gaps_switch),
        "letter": spread(letters),
        "reading": spread(reading),
        "look": spread(looks),
        "reaction": spread(reactions),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="data/ai/human_limits.json")
    args = parser.parse_args()
    root = user_dir()
    paths = persons_logs(root)
    paths = [p for p in paths if os.path.getsize(p) > 500]  # (packed: a world hardly played)
    result = measure(paths)
    result["files"] = len(paths)
    if not any(result["strokes"].values()):
        print("no person's strokes found in %d match logs: not writing %s (play a match first)" % (len(paths), args.out))
        return
    print(json.dumps({k: v for k, v in result.items() if k != "strokes"}, indent=1))
    for spell, s in result["strokes"].items():
        print("%-16s %s" % (spell, s))
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=1)
    print("wrote", args.out)


if __name__ == "__main__":
    main()
