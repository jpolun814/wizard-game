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
    return "".join(json.dumps(r, separators=(",", ":")) + "\n" for r in records)  # (as compact as the game writes them: some tools sieve by the text)


def write(folder, name, records, packed=True):
    """One log of these records in `folder`; its path."""
    data = text(records).encode()
    path = os.path.join(folder, name + (".jsonl.zst" if packed else ".jsonl"))
    with open(path, "wb") as f:
        f.write(zstandard.ZstdCompressor().compress(data) if packed else data)
    return path


def game(me=1, other=2, other_name="Wizard2", ticks=700):
    """A short game as the game writes it: this person (`me`), moving, pressing and drawing spells, and another wizard (`other`) that throws shots at
    them. The other comes first in every tick, and is written down as a person's too, as on a machine that joined a game."""
    records = [dict(t=0.0, type="head", seed=1, stage=1, world="World", biome="castle")]
    for k in range(1, ticks):
        t = round(k * 0.05, 2)
        x = 100 + 5 * (k % 40)
        records += [wizard(t, other, name=other_name, x=500 if k > 200 else 5000), wizard(t, me, x=x, vx=100 if (k // 20) % 2 else -100)]
        records.append(dict(t=t, type="person", x=x, y=200, vx=100, vy=0, floor=True, stamina=100, max_stamina=100, drawing=False, anim="run"))
        records.append(dict(t=t, type="mouse", x=x, y=100))
        if k % 40 == 0:
            records += [dict(t=t, type="key", key="D", down=True), dict(t=t, type="click", button=1, down=True, x=x, y=100)]
        if k % 40 == 2:
            records.append(dict(t=t, type="key", key="D", down=False))
        if k % 40 == 6:
            records.append(dict(t=t, type="click", button=1, down=False, x=x, y=100))
            records.append(dict(t=t, type="cast", id=me, spell="Fireball", targeting="point", x=x, y=200, aim=0.0, stamina=90))
        if k == 100:
            records.append(dict(t=t, type="page", id=me, page="Ignite", x=x, y=200))
        if k % 80 == 19:
            records.append(dict({"with": "Fireball"}, t=t, type="hit", victim=me, by=other, amount=30, max_stamina=100, x=x, y=200))
        if k % 40 == 10:
            records.append(dict(t=t, type="new", id=1000 + k, owner=other, x=x + 300, y=200, shot=True, **{"class": "Fireball"}))
        if 10 < k % 40 < 20:
            records.append(dict(t=t, type="object", id=1000 + k - k % 40 + 10, owner=other, x=x + 300 - 30 * (k % 40 - 10), y=200, **{"class": "Fireball"}))
    return records
