"""Sets the gauntlet's runs side by side, the person's and the AI wizards': where each spent its time, what it cast there, what hurt it, what set it back
and what it did again afterward. Reads the logs MatchRecorder leaves in user://gauntlet_logs (see scripts/arena/gauntlet.gd).

    python -I tools/gauntlet_report.py [FOLDER] [--out report.md] [--runs]

--runs adds each run's own account, cast by cast."""

import collections
import glob
import os
import sys

TICK = 0.1  # MatchRecorder writes each wizard's place this often
TILE = 32


def default_folder():
    base = os.environ.get("APPDATA") or os.path.expanduser("~/.local/share")
    sub = ("Godot", "app_userdata") if os.environ.get("APPDATA") else ("godot", "app_userdata")
    return os.path.join(base, *sub, "wizard-game", "gauntlet_logs")


class Run:
    def __init__(self, path):
        self.path = path
        self.who = "?"
        self.level = 0
        self.places = []  # (first column, name)
        self.done = None
        self.length = 0.0
        self.backs = []  # (seconds, place, column, cause)
        self.time = collections.Counter()  # place -> seconds in it
        self.casts = collections.defaultdict(list)  # place -> [(seconds, spell, life)]
        self.hurt = collections.defaultdict(collections.Counter)  # place -> {cause: amount}
        self.misses = 0
        self.said = []
        self.reached = 0
        self.rival = "never met"
        self.book = set()
        self.stray = 0  # strokes read as a spell the book does not hold: nothing happens
        self.on_rival = collections.Counter()  # "runner" or "itself and the ground" -> what the other wizard lost
        self.read(path)

    def place_of(self, x):
        column = x / TILE
        out = 0
        for index, (start, _name) in enumerate(self.places):
            if column >= start:
                out = index
        return out

    def read(self, path):
        me = None
        others = set()
        x = 0.0
        last_cause = "-"
        life = 0
        classes = {}
        for raw in open(path, encoding="utf-8", errors="replace"):
            parts = raw.split()
            if len(parts) < 2:
                continue
            if not parts[0].replace(".", "", 1).isdigit():
                continue  # (a line cut short)
            t, kind, rest = float(parts[0]), parts[1], parts[2:]
            self.length = t
            if kind == "G":
                word = rest[0]
                if word == "start":
                    self.who, self.level = rest[2], int(rest[3])
                elif word == "place":
                    self.places.append((int(rest[2]), " ".join(rest[3:])))
                elif word == "back":
                    column = int(rest[3])
                    self.backs.append((float(rest[4]), self.place_of(column * TILE), column, last_cause))
                    life += 1
                elif word == "done":
                    self.done = float(rest[1])
                elif word == "rival":
                    self.rival = "met"
            elif kind == "WZ":
                if rest[1] == "Player":
                    me = rest[0]
                    x = float(rest[4])
                    if self.places and self.done is None:
                        self.time[self.place_of(x)] += TICK
                        self.reached = max(self.reached, self.place_of(x))
                else:
                    others.add(rest[0])
            elif kind in ("NEW", "OB") and len(rest) > 1:
                classes[rest[0]] = rest[1]
            elif kind == "BOOK" and rest[0] == me:
                self.book = set(rest[1].replace("_", " ").split("|"))
            elif kind == "CAST" and rest[0] == me and rest[1].replace("_", " ") not in self.book:
                self.stray += 1
            elif kind == "CAST" and rest[0] == me and self.places:
                self.casts[self.place_of(float(rest[3]))].append((t, rest[1].replace("_", " "), life))
            elif kind == "SAY" and rest[0] == me:
                self.said.append((t, rest[1].replace("_", " ")))
                self.casts[self.place_of(x)].append((t, "chant: " + rest[1].replace("_", " "), life))
            elif kind == "MISS" and rest[0] == me:
                self.misses += 1
            elif kind == "HIT" and rest[0] in others:
                self.on_rival["runner" if rest[1] == me else "other"] += int(rest[3])
            elif kind == "HIT" and rest[0] == me and self.places:
                cause = rest[2].replace("near:", "near ")
                if cause in ("near Flare", "near Glowcap", "near DancingLights"):  # (a light that follows the wizard is always the nearest thing)
                    cause = "unrecorded"
                if cause == "open_air" and int(rest[3]) >= 200:
                    cause = "a spiked pit"
                last_cause = cause
                self.hurt[self.place_of(float(rest[5]))][cause] += min(int(rest[3]), 200)
            elif kind == "FALL" and rest[0] in others and self.rival == "met":
                self.rival = "fell"


