"""Reads the performance logs the game writes (scripts/ui/perf_recorder.gd) and prints what happened, world by world.

Each world has a perf log, perf_<stem>.jsonl(.zst), beside its match log (match_<stem> or net_<stem>, in match_logs), and the two share
the stem and the clock `t`. With no argument this reads the game's own perf_logs folder. For each world it prints the biome, the length,
the average frames a second, the share of frames over 20, 25 and 33 ms, the worst hitches (with what cost most and the match events just
before), the lag marks (with what was happening 5 s before each) and which parts of the game cost the most on average.

Usage (from the project folder):
    uv run --isolated --with zstandard python -I tools/read_perf.py                 the game's perf_logs folder
    uv run --isolated --with zstandard python -I tools/read_perf.py FILE_OR_FOLDER  a log, or a folder of them
    add --worst N (default 10) to change how many hitches are listed
"""
import argparse
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import log_reader  # noqa: E402

PERF = "perf_"
MATCH_KINDS = ("cast", "hit", "portal", "page", "fall", "dig", "douse", "chant", "misfire", "heal")  # the match-log events worth naming beside a hitch


def game_folder():
    """The game's own folder of performance logs (Godot's user folder for this project)."""
    base = os.environ.get("APPDATA", os.path.expanduser("~"))
    return os.path.join(base, "Godot", "app_userdata", "wizard-game", "perf_logs")


def perf_logs(target):
    """The perf logs named by a file or a folder (each once, plain or packed)."""
    if os.path.isfile(target):
        return [target]
    return log_reader.find(target, PERF + "*")


def match_log_for(perf_path):
    """The match log of the same world, or None: its name is the perf name with `match_` or `net_` for `perf_`."""
    folder = os.path.dirname(perf_path)
    rest = os.path.basename(log_reader.stem(perf_path))[len(PERF):]
    match_folder = os.path.join(os.path.dirname(folder), "match_logs") if os.path.basename(folder) == "perf_logs" else folder
    for kind in ("match_", "net_"):
        found = log_reader.find(match_folder, kind + rest)
        if found:
            return found[0]
    return None


def load(path):
    """The records of a perf log, and of its match log (empty if there is none): (perf, match)."""
    perf = list(log_reader.read(path))
    match_path = match_log_for(path)
    match = list(log_reader.read(match_path)) if match_path else []
    return perf, match


def world_of(perf, match, path):
    """What a world's records add up to: its biome, its windows and hitches, its lag marks and its average parts."""
    windows = [r for r in perf if r.get("type") == "perf"]
    hitches = [r for r in perf if r.get("type") == "hitch"]
    marks = [r for r in perf if r.get("type") == "lag_mark"]
    head = next((r for r in perf if r.get("type") == "head"), {})
    # (logs written before #443 was mended have an empty biome in the head and the first windows)
    named = [r.get("context", {}).get("biome") for r in windows] + [head.get("biome")]
    biome = next((b for b in named if b), "?")
    frames = sum(int(w["frames"]) for w in windows)
    seconds = sum(int(w["frames"]) * float(w["gap_mean"]) for w in windows) / 1000.0
    parts_total = {}
    for w in windows:
        for name, (total, _worst) in w.get("parts", {}).items():
            parts_total[name] = parts_total.get(name, 0.0) + float(total)
    over = {k: sum(int(w.get(k, 0)) for w in windows) for k in ("over_20", "over_25", "over_33")}
    return {"path": path, "biome": biome, "frames": frames, "seconds": seconds, "windows": windows, "hitches": hitches, "marks": marks,
            "head": head, "parts": {n: t / frames for n, t in parts_total.items()} if frames else {}, "over": over, "match": match,
            "worst": max((float(w["gap_max"]) for w in windows), default=0.0)}


def in_window(records, start, end):
    return [r for r in records if start <= float(r.get("t", -1)) <= end]


def costliest(parts):
    """The part that cost most, as (name, ms), from a dict of name -> ms or name -> [total, worst]."""
    best = ("none", 0.0)
    for name, value in parts.items():
        ms = float(value[1] if isinstance(value, (list, tuple)) else value)
        if ms > best[1]:
            best = (name, ms)
    return best


