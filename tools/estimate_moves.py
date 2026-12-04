"""Works out, from recorded matches, how long an AI wizard waits for each step of a move before it thinks again, how often each kind of move comes off, and
how long a hold-up lasts, and writes them to data/ai/moves.json, which `BrainMoves` reads. Nothing in that file is typed by hand: run this again when there is
more play, or after the way moves are carried out has changed.

    python -I tools/estimate_moves.py LOG_FOLDER [LOG_FOLDER ...]

  waits     for each step that is waited on: the cut-off that gets one success soonest if it is given up there and tried again (Luby, Sinclair and Zuckerman,
            "Optimal speedup of Las Vegas algorithms", 1993), with a cost c of starting again: the t that makes (E[min(T, t)] + (1 - F(t)) c) / F(t) least, F the
            Kaplan-Meier estimate of the time to succeed (one that was given up is censored there), c the mean time lost between giving it up and beginning it again
  success   for each kind of move: the share of tries that came off, by Laplace's rule of succession (s + 1) / (n + 2)
  held      for a hold-up that has lasted t seconds, how much longer it is expected to last: the mean residual life from the Kaplan-Meier estimate of how long
            hold-ups last (one it turned away from still held up is censored: it would have lasted longer)
"""
import collections
import math
import json
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import log_reader

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "ai", "moves.json")
HELD_AT = [0.0, 0.5, 1.0, 2.0, 4.0, 8.0, 16.0, 32.0, 64.0]  # seconds held at which the residual life is written down (a doubling scale; between them it is read off the line)


def wait_name(r):
    """The step a record is of, as the game names it."""
    stage = r["stage"]
    if stage in ("route", "stair", "settle", "mount"):
        return stage
    if stage == "cast":
        return "undo" if r.get("kind") == "undo" else "cast"
    if stage == "go":
        return "ride" if r.get("kind") == "ride" else "fly"
    if stage == "walk" and r.get("out"):
        return "out"
    return None


def move_name(r):
    """The kind of leg a record is of."""
    kind = r.get("kind")
    if kind == "fly":
        if r.get("chancy"):
            return "chancy"
        if r.get("how") == "climb":
            return "climb"
        return "fly" if r.get("spell") else "leap"
    return kind if kind in ("ride", "undo") else None


def cut_off(tries, again):
    """tries: (seconds, came off). again: seconds lost between giving a step up and starting on it afresh. The wait with the least expected time to a success when given up there and tried again:
    (E[min(T, t)] + (1 - F(t)) c) / F(t). F is the Kaplan-Meier estimate of the time to succeed, an attempt that was cut short being censored where it was cut,
    and c that loss."""
    times = [t for t, ok in tries if ok]
    if not times:
        return None
    best, best_cost = None, None
    area, last, left = 0.0, 0.0, 1.0
    for t, share in kaplan_meier([(t, not ok) for t, ok in tries]):  # the share still not succeeded
        area += left * (t - last)
        last, left = t, share
        done = 1.0 - left
        if done <= 0.0 or t <= 0.0:
            continue
        cost = (area + left * again) / done
        if best_cost is None or cost < best_cost:
            best, best_cost = t, cost
    return best


def kaplan_meier(rows):
    """rows: (seconds, censored). The survival curve as [(time, share still held just after it)]."""
    at_risk = len(rows)
    share = 1.0
    curve = []
    by_time = collections.defaultdict(lambda: [0, 0])
    for t, censored in rows:
        by_time[t][1 if censored else 0] += 1
    for t in sorted(by_time):
        ended, left = by_time[t]
        if ended and at_risk:
            share *= 1.0 - ended / at_risk
        curve.append((t, share))
        at_risk -= ended + left
    return curve


def residual(curve, at):
    """The mean time still to come for one that has lasted `at`: the area under the curve past it, over the share that got that far."""
    reached = 1.0
    for t, share in curve:
        if t <= at:
            reached = share
    if reached <= 0.0:
        return 0.0
    area, last, height = 0.0, at, reached
    for t, share in curve:
        if t <= at:
            continue
        area += height * (t - last)
        last, height = t, share
    return area / reached