def counts(entries, most=6):
    tally = collections.Counter(spell for _t, spell, _life in entries)
    return ", ".join("%s x%d" % (s, n) if n > 1 else s for s, n in tally.most_common(most)) or "-"


def in_order(entries):
    out = []
    for _t, spell, _life in entries:
        if out and out[-1][0] == spell:
            out[-1][1] += 1
        else:
            out.append([spell, 1])
    return " > ".join("%s x%d" % (s, n) if n > 1 else s for s, n in out) or "-"


def clock(seconds):
    return "%d:%02d" % (int(seconds) // 60, int(seconds) % 60)


def repeats(run, place):
    """Lives in this place that opened with the same three casts as the life before: doing again what had just failed."""
    lives = collections.OrderedDict()
    for _t, spell, life in run.casts[place]:
        lives.setdefault(life, []).append(spell)
    openings = [tuple(v[:3]) for v in lives.values()]
    return sum(1 for a, b in zip(openings, openings[1:]) if a == b)


def report(runs, detail):
    lines = ["# Gauntlet runs", "", "| run | who | result | set back | strokes that came to nothing | the other wizard |", "|---|---|---|---|---|---|"]
    for k, run in enumerate(runs, 1):
        end = ("book in " + clock(run.done)) if run.done is not None else "stopped at %s after %s" % (run.places[run.reached][1] if run.places else "?", clock(run.length))
        who = "AI level %d" % run.level if run.who == "ai" else "person"
        rival = run.rival
        if run.on_rival:
            rival += " (lost %d to the runner, %d to itself and the ground)" % (run.on_rival["runner"], run.on_rival["other"])
        lines.append("| %d | %s | %s | %d | %d | %s |" % (k, who, end, len(run.backs), run.misses + run.stray, rival))
    lines += ["", "A spell listed as cast is a stroke the game read as that spell; one refused (not enough stamina) is counted too."]
    places = max((r.places for r in runs), key=len, default=[])
    groups = [("person", [r for r in runs if r.who == "person"]), ("AI", [r for r in runs if r.who == "ai"])]
    for index, (_start, name) in enumerate(places):
        lines += ["", "## %d. %s" % (index, name)]
        for label, group in groups:
            came = [r for r in group if r.reached >= index]
            if not came:
                lines.append("- **%s:** %s" % (label, "never got here" if group else "no run yet"))
                continue
            casts = [c for r in came for c in r.casts[index]]
            hurt = collections.Counter()
            for r in came:
                hurt.update(r.hurt[index])
            backs = [b for r in came for b in r.backs if b[1] == index]
            lines.append("- **%s** (%d of %d runs got here): %.0f s on average, set back %d, did the same again %d" % (
                label, len(came), len(group), sum(r.time[index] for r in came) / len(came), len(backs), sum(repeats(r, index) for r in came)))
            lines.append("  - cast: " + counts(casts))
            if hurt:
                lines.append("  - hurt by: " + ", ".join("%s %d" % (c, a / len(came)) for c, a in hurt.most_common(4)))
            if backs:
                lines.append("  - set back by: " + ", ".join("%s x%d" % (c, n) for c, n in collections.Counter(b[3] for b in backs).most_common(4)))
    if detail:
        for k, run in enumerate(runs, 1):
            lines += ["", "## Run %d, cast by cast (%s)" % (k, os.path.basename(run.path))]
            for index, (_start, name) in enumerate(run.places):
                if run.casts[index]:
                    lines.append("- %s: %s" % (name, in_order(run.casts[index])))
    return "\n".join(lines) + "\n"


def main():
    args = sys.argv[1:]
    out = None
    if "--out" in args:
        at = args.index("--out")
        out = args[at + 1]
        del args[at:at + 2]
    detail = "--runs" in args
    args = [a for a in args if a != "--runs"]
    folder = args[0] if args else default_folder()
    runs = [r for r in (Run(p) for p in sorted(glob.glob(os.path.join(folder, "*.log")))) if r.places]
    text = report(runs, detail)
    if out:
        open(out, "w", encoding="utf-8").write(text)
        print("%d runs written to %s" % (len(runs), out))
    else:
        print(text)


if __name__ == "__main__":
    main()
