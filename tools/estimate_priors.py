"""Estimates, from recorded matches, the figures an AI wizard starts out believing before it has watched anyone (empirical Bayes: the prior is estimated from
data), and writes them to data/ai/priors.json, which `BrainPriors` reads. Nothing in that file is typed by hand: run this again when there is more play.

    python -I tools/estimate_priors.py [LOG_FOLDER ...]

Reads MatchRecorder logs of matches and duels (not the waiting room). Only counts, rates and fitted distributions are written: nothing that says who played.

  cast_rate        spells a second a wizard casts while another wizard is within ENGAGED pixels (Poisson rate)
  spell_share      the share of all casts each spell has (the base of the Dirichlet-multinomial belief)
  concentration    how strongly that base counts against what one rival is seen to cast (Minka's fixed-point estimate, "Estimating a Dirichlet distribution")
  harm_rate        points a second a wizard in a fight takes off others: what a second of a fight is worth
  harm_per_cast    points one cast does on average
  fight_seconds    mean length of a spell of play with another wizard near
  page_rate        pages a second a wizard reads while no one is near
  meet_rate        times a second a wizard who has no one near comes to have another near: what searching for a rival can be expected to find
  hit              how a shot's chance to land falls with its warning: a share `aim` of shots are on the mark, and one on the mark lands when the target's
                   reaction time, lognormal (mu, sigma of its logarithm), is longer than the warning; fitted by maximum likelihood, for people, AIs and both
  reaction         the person's answering time (lognormal), from tools/measure_people.py's measure
  cast_rate_var    how much the casting rate differs between wizards (for the Gamma prior's strength, by the method of moments)
  hit_spread       how much wizards differ in how often they are hit, against the average (variance of hit ratios; the Gamma prior's strength is 1 / this)
  on_target        for a spell that lands directly on a body (`strikes` "target"): the share of casts made with someone near that drew blood, by Laplace's rule of
                   succession; counted only for spells whose harm the record names (the flying shots' fit says nothing of these)
  hit still/moving/busy   the same fit for a target standing still, walking, or in the middle of a stroke
  distances        how far apart wizards in a fight are: the share of seconds in each band, by the band's middle
  fights           stretches of play with another wizard near that one wizard has in a world
  creature_hp      how tough a creature is taken to be before one of its kind is seen hurt: the median of the hit points each creature first showed in the logs
  casts_per_fight  casts of a spell made in fights, for each fight of a wizard who held it (held by the end of the world's record, so a page found late counts
                   fights before it)
"""
import bisect
import collections
import glob
import json
import math
import os
import re
import statistics
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import log_reader
import measure_people

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "ai", "priors.json")
ENGAGED = 640.0   # a wizard this near is in the fight: about what a screen shows to one side (1280 px of world at the camera's zoom is 853; the old code's 620 to 700)
BREAK = 3.0       # seconds apart that end one stretch of a fight
CLEAR = 0.16      # seconds a walking body takes to be out of a shot's way once it has begun: (shot's half width + half a body) / walking pace


def digamma(x):
    out = 0.0
    while x < 6.0:
        out -= 1.0 / x
        x += 1.0
    f = 1.0 / (x * x)
    return out + math.log(x) - 0.5 / x - f * (1.0 / 12 - f * (1.0 / 120 - f / 252))


def concentration(rows, base):
    """Minka's fixed point for the scalar concentration of a Dirichlet-multinomial with a fixed base measure; `rows` are one Counter of casts a wizard."""
    a = 1.0
    for _ in range(500):
        top = sum(base[k] * (digamma(n + a * base[k]) - digamma(a * base[k])) for row in rows for k, n in row.items())
        bottom = sum(digamma(sum(row.values()) + a) - digamma(a) for row in rows)
        new = a * top / bottom
        if abs(new - a) < 1e-6:
            return new
        a = new
    return a


def survives(t, mu, sigma):
    """The chance a lognormal time is longer than t."""
    if t <= 0.0:
        return 1.0
    return 0.5 * math.erfc((math.log(t) - mu) / (sigma * math.sqrt(2.0)))


