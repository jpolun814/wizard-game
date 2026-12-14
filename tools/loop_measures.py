# /// script
# requires-python = ">=3.10"
# dependencies = ["zstandard"]
# ///
"""Measures how the match loop plays, from the owner's match logs.

Written for docs/handoff/32_charging_and_levels.md section 10 (ported from the
throwaway scripts in docs/handoff/32_measure/, which it replaces). Run it with:

    uv run --isolated --with zstandard python -I tools/loop_measures.py [LOGS_FOLDER]

LOGS_FOLDER defaults to %APPDATA%/Godot/app_userdata/wizard-game/match_logs.

It keeps only the matches that are worlds of type "World" with a person wizard,
20 or more key records, 30 s or more of play and at least one AI (brain) wizard.
It prints the measures for all those worlds, then for the worlds with 7 AI.

Every record is read from the log, so the script does not depend on the game's
code: a log is a stream of records with a "type" and a time "t".
"""
import collections
import glob
import io
import json
import math
import os
import statistics
import sys
from multiprocessing import Pool

import zstandard

DEFAULT_LOGS = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata",
                            "wizard-game", "match_logs")

# Only lines holding a record type we use are parsed: a full log is large.
RECORD_TYPES = ('"type":"head"', '"type":"wizard"', '"type":"cast"', '"type":"hit"',
                '"type":"fall"', '"type":"page"', '"type":"book"', '"type":"click"',
                '"type":"key"')

# Spells that defend: casting one within 1.5 s of an AI cast near you is a defense.
DEFENSE = {"Barrier", "Decoy", "Stone Wall", "Smoke Screen", "Gust", "Eclipse", "Sneak",
           "Blizzard", "Ice Prison", "Mudslide", "Silence", "Crimson Veil",
           "Obsidian Armor", "Shadow Step"}

# Distance bands in pixels, for hit rate and damage per cast.
BANDS = [(0, 150), (150, 300), (300, 500), (500, 800), (800, None)]

# How close (in pixels) a cast must be to count as "near" for the reply measure.
NEAR_X = 900
NEAR_Y = 500


def band_name(dist):
    for low, high in BANDS:
        if low <= dist < (high if high is not None else math.inf):
            return f"{low}-{high if high is not None else '+'}"
    return None


def clean_page(name):
    # Page names are stored with underscores in some records and with spaces in others.
    return str(name).replace("_", " ")


def book_pages(value):
    # A book record's pages come as a list, or as one "|"-joined string with "-" for empty.
    if isinstance(value, str):
        value = value.split("|")
    return set(clean_page(x) for x in (value or []) if x and x != "-")


