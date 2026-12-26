"""Reads the game's logs: JSON Lines (jsonlines.org), packed with Zstandard once a log is finished (`.jsonl.zst`), plain while it is being written
(`.jsonl`). See scripts/core/json_log.gd for the format and match_recorder.gd and duel_log.gd for the records.

Needs the zstandard package: python -m pip install --isolated --index-url https://pypi.org/simple zstandard

A tool run with `python -I` does not look beside itself for modules, so it imports this one with:

    sys.path.append(os.path.dirname(os.path.abspath(__file__)))
    import log_reader
"""
import collections
import glob
import io
import json
import os
import sys

import zstandard

PLAIN = ".jsonl"
PACKED = ".jsonl.zst"
# the logs of whole games: one played here, and one played over the network (match_recorder.gd)
GAMES = ("match_*", "net_*")

# The fields the game always writes in the records the tools take fields from, one set for each writer (see the top of match_recorder.gd and of
# duel_log.gd; the play logs are those of a recorder since removed: convert_old_logs.py). A record holding none of its type's sets was spliced: two lines
# written into one another can still be JSON.
_FIELDS = {
    "wizard": (frozenset("id name kind level x y vx vy facing floor stamina max_stamina flags anim goal target cooldown".split()),
               frozenset("who x y vx vy stamina max_stamina drawing floor".split())),
    "person": (frozenset("x y vx vy floor stamina max_stamina drawing".split()),),
    "cast": (frozenset(("id", "spell")), frozenset(("who", "spell"))),
    "decision": (frozenset(("id", "choice", "gap")),),
    "hit": (frozenset(("victim", "by", "with", "amount")), frozenset(("who", "amount"))),
    "fall": (frozenset(("id",)), frozenset(("name", "by_you"))),
    "new": (frozenset("id class owner shot x y".split()),),
    "object": (frozenset("id class owner x y".split()),),
    "gone": (frozenset("id class owner x y".split()),),
    "book": (frozenset(("pages",)),),
    "states": (frozenset(("id", "states")),),
    "key": (frozenset(("key", "down")),),
    "click": (frozenset(("button", "down")),),
    "typed": (frozenset(("text",)),),
    "perf": (frozenset("frames gap_min gap_mean gap_max parts context".split()),),
    "hitch": (frozenset("gap_ms process_ms physics_ms cpu_ms gpu_ms parts context".split()),),
}
# The play logs' records that are told in fewer fields than another writer's of the same type: whole only when they hold these and no others (`by` may
# be missing), since a spliced record of the other writer holds them too.
_PLAY = {"new": frozenset("t type class x y by".split())}


def read(path, only=None, report=True):
    """The records of one log, in order, as dicts. A damaged record (not JSON, no number for its time `t`, no `type`, without the fields its type always
    has, or a line cut short at the end) is left out, and its file and line are named on stderr. A packed log that will not decompress is named there too,
    and gives the records before the damage. With `report` off nothing is named (for a second pass over the same log). With `only`, a list of strings,
    lines holding none of them are passed over unparsed and unchecked (a full log is large)."""
    if path.endswith(PACKED):
        stream = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(open(path, "rb"), closefd=True), encoding="utf-8", errors="replace")
    else:
        stream = open(path, encoding="utf-8", errors="replace")
    with stream:
        number = 0
        try:
            for number, line in enumerate(stream, 1):
                if only is not None and not any(wanted in line for wanted in only):
                    continue
                record = None
                if line.endswith("\n"):
                    try:
                        record = json.loads(line)
                    except ValueError:
                        pass
                if _whole(record):
                    # (on a machine that joined a game the AI's wizards have no brain, so they are written down as a person's)
                    if record["type"] == "wizard" and str(record.get("name", "")).startswith("Rival"):
                        record["kind"] = "brain"
                    yield record
                elif report:
                    print(f"{path}:{number}: damaged record left out: {line.strip()[:80]}", file=sys.stderr)
        except zstandard.ZstdError as error:
            if report:
                print(f"{path}: does not decompress after line {number}, the rest is left out: {error}", file=sys.stderr)


def _whole(record):
    if not isinstance(record, dict) or not isinstance(record.get("type"), str):
        return False
    if not isinstance(record.get("t"), (int, float)):
        return False
    shapes = _FIELDS.get(record["type"])
    if shapes is None or any(record.keys() >= shape for shape in shapes):
        return _parts_whole(record)
    play = _PLAY.get(record["type"])
    return play is not None and record.keys() <= play and record.keys() >= play - {"by"}


def _parts_whole(record):
    """A performance window tells each part of the game as [total, worst] and a hitch as one number: a splice inside `parts` keeps every field's name."""
    if record["type"] == "perf":
        return all(isinstance(part, list) and len(part) == 2 for part in record["parts"].values())
    return record["type"] != "hitch" or all(isinstance(part, (int, float)) for part in record["parts"].values())


def stem(path):
    """The path without a log's ending."""
    for ending in (PACKED, PLAIN):
        if path.endswith(ending):
            return path[: -len(ending)]
    return path


def find(folder, pattern="*", recursive=False):
    """The logs in a folder whose names (without the ending) match `pattern`, sorted by name; with `recursive`, in the folders under it too. A log found both
    plain and packed (the program stopped between writing one and removing the other) is given once, packed."""
    found = {}
    for ending in (PLAIN, PACKED):
        where = os.path.join(folder, "**", pattern + ending) if recursive else os.path.join(folder, pattern + ending)
        for path in glob.glob(where, recursive=recursive):
            found[stem(path)] = path
    return [found[key] for key in sorted(found)]


def games(folder, recursive=False, also=()):
    """The logs of whole games in a folder, and those matching the patterns in `also` (see `find`), oldest first: by the name after its kind, which
    begins with the day and the time."""
    found = [path for pattern in GAMES + tuple(also) for path in find(folder, pattern, recursive)]
    return sorted(found, key=lambda path: (os.path.basename(path).partition("_")[2], path))


def this_person(path):
    """The id of the wizard played at the machine that wrote this log: the one its `person` records are of. None where it has none. On a machine that
    joined a game the others' wizards are written down as a person's too (none of them has a brain there), so the kind alone does not say which."""
    person, wizards = {}, collections.defaultdict(list)  # t -> where the person was; t -> [(id, x, y)]
    for r in read(path, only=('"wizard"', '"person"'), report=False):
        if r["type"] == "person":
            person[r["t"]] = (r["x"], r["y"])
        elif r["type"] == "wizard" and r.get("kind") == "person":
            wizards[r["t"]].append((r["id"], r["x"], r["y"]))
    matches = collections.Counter()
    for t, (x, y) in person.items():
        matches.update(i for i, wx, wy in wizards.get(t, ()) if abs(wx - x) <= 2 and abs(wy - y) <= 2)
    return matches.most_common(1)[0][0] if matches else None


def half_seconds():
    """A sieve for one log's wizard records, which may come more often than the figures count in: `keep(id, t)` is true for the first of each wizard's
    half seconds."""
    last = {}

    def keep(i, t):
        bucket = int(t // 0.5)
        before = last.get(i)
        if before is not None and before[0] == bucket and t >= before[1]:
            return False
        last[i] = (bucket, t)
        return True

    return keep