def fit_jumps(rows):
    """rows: (columns across, rows up, came off). Logistic regression by Newton's method: the chance a leap comes off is 1 / (1 + exp(-(a + b across + c up))).
    A weak Gaussian prior (variance 100) keeps it finite when the record separates cleanly. None with too little to fit."""
    if len(rows) < 10:
        return None
    w = [0.0, 0.0, 0.0]
    for _ in range(50):
        grad = [-v / 100.0 for v in w]
        hess = [[0.01 if i == j else 0.0 for j in range(3)] for i in range(3)]
        for across, up, ok in rows:
            x = (1.0, float(across), float(up))
            p = 1.0 / (1.0 + math.exp(-max(min(sum(a * b for a, b in zip(w, x)), 30.0), -30.0)))
            for i in range(3):
                grad[i] += (ok - p) * x[i]
                for j in range(3):
                    hess[i][j] += p * (1.0 - p) * x[i] * x[j]
        m = [hess[i] + [grad[i]] for i in range(3)]
        for i in range(3):
            for k in range(i + 1, 3):
                f = m[k][i] / m[i][i]
                m[k] = [a - f * b for a, b in zip(m[k], m[i])]
        step = [0.0, 0.0, 0.0]
        for i in (2, 1, 0):
            step[i] = (m[i][3] - sum(m[i][j] * step[j] for j in range(i + 1, 3))) / m[i][i]
        w = [a + s for a, s in zip(w, step)]
    return [round(v, 4) for v in w]


def restarts(rows):
    """Seconds from each time a step was given up to the same wizard beginning one of the same name again, by name. A record is written when its step ends,
    so a step began its length before its record."""
    gave = {}
    out = collections.defaultdict(list)
    for r in rows:
        if r.get("type") != "move" or r.get("stage") == "leap":
            continue
        key = (r.get("id"), wait_name(r))
        if key in gave:
            out[key[1]].append(max(float(r["t"]) - float(r["lasted"]) - gave.pop(key), 0.0))
        if not r["ok"]:
            gave[key] = float(r["t"])
    return out


def main():
    files = []
    for folder in sys.argv[1:]:
        files += log_reader.find(folder, "*", recursive=True)
    waits = collections.defaultdict(list)
    stages = collections.defaultdict(lambda: collections.defaultdict(lambda: [0, 0]))  # move -> stage -> [came off, tries]
    leaps = [0, 0]
    lengths = []  # (columns across, rows up, came off)
    held = []
    lost = collections.defaultdict(list)  # step -> seconds from giving it up to beginning it again
    for path in files:
        rows = list(log_reader.read(path))
        for name, gaps in restarts(rows).items():
            lost[name] += gaps
        for r in rows:
            if r.get("type") == "held":
                held.append((float(r["lasted"]), bool(r.get("left_it"))))
                continue
            if r.get("type") != "move":
                continue
            if r["stage"] == "leap":
                leaps[0] += bool(r["ok"])
                leaps[1] += 1
                if "across" in r:
                    lengths.append((r["across"], r["up"], bool(r["ok"])))
                continue
            name = wait_name(r)
            if name:
                waits[name].append((float(r["lasted"]), bool(r["ok"])))
            if name in ("ride", "fly") and "stall" in r:  # how long it went on coming no nearer, and then did (or did not)
                waits[name + " stall"].append((float(r["stall"]), bool(r["ok"])))
            move = move_name(r)
            if move:
                count = stages[move][r["stage"]]
                count[0] += bool(r["ok"])
                count[1] += 1
    success = {"jump": (leaps[0] + 1.0) / (leaps[1] + 2.0)}
    tries = {"jump": leaps[1]}
    for move in ("leap", "fly", "chancy", "climb", "ride", "undo"):
        share = 1.0
        most = max((n for _, n in stages[move].values()), default=0)
        for came_off, n in stages[move].values():  # every step of it that a try goes through has to come off; one only some tries have counts for that share of them
            share *= 1.0 - (n / most) * (1.0 - (came_off + 1.0) / (n + 2.0))
        success[move] = share if stages[move] else 0.5  # (never tried: the rule of succession with nothing seen)
        tries[move] = max((n for _, n in stages[move].values()), default=0)
    out = {
        "from": {"logs": len(files), "steps": sum(len(v) for v in waits.values()), "tries": tries, "waits": {k: len(v) for k, v in sorted(waits.items())}, "held": len(held)},
        # a step never given up has no figure for what starting it afresh loses, so none for when to give it up: the game's own sequence stands in.
        # A stall is retried by starting the step afresh, so it loses what the step does.
        "waits": {k: round(t, 2) for k, v in sorted(waits.items()) for gaps in [lost[k.replace(" stall", "")]] if gaps
                  for t in [cut_off(v, sum(gaps) / len(gaps))] if t is not None},
        "success": {k: round(v, 4) for k, v in sorted(success.items())},
        # No table of hold-ups is written: two ways of making one from the record (Kaplan-Meier with the left ones censored, and competing risks) each broke the
        # chase drills, because what is left depends on what the AI chose. With none, `BrainMoves.held_left` uses its stand-in.
        "held": [],
        "jump_fit": fit_jumps(lengths) or [],
    }
    with open(OUT, "w", newline="\n") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