def measure(path):
    """One match log, read once. Returns a dict of raw numbers for the summary."""
    row = {"file": os.path.basename(path)}
    person = None
    kind = {}          # wizard id -> "person" or "brain"
    alive = {}         # wizard id -> last stamina seen
    pos = {}           # wizard id -> (x, y)
    books = {}         # wizard id -> set of pages in its book
    mine_known = set() # pages the person already had (book records and page reads)
    levelups = 0
    lasthit = {}       # victim -> (time, attacker)
    hits = []          # (time, victim, attacker, amount)
    falls = []         # (time, id, killer)
    kill_times = []    # times the person killed someone
    loot = []          # (victim's pages, of those new to the person)
    casts = []         # the person's casts: (time, spell)
    cast_count = collections.Counter()
    brain_last = {}    # AI id -> (time, spell) of its last cast
    draw = []          # (spell, seconds from first button down to the cast)
    down = None
    travel = []        # (AI spell, seconds from its cast to the hit on the person)
    ai_cast_events = []  # (time, spell, distance to the person) for AI casts
    incoming = []      # (time, spell) of AI casts near the person
    pages_read = []    # (time, page)
    band_stats = {"me": collections.defaultdict(lambda: [0, 0, 0.0]),
                  "ai": collections.defaultdict(lambda: [0, 0, 0.0])}
    pending = []       # casts waiting for a hit: [time, caster, target, who, band, hit?]
    near = collections.Counter()
    last_sample = -1.0
    keys = 0
    end_t = 0.0
    head = {}
    with open(path, "rb") as f:
        stream = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(f),
                                  encoding="utf-8", errors="replace")
        for line in stream:
            if not any(k in line for k in RECORD_TYPES):
                continue
            try:
                d = json.loads(line)
            except ValueError:
                continue
            ty = d.get("type")
            tt = float(d.get("t", 0.0) or 0.0)
            end_t = max(end_t, tt)
            if ty == "head":
                head = d
            elif ty == "wizard":
                i = d.get("id")
                kind[i] = d.get("kind")
                if d.get("kind") == "person" and person is None:
                    person = i
                alive[i] = d.get("stamina", 0)
                if "x" not in d:
                    continue
                pos[i] = (d["x"], d["y"])
                if person is not None and i == person and tt - last_sample >= 0.5:
                    last_sample = tt
                    px, py = pos[person]
                    best = math.inf
                    for j, (x, y) in pos.items():
                        if j == person or alive.get(j, 0) <= 0:
                            continue
                        best = min(best, math.hypot(x - px, y - py))
                    if best < 700:
                        near["on_screen"] += 0.5
                    elif best < 1600:
                        near["near"] += 0.5
                    elif best < 1e8:
                        near["far"] += 0.5
                    else:
                        near["none"] += 0.5
            elif ty == "book":
                i = d.get("id")
                pages = book_pages(d.get("pages"))
                books[i] = pages
                if i == person:
                    mine_known |= pages
            elif ty == "cast":
                i = d.get("id")
                spell = clean_page(d.get("spell"))
                if i == person and person is not None:
                    casts.append((tt, spell))
                    cast_count[spell] += 1
                    if down is not None and tt - down < 5:
                        draw.append((spell, tt - down))
                    down = None
                    if person in pos:
                        others = [(math.hypot(x - pos[person][0], y - pos[person][1]), j)
                                  for j, (x, y) in pos.items()
                                  if j != person and kind.get(j) == "brain"]
                        if others:
                            dist, nearest = min(others)
                            band = band_name(dist)
                            band_stats["me"][band][0] += 1
                            pending.append([tt, person, nearest, "me", band, False])
                elif kind.get(i) == "brain":
                    brain_last[i] = (tt, spell)
                    if person in pos and i in pos:
                        dx = pos[person][0] - pos[i][0]
                        dy = pos[person][1] - pos[i][1]
                        dist = math.hypot(dx, dy)
                        if abs(dx) < NEAR_X and abs(dy) < NEAR_Y:
                            incoming.append((tt, spell))
                        band = band_name(dist)
                        band_stats["ai"][band][0] += 1
                        pending.append([tt, i, person, "ai", band, False])
            elif ty == "click":
                if d.get("down") and down is None:
                    down = tt
            elif ty == "hit":
                victim = d.get("victim")
                by = d.get("by")
                amount = d.get("amount", 0) or 0
                hits.append((tt, victim, by, amount))
                lasthit[victim] = (tt, by)
                if victim == person and kind.get(by) == "brain" and by in brain_last:
                    c = brain_last[by]
                    if 0 <= tt - c[0] < 4:
                        travel.append((c[1], tt - c[0]))
                for p in pending:
                    if p[1] == by and p[2] == victim and 0 <= tt - p[0] <= 2.0:
                        if not p[5]:
                            p[5] = True
                            band_stats[p[3]][p[4]][1] += 1
                        band_stats[p[3]][p[4]][2] += amount
                        break
                pending = [p for p in pending if tt - p[0] <= 2.0]
            elif ty == "fall":
                i = d.get("id")
                k = lasthit.get(i)
                killer = k[1] if k and tt - k[0] < 15 else None
                falls.append((tt, i, killer))
                if killer == person and person is not None and i != person:
                    kill_times.append(tt)
                    theirs = books.get(i, set())
                    mine = books.get(person, set())
                    loot.append((len(theirs), len(theirs - mine)))
            elif ty == "page":
                if d.get("id") == person and person is not None:
                    page = clean_page(d.get("page"))
                    pages_read.append((tt, page))
                    if page in mine_known:
                        levelups += 1
                    mine_known.add(page)
            elif ty == "key":
                keys += 1
    if person is None:
        row["skip"] = "no person"
        return row
    wizards = set(kind)
    # Wizard-on-wizard fights: hits between the person and another wizard, grouped
    # with gaps under 8 s. Environment hits are left out on purpose.
    wf = []
    for tt, victim, by, amount in sorted(hits, key=lambda h: h[0]):
        if not ((by == person and victim in wizards and victim != person) or
                (victim == person and by in wizards and by != person)):
            continue
        if wf and tt - wf[-1]["e"] < 8:
            x = wf[-1]
        else:
            x = {"s": tt, "e": tt, "d": 0, "k": 0}
            wf.append(x)
        x["e"] = tt
        if by == person:
            x["d"] += amount
        else:
            x["k"] += amount
    # Spoils: pages the person read within 30 s after one of their kills (the page
    # records; book records come too rarely to see each pickup), and whether that
    # same spell was cast later in the world.
    spoils = [(tt, p) for tt, p in pages_read if any(0 <= tt - k <= 30 for k in kill_times)]
    spoils_cast = sum(1 for tt, p in spoils if any(s == p and ct > tt for ct, s in casts))
    # Replies: what the person did within 1.5 s of an AI cast near them.
    replies = collections.Counter()
    for tt, _spell in incoming:
        resp = [c for c in casts if 0 < c[0] - tt <= 1.5]
        if not resp:
            replies["nothing"] += 1
        elif any(s in DEFENSE for _, s in resp):
            replies["defense"] += 1
        else:
            replies["attack or other"] += 1
    row.update(
        world=head.get("world"), stage=head.get("stage"), biome=head.get("biome"),
        dur=round(end_t, 1), keys=keys, n_brains=sum(1 for k in kind.values() if k == "brain"),
        n_wizards=len(wizards), pid=person, near=dict(near),
        wf=wf, casts=dict(cast_count), book_end=sorted(books.get(person, set())),
        draw=draw, travel=travel, incoming=len(incoming), replies=dict(replies),
        pages_read=len(pages_read), levelups=levelups,
        spoils=len(spoils), spoils_cast=spoils_cast,
        kills=len(kill_times), loot=loot,
        fell=next(((tt, k) for tt, i, k in falls if i == person), None),
        bands={who: {b: list(v) for b, v in bs.items()} for who, bs in band_stats.items()},
    )
    return row