def fit_hits(cases):
    """Maximum likelihood over a grid, refined: cases are (warning seconds, landed)."""
    def loss(p):
        aim, mu, sigma = p
        total = 0.0
        for t, hit in cases:
            q = min(max(aim * survives(t - CLEAR, mu, sigma), 1e-6), 1 - 1e-6)
            total -= math.log(q if hit else 1.0 - q)
        return total
    best = (0.7, math.log(0.8), 0.7)
    step = [0.2, 0.5, 0.3]
    low = best_loss = loss(best)
    for _ in range(60):
        moved = False
        for i in range(3):
            for sign in (1, -1):
                trial = list(best)
                trial[i] += sign * step[i]
                if not (0.05 <= trial[0] <= 1.0 and -2.5 <= trial[1] <= 1.0 and 0.1 <= trial[2] <= 1.5):
                    continue
                value = loss(trial)
                if value < best_loss - 1e-9:
                    best, best_loss, moved = tuple(trial), value, True
        if not moved:
            step = [s * 0.6 for s in step]
    del low
    return {"aim": round(best[0], 3), "mu": round(best[1], 3), "sigma": round(best[2], 3), "shots": len(cases)}


def on_target_spells():
    """The spells that harm by being put straight onto a body, from their data."""
    out = set()
    for path in glob.glob(os.path.join(ROOT, "data", "spells", "*.tres")):
        with open(path, encoding="utf-8") as f:
            text = f.read()
        name = re.search(r'spell_name = "([^"]+)"', text)
        strikes = re.search(r"strikes = \{(.*?)\n\}", text, re.S)
        if name and strikes and '"by": "target"' in strikes.group(1) and re.search(r'"harm": [1-9]', strikes.group(1)):
            out.add(name.group(1))
    return out


def creature_hp(files):
    """The median of the hit points each creature (a `Mob` object record) first showed in a log: what a creature is likely to be worth before one of its kind has been seen hurt."""
    first = {}
    for path in files:
        if not os.path.basename(path).startswith(("match_", "net_", "ai_", "duel_")):
            continue
        for r in log_reader.read(path):
            if r.get("type") == "head" and r.get("world") == "Lab":
                break
            if r.get("type") == "object" and r.get("class") == "Mob" and "hp" in r:
                first.setdefault((path, r["id"]), r["hp"])
    return float(statistics.median(first.values())) if first else None


