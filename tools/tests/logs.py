"""Small logs made for the tests of the tools, in temporary folders: records as the game writes them."""
import json
import os
import sys

import zstandard

TOOLS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.append(TOOLS)


def wizard(t, who=1, kind="person", **changed):
    record = dict(t=t, type="wizard", id=who, name="Wizard%d" % who, kind=kind, level=0 if kind == "person" else 9, x=100 * who, y=200, vx=0, vy=0,
                  facing=1, floor=True, stamina=100, max_stamina=100, flags="-", anim="idle", goal=None, target=None, cooldown=0.0)
    record.update(changed)
    return record


def text(records):
    return "".join(json.dumps(r) + "\n" for r in records)


def write(folder, name, records, packed=True):
    """One log of these records in `folder`; its path."""
    data = text(records).encode()
    path = os.path.join(folder, name + (".jsonl.zst" if packed else ".jsonl"))
    with open(path, "wb") as f:
        f.write(zstandard.ZstdCompressor().compress(data) if packed else data)
    return path