def use(row):
    return row.get("world") == "World" and not row.get("skip") and \
        row["keys"] >= 20 and row["dur"] >= 30 and row["n_brains"] >= 1


def quartiles(xs):
    xs = sorted(xs)
    if not xs:
        return "none"
    return (f"{xs[len(xs) // 4]:.1f} / {statistics.median(xs):.1f} / {xs[3 * len(xs) // 4]:.1f}")


def summarize(rows, title):
    minutes = sum(r["dur"] for r in rows) / 60.0
    print(f"=== {title}: {len(rows)} worlds, {minutes:.0f} minutes of play ===")
    print(f"  fell (the person): {sum(1 for r in rows if r['fell'])} of {len(rows)} worlds")
    near = collections.Counter()
    for r in rows:
        near.update(r["near"])
    total = sum(near.values()) or 1
    print("  nearest living rival: " + ", ".join(
        f"{k} {100 * near[k] / total:.0f}%" for k in ("on_screen", "near", "far", "none")))
    fights = [f for r in rows for f in r["wf"] if f["d"] + f["k"] >= 20]
    print(f"  wizard fights (20+ damage): {len(fights)}, per world-minute "
          f"{len(fights) / max(minutes, 1e-9):.2f}")
    print(f"  fight length s (q1/median/q3): {quartiles([f['e'] - f['s'] for f in fights])}")
    print(f"  damage dealt per fight: {quartiles([f['d'] for f in fights])}, "
          f"taken: {quartiles([f['k'] for f in fights])}")
    print(f"  one-sided fights (taken under 10% of dealt): "
          f"{sum(1 for f in fights if f['k'] < 0.1 * max(1, f['d']))} of {len(fights)}")
    gaps = []
    firsts = []
    for r in rows:
        starts = sorted(f["s"] for f in r["wf"] if f["d"] + f["k"] >= 20)
        gaps += [b - a for a, b in zip(starts, starts[1:])]
        if starts:
            firsts.append(starts[0])
    print(f"  first fight s: {quartiles(firsts)}, gap between fights s: {quartiles(gaps)}")
    kills = sum(r["kills"] for r in rows)
    print(f"  kills by the person: {kills}")
    loot = [x for r in rows for x in r["loot"]]
    if loot:
        new_zero = sum(1 for _, new in loot if new == 0)
        print(f"  pages in a victim's book at the person's kills: median "
              f"{statistics.median([a for a, _ in loot]):.1f}, new to the person median "
              f"{statistics.median([b for _, b in loot]):.1f}, kills with none new "
              f"{new_zero} of {len(loot)}")
    spoils = sum(r["spoils"] for r in rows)
    spoils_cast = sum(r["spoils_cast"] for r in rows)
    if spoils:
        print(f"  pages taken within 30 s of a kill: {spoils}, later cast: {spoils_cast} "
              f"({100 * spoils_cast / spoils:.0f}%)")
    casts = collections.Counter()
    for r in rows:
        casts.update(r["casts"])
    n = sum(casts.values())
    print(f"  casts by the person: {n}, per world-minute {n / max(minutes, 1e-9):.1f}")
    if n:
        top = casts.most_common(1)[0]
        print(f"  top spell: {top[0]} {100 * top[1] / n:.0f}% of casts; distinct spells cast "
              f"{len(casts)}")
    per = [(len(r["casts"]), max(r["casts"].values()) / sum(r["casts"].values()),
            len(r["book_end"])) for r in rows if sum(r["casts"].values()) >= 5]
    if per:
        print(f"  per world (distinct cast / top share / book size, q1/median/q3): "
              f"{quartiles([a for a, _, _ in per])} / {quartiles([b for _, b, _ in per])} / "
              f"{quartiles([c for _, _, c in per])}")
    levelups = sum(r["levelups"] for r in rows)
    print(f"  level-ups (page reads of a page the person already had): {levelups}, "
          f"per world {levelups / max(len(rows), 1):.1f}")
    print(f"  pages read by the person: {sum(r['pages_read'] for r in rows)}")
    travel = [t for r in rows for _, t in r["travel"]]
    if travel:
        under_half = 100 * sum(1 for t in travel if t < 0.5) / len(travel)
        print(f"  AI cast to hit on the person (q1/median/q3 s): {quartiles(travel)}, "
              f"under 0.5 s: {under_half:.0f}% (n={len(travel)})")
    draw = collections.defaultdict(list)
    for r in rows:
        for spell, s in r["draw"]:
            draw[spell].append(s)
    print("  button down to cast s (q1/median/q3), most cast first:")
    for spell, xs in sorted(draw.items(), key=lambda x: -len(x[1]))[:22]:
        tag = "  (defense)" if spell in DEFENSE else ""
        print(f"    {spell:18s} {quartiles(xs)} (n={len(xs)}){tag}")
    replies = collections.Counter()
    for r in rows:
        replies.update(r["replies"])
    incoming = sum(r["incoming"] for r in rows)
    print(f"  reply within 1.5 s of an AI cast near the person: {dict(replies)} of {incoming}")
    print(f"  defensive casts by the person: "
          f"{sum(c for r in rows for s, c in r['casts'].items() if s in DEFENSE)}")
    bands = {who: collections.defaultdict(lambda: [0, 0, 0.0]) for who in ("me", "ai")}
    for r in rows:
        for who in ("me", "ai"):
            for b, (c, h, dmg) in r["bands"].get(who, {}).items():
                acc = bands[who][b]
                acc[0] += c
                acc[1] += h
                acc[2] += dmg
    for who, label in (("me", "casts by the person"), ("ai", "casts by AI at the person")):
        print(f"  {label}: band px, casts, share that hit, damage per cast")
        for low, high in BANDS:
            b = f"{low}-{high if high is not None else '+'}"
            c, h, dmg = bands[who].get(b, [0, 0, 0.0])
            if c:
                print(f"    {b:9s} {c:5d}  {100 * h / c:4.0f}%  {dmg / c:5.1f}")
    print()