def describe_events(records, t, lookback):
    """The match events in the `lookback` seconds before `t`, as short text."""
    out = []
    for r in in_window(records, t - lookback, t):
        if r.get("type") in MATCH_KINDS:
            detail = " ".join("%s=%s" % (k, r[k]) for k in ("id", "spell", "victim", "by", "with", "amount", "page", "x", "y") if k in r)
            out.append("%5.2fs %s %s" % (float(r["t"]), r["type"], detail))
    return out


def report(world, worst_count):
    name = os.path.basename(world["path"])
    seconds = world["seconds"]
    fps = world["frames"] / seconds if seconds > 0 else 0.0
    print("=" * 78)
    print("%s  biome %s  %.1f s  window %s  vsync %s" % (name, world["biome"], seconds, world["head"].get("window", "?"),
                                                    world["head"].get("vsync", "?")))
    if world["frames"] == 0:
        print("  no frames recorded")
        return
    share = {k: world["over"][k] / world["frames"] for k in world["over"]}
    print("  frames %d   average %.1f fps   worst frame %.1f ms" % (world["frames"], fps, world["worst"]))
    print("  share of frames over 20 ms %.2f%%   over 25 ms %.2f%%   over 33 ms %.2f%%" % (
        100 * share["over_20"], 100 * share["over_25"], 100 * share["over_33"]))
    print("  hitches (frames over 25 ms): %d" % len(world["hitches"]))
    worst = sorted(world["hitches"], key=lambda r: -float(r.get("gap_ms", 0)))[:worst_count]
    for hitch in worst:
        t = float(hitch["t"])
        part, ms = costliest(hitch.get("parts", {}))
        context = hitch.get("context", {})
        print("  hitch at %7.2f s  gap %6.1f ms  process %5.1f  physics %5.1f  cpu %5.1f  gpu %5.1f  costliest part: %s %.1f ms" % (
            t, float(hitch["gap_ms"]), float(hitch.get("process_ms", 0)), float(hitch.get("physics_ms", 0)),
            float(hitch.get("cpu_ms", -1)), float(hitch.get("gpu_ms", -1)), part, ms))
        print("      counts: wizards %s mobs %s shots %s clouds %s lasting %s fires %s danger %s" % (
            context.get("wizards", "?"), context.get("mobs", "?"), context.get("shots", "?"), context.get("clouds", "?"),
            context.get("lasting", "?"), context.get("fires", "?"), context.get("danger", "?")))
        events = describe_events(world["match"], t, 2.0) if world["match"] else [
            "%5.2fs %s" % (float(r["t"]), r["type"]) for r in hitch.get("recent", [])]
        for line in events[-6:]:
            print("      before: " + line)
    print("  lag marks: %d" % len(world["marks"]))
    for mark in world["marks"]:
        t = float(mark["t"])
        before = in_window(world["windows"], t - 5.0, t)
        if before:
            gaps = [float(w["gap_max"]) for w in before]
            fps_before = sum(int(w["frames"]) for w in before) / (sum(int(w["frames"]) * float(w["gap_mean"]) for w in before) / 1000.0)
            parts = {}
            for w in before:
                for n, (total, _) in w.get("parts", {}).items():
                    parts[n] = parts.get(n, 0.0) + float(total)
            part, ms = costliest(parts)
            print("    marked at %7.2f s: last 5 s %.1f fps, worst frame %.1f ms, costliest part %s %.1f ms (total over the 5 s)" % (t, fps_before, max(gaps), part, ms))
        else:
            print("    marked at %7.2f s: no frames in the 5 s before" % t)
        for line in describe_events(world["match"], t, 5.0) if world["match"] else []:
            print("      5 s before: " + line)
    print("  average cost per frame (ms, parts): " + (", ".join("%s %.2f" % (n, v) for n, v in sorted(world["parts"].items(), key=lambda kv: -kv[1])) or "none"))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("target", nargs="?", default=game_folder(), help="a perf log or a folder of them (default: the game's perf_logs)")
    parser.add_argument("--worst", type=int, default=10, help="how many hitches to list per world")
    args = parser.parse_args()
    paths = perf_logs(args.target)
    if not paths:
        print("no performance logs in %s" % args.target)
        return
    for path in paths:
        perf, match = load(path)
        report(world_of(perf, match, path), args.worst)
    print("=" * 78)


if __name__ == "__main__":
    main()