def main():
    folders = sys.argv[1:] or [os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "wizard-game", "match_logs")]
    files = []
    for folder in folders:
        files += log_reader.find(folder, "*", recursive=True)
    rows_of_casts, share = [], collections.Counter()
    held_casts, held_fights = collections.Counter(), collections.Counter()  # by spell, over the wizards who held it
    casts_engaged = harm = engaged = alone = pages_alone = 0.0
    still_rows = engaged_rows = 0
    remain_total = remain_n = 0.0  # seconds left to each living second: to its death or its world's end
    future_total = 0.0  # pages a wizard still reads after each of its living seconds, in its world
    harm_all, casts_all = 0.0, 0
    stretches = []
    shots_at = {"person": [], "brain": [], "still": [], "moving": [], "busy": []}
    reactions = []
    used = 0
    on_target = on_target_spells()
    target_casts, harm_named = [], set()  # (spell, drew blood); the names recorded harm goes by
    rates, by_target, bands, fights = [], collections.defaultdict(lambda: [0, 0]), collections.Counter(), []
    for path in files:
        if not os.path.basename(path).startswith(("match_", "net_", "ai_", "duel_")):
            continue
        world = None
        wizards = collections.defaultdict(list)  # id -> [(t, x, y, kind)]
        casts, hits, pages = [], [], []
        books = collections.defaultdict(set)
        shots = {}
        keys = mouse = 0
        for r in log_reader.read(path):
            k = r.get("type")
            if k == "head":
                world = r.get("world")
                if world == "Lab":
                    break
            elif k == "wizard" and r.get("anim") != "death":
                # historical log net_2026-12-08T09-38-34_w1 has one row spliced by two local
                # processes writing the same filename ("level": 0, "x": 16144 -> "lev": 16144,
                # or "t": "object")
                if (
                    "x" not in r
                    or "y" not in r
                    or not isinstance(r.get("t"), (int, float))
                    or not isinstance(r["x"], (int, float))
                    or not isinstance(r["y"], (int, float))
                ):
                    continue

                wizards[r["id"]].append((r["t"], r["x"], r["y"], r.get("kind"), r.get("vx", 0), r.get("vy", 0)))
            elif k == "book":
                books[r["id"]].update(r["pages"])
            elif k == "cast":
                casts.append((r["t"], r["id"], r["spell"]))
            elif k == "hit" and r.get("by") is not None:
                hits.append((r["t"], r["victim"], r["by"], r.get("with") or "-", r.get("amount", 0)))
            elif k == "page":
                pages.append((r["t"], r.get("id"), r.get("x", 0), r.get("y", 0)))
            elif k == "new" and r.get("shot"):
                if not isinstance(r.get("t"), (int, float)) or not isinstance(r.get("x"), (int, float)) or not isinstance(r.get("y"), (int, float)):
                    continue
                shots[r["id"]] = {"owner": r["owner"], "cls": r["class"], "t": r["t"], "x": r["x"], "y": r["y"], "path": [(r["t"], r["x"], r["y"])]}
            elif k == "object" and r.get("id") in shots:
                if not isinstance(r.get("t"), (int, float)) or not isinstance(r.get("x"), (int, float)) or not isinstance(r.get("y"), (int, float)):
                    continue
                shots[r["id"]]["path"].append((r["t"], r["x"], r["y"]))
            elif k in ("key", "click"):
                keys += 1
            elif k == "mouse":
                mouse += 1
        if world in (None, "Lab") or len(wizards) < 2 or not casts:
            continue
        used += 1
        named = [(t, by, victim, cls.replace(" ", "")) for t, victim, by, cls, amount in hits if by != victim]
        harm_named.update(row[3] for row in named)
        for t, wid, spell in casts:
            if spell not in on_target:
                continue
            here = next(((x, y) for rt, x, y, kind, vx, vy in wizards.get(wid, []) if int(rt) == int(t)), None)
            others = [row for other, rows in wizards.items() if other != wid for row in rows if int(row[0]) == int(t)]
            if here is None or not any(math.hypot(x - here[0], y - here[1]) < ENGAGED for rt, x, y, kind, vx, vy in others):
                continue
            blood = any(t - 0.2 <= ht <= t + 3.0 and by == wid and cls == spell.replace(" ", "") for ht, by, victim, cls in named)
            target_casts.append((spell, blood))
        # who is near whom, a second at a time
        at = collections.defaultdict(dict)  # second -> {id: (x, y)}
        for wid, rows in wizards.items():
            for t, x, y, kind, vx, vy in rows:
                at[int(t)].setdefault(wid, (x, y))
        near = collections.defaultdict(set)  # id -> seconds with another near
        for second, here in at.items():
            ids = list(here)
            for i, a in enumerate(ids):
                for b in ids[i + 1:]:
                    if math.hypot(here[a][0] - here[b][0], here[a][1] - here[b][1]) < ENGAGED:
                        near[a].add(second)
                        near[b].add(second)
                        bands[int(math.hypot(here[a][0] - here[b][0], here[a][1] - here[b][1]) // 128) * 128 + 64] += 1
        for wid in wizards:
            seconds = sorted({int(row[0]) for row in wizards[wid]})
            engaged += len(near[wid])
            alone += len(seconds) - len(near[wid])
            for rt, x, y, kind, vx, vy in wizards[wid]:
                if int(rt) in near[wid]:
                    engaged_rows += 1
                    if math.hypot(vx, vy) <= measure_people.MOVING:
                        still_rows += 1
            # a wizard who dies reads nothing more, so its horizon ends at its last living second; a
            # wizard alive at the end is cut off at the end of the world's log (a per-world horizon)
            remain_total += sum(seconds[-1] - s for s in seconds)
            remain_n += len(seconds)
            # the pages it reads after each living second: the direct expectation a brain needs (no rate to scale)
            reads = sorted(t for t, rid, x, y in pages if rid == wid)
            for s in seconds:
                future_total += len(reads) - bisect.bisect_right(reads, s)
            last = start = None
            for s in sorted(near[wid]):
                if last is None or s - last > BREAK:
                    if start is not None:
                        stretches.append(last - start + 1)
                    start = s
                last = s
            if start is not None:
                stretches.append(last - start + 1)
            count, last = 0, None
            for s in sorted(near[wid]):
                count += 1 if last is None or s - last > BREAK else 0
                last = s
            fights.append(count)
            for spell in books[wid]:
                held_fights[spell] += count
                held_casts[spell] += sum(1 for t, w, s in casts if w == wid and s == spell and int(t) in near[wid])
        per = collections.defaultdict(collections.Counter)
        for t, wid, spell in casts:
            per[wid][spell] += 1
            share[spell] += 1
            casts_all += 1
            if int(t) in near[wid]:
                casts_engaged += 1
        rows_of_casts += list(per.values())
        for wid in wizards:
            if len(near[wid]) >= 10:
                rates.append((sum(1 for t, w, s in casts if w == wid and int(t) in near[wid]) / len(near[wid]), len(near[wid])))
        for t, victim, by, cls, amount in hits:
            if by == victim or by not in wizards or victim not in wizards:
                continue
            amount = min(amount, 200)
            harm_all += amount
            if int(t) in near[by]:
                harm += amount
        for t, wid, x, y in pages:
            if wid is None:  # (older logs do not name the reader: it is the wizard standing on the page)
                best = min(((math.hypot(p[0] - x, p[1] - y), w) for w, p in at.get(int(t), {}).items()), default=(1e9, None))
                wid = best[1] if best[0] < 120 else None
            if wid is not None and int(t) > 1 and int(t) not in near[wid]:
                pages_alone += 1
        # shots thrown at someone: the warning is how long until the shot was nearest them
        by_victim = collections.defaultdict(list)
        for t, victim, by, cls, amount in hits:
            by_victim[victim].append((t, by, cls))
        person_here = mouse >= measure_people.MIN_MOUSE and keys >= 6
        for shot in shots.values():
            best = None
            for wid, rows in wizards.items():
                if wid == shot["owner"]:
                    continue
                row = measure_people.at([r[:3] + r[4:] for r in rows], shot["t"])
                if row is None:
                    continue
                d = math.hypot(row[1] - shot["x"], row[2] - shot["y"])
                if d < measure_people.AIMED_WITHIN and (best is None or d < best[0]):
                    best = (d, wid)
            if best is None or len(shot["path"]) < 3:
                continue
            (t0, x0, y0), (t1, x1, y1) = shot["path"][0], shot["path"][min(len(shot["path"]) - 1, 5)]
            speed = math.hypot(x1 - x0, y1 - y0) / (t1 - t0) if t1 > t0 else 0.0
            if speed < 150.0:
                continue
            kind = wizards[best[1]][0][3]
            if kind == "person" and not person_here:
                continue
            end = min(shot["path"][-1][0] + 0.5, shot["t"] + measure_people.SOON)
            landed = any(shot["t"] <= t <= end and by == shot["owner"] and cls == shot["cls"] for t, by, cls in by_victim.get(best[1], []))
            warning = best[0] / speed
            shots_at["person" if kind == "person" else "brain"].append((warning, landed))
            row = measure_people.at([r[:3] + r[4:] for r in wizards[best[1]]], shot["t"])
            shots_at["still" if math.hypot(row[3], row[4]) <= measure_people.MOVING else "moving"].append((warning, landed))
            drawn_at = [t for t, w, s in casts if w == best[1] and 0.0 <= t - shot["t"] <= 0.5]  # (a stroke of theirs ends just after: they were drawing)
            if drawn_at:
                shots_at["busy"].append((warning, landed))
            key = (path, best[1])
            by_target[key][0] += 1 if landed else 0
            by_target[key][1] += 1
        # the person's answers
        if person_here:
            for shot in shots.values():
                for wid, rows in wizards.items():
                    if rows[0][3] != "person" or wid == shot["owner"]:
                        continue
                    track = [(r[0], r[1], r[2], r[4], r[5]) for r in rows]
                    came = None
                    for t, x, y in shot["path"]:
                        row = measure_people.at(track, t)
                        if row and math.hypot(x - row[1], y - row[2]) < measure_people.COMING:
                            came = (t, row)
                            break
                    if not came:
                        continue
                    t0, row0 = came
                    for r in track:
                        if r[0] <= t0:
                            continue
                        if r[0] > t0 + measure_people.ANSWER_WITHIN:
                            break
                        turned = row0[3] * r[3] < 0 and abs(r[3]) > measure_people.MOVING and abs(row0[3]) > measure_people.MOVING
                        if turned or (r[4] < measure_people.JUMP_SPEED < row0[4]):
                            reactions.append(r[0] - t0)
                            break
    total = float(sum(share.values()))
    base = {k: v / total for k, v in share.items()}
    logs = [math.log(max(r, 0.05)) for r in reactions]
    # method of moments: the spread between wizards beyond what chance alone would give
    mean_rate = casts_engaged / engaged
    between = sum(n * (r - mean_rate) ** 2 for r, n in rates) / sum(n for r, n in rates)
    chance = len(rates) * mean_rate / sum(n for r, n in rates)
    rate_var = max(between - chance, 1e-4)
    all_p = sum(v[0] for v in by_target.values()) / max(sum(v[1] for v in by_target.values()), 1)
    ratios = [(v[0] / v[1] / all_p, v[1]) for v in by_target.values() if v[1] >= 5]
    hit_var = max(sum(n * (r - 1.0) ** 2 for r, n in ratios) / sum(n for r, n in ratios) - len(ratios) * (1 - all_p) / all_p / sum(n for r, n in ratios), 0.02)
    total_bands = float(sum(bands.values()))
    out = {
        "from": {"logs": used, "casts": int(total), "engaged_seconds": int(engaged), "alone_seconds": int(alone)},
        "cast_rate": round(casts_engaged / engaged, 4),
        "still_share": round(still_rows / engaged_rows, 4) if engaged_rows else 0.0,
        "harm_rate": round(harm / engaged, 3),
        "harm_per_cast": round(harm_all / casts_all, 3),
        "fight_seconds": round(statistics.mean(stretches), 2),
        "page_rate": round(pages_alone / alone, 5),
        "remaining_seconds": round(remain_total / remain_n, 2) if remain_n else 0.0,
        "future_pages": round(future_total / remain_n, 4) if remain_n else 0.0,
        "meet_rate": round(len(stretches) / alone, 5),
        "concentration": round(concentration(rows_of_casts, base), 3),
        "cast_rate_var": round(rate_var, 5),
        "hit_spread": round(hit_var, 4),
        "on_target": round((sum(blood for spell, blood in target_casts if spell.replace(" ", "") in harm_named) + 1.0) / (sum(1 for spell, blood in target_casts if spell.replace(" ", "") in harm_named) + 2.0), 4),
        "distances": {str(k): round(v / total_bands, 4) for k, v in sorted(bands.items())},
        "fights": round(statistics.mean(fights), 2),
        "creature_hp": creature_hp(files),
        "spell_share": {k: round(v, 5) for k, v in sorted(base.items())},
        "casts_per_fight": {k: round(held_casts[k] / n, 4) for k, n in sorted(held_fights.items()) if n},
        "hit": dict({k: fit_hits(v) for k, v in shots_at.items() if v}, all=fit_hits(shots_at["person"] + shots_at["brain"])),
        "reaction": {"mu": round(statistics.mean(logs), 3), "sigma": round(statistics.pstdev(logs), 3), "answers": len(logs)},
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    print(json.dumps({k: v for k, v in out.items() if k != "spell_share"}, indent=1))


if __name__ == "__main__":
    main()