def spell_schools():
    """The school of each spell, from the game's spell data (data/spells/*.tres): the only game file this tool reads."""
    import re
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "spells")
    out = {}
    for path in glob.glob(os.path.join(root, "*.tres")):
        text = open(path, encoding="utf-8").read()
        name = re.search(r'spell_name = "([^"]+)"', text)
        school = re.search(r'school = "([^"]+)"', text)
        if name and school:
            out[name.group(1)] = school.group(1)
    return out


def familiar_measure(path):
    """Familiar measures for one game. Each cast is counted once, against the familiar its wizard held at
    that moment: the latest bond by that wizard before the cast (a bond gives up the one it had, a swap).
    A swap is a bond whose `from` is set. A familiar held into a later world is not seen here (its
    wizard's id is new in each world's log): the measure is for the world the bond was made in."""
    schools = spell_schools()
    bonds = {}   # wizard id -> [(time, school, had one before)]
    casts = []   # (time, wizard id, spell)
    for line in read_records(path):
        if line.get("type") == "familiar" and line.get("school"):
            bonds.setdefault(line["id"], []).append((line["t"], line["school"], bool(line.get("from"))))
        elif line.get("type") == "cast":
            casts.append((line["t"], line.get("id"), line.get("spell")))
    out = {"bonds": sum(len(v) for v in bonds.values()), "swaps": 0, "wizards": len(bonds),
           "after": 0, "in_school": 0}
    for times in bonds.values():
        out["swaps"] += sum(1 for b in times if b[2])
    for t, wid, spell in casts:
        held = [b for b in bonds.get(wid, []) if b[0] < t]
        if not held:
            continue
        school = max(held)[1]  # the latest bond before this cast
        out["after"] += 1
        if schools.get(spell) == school:
            out["in_school"] += 1
    return out


