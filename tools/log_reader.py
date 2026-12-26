"""Reads the game's logs: JSON Lines (jsonlines.org), packed with Zstandard once a log is finished (`.jsonl.zst`), plain while it is being written
(`.jsonl`). See scripts/core/json_log.gd for the format and match_recorder.gd and duel_log.gd for the records.

Needs the zstandard package: python -m pip install --isolated --index-url https://pypi.org/simple zstandard

A tool run with `python -I` does not look beside itself for modules, so it imports this one with:

    sys.path.append(os.path.dirname(os.path.abspath(__file__)))
    import log_reader
"""
import glob
import io
import json
import os
import sys

import zstandard

PLAIN = ".jsonl"
PACKED = ".jsonl.zst"


def read(path, only=None, report=True):
    """The records of one log, in order, as dicts. A damaged record (not JSON, no number for its time `t`, no `type`, a wizard with no id, or a line cut
    short at the end) is left out, and its file and line are named on stderr unless `report` is off (for a second pass over the same log). With `only`, a
    list of strings, lines holding none of them are passed over unparsed and unchecked (a full log is large)."""
    if path.endswith(PACKED):
        stream = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(open(path, "rb"), closefd=True), encoding="utf-8", errors="replace")
    else:
        stream = open(path, encoding="utf-8", errors="replace")
    with stream:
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
                yield record
            elif report:
                print(f"{path}:{number}: damaged record left out: {line.strip()[:80]}", file=sys.stderr)


def _whole(record):
    if not isinstance(record, dict) or not isinstance(record.get("type"), str):
        return False
    if not isinstance(record.get("t"), (int, float)):
        return False
    # (a duel log tells its wizards apart by `who`)
    return record["type"] != "wizard" or "id" in record or "who" in record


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