def read_records(path):
    """Every record of one .jsonl.zst log, skipping a line cut off at the end."""
    import io
    with open(path, "rb") as fh:
        text = zstandard.ZstdDecompressor().stream_reader(fh).read().decode("utf-8", "replace")
    for line in text.splitlines():
        try:
            yield json.loads(line)
        except Exception:
            continue


def main():
    logs = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_LOGS
    # the owner's games are net_ logs (a person against a dedicated server, 2026-11-24 on);
    # the older ones are match_ logs. Both are whole games, read the same way.
    files = sorted(glob.glob(os.path.join(logs, "match_*.jsonl.zst"))
        + glob.glob(os.path.join(logs, "net_*.jsonl.zst")))
    if not files:
        print(f"No match logs found in {logs}")
        return 1
    with Pool(4) as pool:
        rows = pool.map(measure, files, chunksize=4)
    kept = [r for r in rows if use(r)]
    print(f"Match files read: {len(files)}; kept as worlds: {len(kept)} "
          f"(World, a person, 20+ keys, 30 s+, at least one AI)")
    print()
    summarize(kept, "All worlds")
    summarize([r for r in kept if r["n_brains"] == 7], "Worlds with 7 AI")
    # the familiars: every game in the folder, a person or not (the measures want the AI too)
    with Pool(4) as pool:
        fam = pool.map(familiar_measure, files, chunksize=4)
    bonds = sum(f["bonds"] for f in fam)
    swaps = sum(f["swaps"] for f in fam)
    after = sum(f["after"] for f in fam)
    in_school = sum(f["in_school"] for f in fam)
    print()
    print(f"Familiars: {bonds} bonds ({swaps} swaps) in {sum(1 for f in fam if f['bonds'])} of {len(files)} world logs (a game can have several worlds)")
    if after:
        print(f"  casts by a bonded wizard after its bond: {after}, in the familiar's school: {in_school} ({100 * in_school / after:.0f}%)")
    else:
        print("  no casts by a bonded wizard after a bond (n=0)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
