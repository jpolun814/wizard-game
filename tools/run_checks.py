"""Runs the game's checks side by side and prints one line for each: ok, or FAILED with where its output is and why.

    python tools/run_checks.py                 the quick set
    python tools/run_checks.py --full          the quick set and the slow checks: whole matches, two or three copies talking over a network
    python tools/run_checks.py -j 3 stairs     only checks with "stairs" in the name, three copies of the game at a time
    python tools/run_checks.py --twice         each check twice with the same dice, comparing the two runs frame by frame: they must be the same
    python tools/run_checks.py --seeds 2-6     each check with five other seeds, to see whether it holds in other games too
    python tools/run_checks.py --cov           also measure line coverage (see tools/coverage_run.py)

(--all is the old name of --full.) Pictures that need a window are not in either. A check comes out the same every time, however busy the computer is:
  * it runs in a copy of the project as it was when the run began, with a save folder of its own (tools/steady.py);
  * the dice start from a seed, and every frame is as long as every other (scripts/core/steady_run.gd);
  * the copies of a network check go frame by frame together, and what they say goes through the runner: no port of the computer's is named, and nothing waits for a clock;
  * it is called stuck by how much work it has done, never by how long that took;
  * and it is run once. A check that fails has failed: there is no second try, and nothing is called flaky.
The long checks are split into shards that run side by side (a name ending #1, #2... is one shard), and the longest start first, by how long each took last time.
Each check's output is kept in the folder given by CHECK_OUT (default: a temp folder), as check_<name>.txt. Exit code is the number of checks that failed.
"""
import argparse
import concurrent.futures
import json
import os
import re
import shutil
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import steady

ROOT = steady.ROOT
GODOT = steady.GODOT

# (name, kind, arguments): "script" runs `-s tests/name.gd`, with none of the game's autoloads (only the gestures, which must do without them), "scene" runs the scene, "net" runs the scene once for each of the roles named.
CHECKS = [
    ("test_gestures", "script", ""),
    ("test_pages", "scene", ""),
    ("test_nav#1", "scene", "seeds=2 first=0"),
    ("test_nav#2", "scene", "seeds=2 first=2"),
    ("test_nav#3", "scene", "seeds=2 first=4"),
    ("test_stages", "scene", "seeds=4"),
    ("test_liquid", "scene", ""),
    ("knowledge_check", "scene", ""),
] + [(name, "scene", "") for name in (
    "scripts_load_check", "movement_paths_check", "sound_ownership_check", "sound_cues_check", "flow_check", "tutorial_check", "tutorial_path_check", "room_sense_check", "menu_check", "settings_check", "lab_revive_check", "sparring_check", "dither_check", "behind_wall_check", "likeness_check", "parts_check", "pose_check", "stairs_check", "stairwell_check", "castle_spells_check", "castle_sinkhole_fall_check",
    "biome_jump_check", "page_underfoot_check", "earthquake_check", "stonefall_check", "sinkhole_check", "sinkhole_biomes_check", "ridge_check", "stalagmite_check", "parity_check", "air_momentum_check", "coating_check", "laws_check", "spell_sweep_check", "lifecycle_check", "laws_matrix_check", "mob_sweep_check", "spellbook_check", "controls_check", "forced_stroke_check", "two_casters_check", "input_replay_check", "bubbles_check", "combo_check", "interaction_check",
    "ritual_check", "library_screen_check", "avalanche_check", "pieces_check", "spellbook_order_check", "arrival_check", "sneak_check", "decoy_hint_check", "match_isolation_check", "lights_check", "frost_ground_check", "page_flight_check", "duel_check", "new_spells_check", "heal_check", "punch_check", "hit_source_check", "limits_check", "hex_private_check",
    "cluster_check", "brains_start_check", "blizzard_freeze_check", "blizzard_melt_check", "group_a_check", "group_d_check", "flytrap_check", "snail_check", "podium_check", "group_c_check", "group_b_check", "leech_check", "raise_dead_check", "golem_check", "mirage_check", "recorder_check", "perf_recorder_check", "perf_determinism_check", "log_upload_check", "sphere_check", "lab_sphere_check", "eye_check", "puppet_swing_check",
)] + [("route_check", "scene", "seed=7 moves=90"), ("soak_check", "scene", "seconds=12 only=graveyard,ocean,sky")] + [("brain_spells_check#%d" % k, "scene", "shard=%d/4" % k) for k in range(4)]

# Slower checks, or ones that need arguments: run with --full. (route_check goes on to more moves than the quick set's.)
SLOW = [("soak_check#a", "scene", "seconds=40 only=graveyard,mountains,jungle"), ("soak_check#b", "scene", "seconds=40 only=ashlands,castle,underground"), ("soak_check#c", "scene", "seconds=40 only=portals,ocean,sky"), ("route_check#a", "scene", "seed=7 moves=260"), ("movement_drills", "scene", "ai=only"), ("cross_check#wall", "scene", "seed=131 kind=wall spells=Liana"), ("cross_check#slab", "scene", "seed=131 kind=wall spells=Stone%Wall"), ("cross_check#armor", "scene", "seed=140 kind=chasm spells=Obsidian%Armor,Geyser"), ("cross_check#step", "scene", "seed=140 kind=chasm spells=Shadow%Step"), ("cross_check#pads", "scene", "seed=231 kind=piranhas spells=Lily%Pads"), ("cross_check#gas", "scene", "seed=353 kind=gas spells=chant:deep_breath"), ("cross_check#none", "scene", "seed=131 kind=wall spells="), ("intro_check#online", "scene", "mode=online"), ("debug_end_check#win", "scene", "mode=win"), ("debug_end_check#lose", "scene", "mode=lose"), ("route_check#b", "scene", "seed=3 moves=150"),
        ("ai_drills_check#0", "scene", "shard=0/4"), ("ai_drills_check#1", "scene", "shard=1/4"), ("ai_drills_check#2", "scene", "shard=2/4"), ("ai_drills_check#3", "scene", "shard=3/4"),
        ("net_check", "net", "host,client"), ("net_crowd_check", "net", "host,first,second"), ("net_hazard_check", "net", "host seed=2,client seed=2"),
        ("net_match_check", "net", "host,client"), ("dedicated_check", "net", "server,client"), ("net_spells_check", "net", "host,client"), ("test_world#1", "scene", "seeds=5 first=0"), ("test_world#2", "scene", "seeds=5 first=5"), ("test_world#3", "scene", "seeds=5 first=10"), ("test_world#4", "scene", "seeds=5 first=15"), ("test_world#5", "scene", "seeds=5 first=20"), ("test_world#6", "scene", "seeds=5 first=25"), ("showcase:checks", "scene", "scenario=checks"), ("showcase:newspells", "scene", "scenario=newspells")] + [(name, "scene", "") for name in (
    "collapse_check", "gate_check", "follow_check", "geyser_check", "wall_liquid_check", "eruption_check", "dark_check", "spectate_check", "stats_check",
    "pull_check", "spark_check", "canopy_check", "thunderstorm_check", "regen_check", "sentinel_check", "knight_check", "wild_shape_check", "liquid_world_check", "dig_out_check", "lab_sinkhole_check", "page_count_check",
    "portal_world_check", "ocean_world_check", "sky_world_check", "spell_fixes_check", "spoils_check", "stage_jump_check", "intro_check", "epilogue_check", "epilogue_jump_check", "eclipse_check", "minimap_check",
)]


STARTUP = 6.0   # seconds a copy of the game takes to start and load the project: what a batch pays once and not once for each check
BATCH_WORK = 40.0   # seconds of checking (without the start) a batch is filled up to

# Checks played one after another in one game (see run_batch) rather than each in a game of its own. Each is proved to come out the same there as alone
# (`python tools/run_checks.py --prove-batches`): one that does not goes out of this list, and is run alone.
BATCHED = [
    "test_pages", "test_liquid", "knowledge_check", "scripts_load_check", "movement_paths_check", "sound_ownership_check", "sound_cues_check", "tutorial_check",
    "tutorial_path_check", "room_sense_check", "menu_check", "settings_check", "lab_revive_check", "dither_check", "behind_wall_check", "likeness_check", "parts_check",
    "pose_check", "stairs_check", "stairwell_check", "castle_spells_check", "castle_sinkhole_fall_check", "biome_jump_check", "earthquake_check", "stonefall_check",
    "sinkhole_check", "sinkhole_biomes_check", "ridge_check", "stalagmite_check", "parity_check", "air_momentum_check", "coating_check", "laws_check",
    "laws_matrix_check", "spellbook_check", "controls_check", "forced_stroke_check", "two_casters_check", "bubbles_check", "combo_check", "interaction_check",
    "ritual_check", "library_screen_check", "avalanche_check", "pieces_check", "spellbook_order_check", "arrival_check", "sneak_check", "decoy_hint_check",
    "match_isolation_check", "lights_check", "frost_ground_check", "page_flight_check", "heal_check", "punch_check", "hit_source_check", "limits_check",
    "hex_private_check", "cluster_check", "blizzard_freeze_check", "blizzard_melt_check", "group_d_check", "flytrap_check", "snail_check", "podium_check",
    "group_c_check", "group_b_check", "leech_check", "mirage_check", "recorder_check", "perf_determinism_check", "log_upload_check", "sphere_check", "lab_sphere_check",
    "eye_check", "puppet_swing_check", "gate_check", "follow_check", "geyser_check", "wall_liquid_check", "spectate_check", "stats_check", "pull_check", "spark_check",
    "canopy_check", "thunderstorm_check", "knight_check", "wild_shape_check", "liquid_world_check", "dig_out_check", "lab_sinkhole_check", "sky_world_check",
    "spell_fixes_check", "spoils_check", "stage_jump_check", "epilogue_jump_check", "eclipse_check", "minimap_check",
]


def pack(pool, times):
    """The checks of the pool shared out into batches of about BATCH_WORK seconds of checking each, the longest placed first (each into the batch with least in it)."""
    if not pool:
        return []
    cost = lambda c: times.get(c[0] + "@batch", max(times.get(c[0], 14.0) - STARTUP, 1.0))
    count = max(1, round(sum(cost(c) for c in pool) / BATCH_WORK))
    groups = [[0.0, []] for _ in range(count)]
    for check in sorted(pool, key=lambda c: -cost(c)):
        group = min(groups, key=lambda g: g[0])
        group[0] += cost(check)
        group[1].append(check)
    return [g[1] for g in sorted(groups, key=lambda g: -g[0]) if g[1]]


NET_ENV = {"dedicated_check": {"WIZARD_HURRY": "0.4"}}  # what every copy of a network check is told besides its role


def log_folder():
    """Where this run writes its logs: a folder of its own under one for this copy of the project, so that two runs at once (or a run in another
    worktree) never write over each other's logs. The times of the checks (times.json) are kept one level up, shared by the runs of this copy."""
    folder = os.environ.get("CHECK_OUT")
    if folder:
        return folder
    base = steady.base_folder()
    folder = os.path.join(base, "run_%s_%d" % (time.strftime("%m%d_%H%M%S"), os.getpid()))
    os.makedirs(folder, exist_ok=True)
    runs = sorted(d for d in os.listdir(base) if d.startswith("run_"))
    for old in runs[:-12]:  # (the last twelve runs are kept)
        shutil.rmtree(os.path.join(base, old), ignore_errors=True)
    return folder


def test_file(name, extension):
    """Where a check's file is: the checks, the looks (a scenario of the showcase) or the tools (a simulation) folder of tests/."""
    for folder in ("checks", "looks", "tools"):
        path = "tests/%s/%s.%s" % (folder, name, extension)
        if os.path.exists(os.path.join(ROOT, path)):
            return path
    return "tests/checks/%s.%s" % (name, extension)


# Engine errors that are only the game closing with things still alive (a check quits without freeing its world): not the check's finding.
SHUTDOWN_NOISE = ("still in use at exit", "RID allocations", "leaked at exit", "ObjectDB instances leaked", "Pages in use exist at exit", "RenderingServer::get_singleton",
                  "were leaked", "Resource still in use", "instances of", "orphan")


def engine_errors(text):
    """How many lines the engine printed as an ERROR that are not shutdown noise: a mesh built from nothing, a polygon that cannot be filled, a bad parameter.
    They are not script errors and they do not stop the game, so nothing failed on them until they were counted."""
    return sum(1 for line in text.splitlines() if line.startswith("ERROR:") and not any(n in line for n in SHUTDOWN_NOISE))


def commands_of(check, project):
    """The command lines of a check, one for each copy of the game it is played by, and which of them are servers (they end when the others have)."""
    name, kind, args = check
    base = name.split("#")[0].split(":")[0]
    if kind == "script":
        return [[GODOT, "--headless", "--path", project, "-s", test_file(base, "gd")] + (["--"] + args.split() if args else [])], []
    start = [GODOT, "--headless", "--fixed-fps", "60", "--path", project]
    if kind == "scene":
        return [start + [test_file(base, "tscn")] + (["--"] + args.split() if args else [])], []
    roles = args.split(",")
    commands = [start + ["--", "--server"] if role == "server" else start + [test_file(base, "tscn"), "--", "role=" + role.split(" ")[0]] + role.split(" ")[1:] for role in roles]
    return commands, [k for k, role in enumerate(roles) if role == "server"]


SAID = re.compile(r"^\s*(PASS|FAIL)\b|\b(ok|PASS|PASSED|passed|FAILED)\b", re.M)
WENT_WRONG = re.compile(r"^\s*FAIL(ED)?\b|\bFAILED\b", re.M)


def label_of(name, seed, trace=""):
    return re.sub(r"[:#]", "_", name) + ("" if seed == 1 else "_s%d" % seed) + ("_again" if trace.endswith("2") else "")


def run_batch(names, folder, project, extra_env, instrumented, seed, trace=""):
    """Runs several checks one after another in one game (tests/tools/batch_run.tscn: the game starts once for all of them) and judges each as if it had run alone,
    from the lines between its own markers. Returns a list of (name, passed, seconds, path of its log, why not, its text), one for each check. A check the batch
    never got to (the batch was stuck, or the game ended) has not run, and fails."""
    label = label_of("batch_" + names[0], seed, trace)
    command = [GODOT, "--headless", "--fixed-fps", "60", "--path", project, "tests/tools/batch_run.tscn", "--", "checks=" + ",".join(names)]
    codes, texts, stuck, _ = steady.run_copies([command], folder, label, project, seed, trace, extra_env(label))
    text = texts[0]
    results = []
    for name in names:
        begun = re.search(r"^##### begin %s$" % re.escape(name), text, re.M)
        ended = re.search(r"^##### end %s (\d+) ([\d.]+)$" % re.escape(name), text, re.M)
        if begun and ended:
            good, seconds, path, why, own = judge(name, seed, trace, folder, instrumented, [int(ended.group(1))], [text[begun.end():ended.start()].strip("\n") + "\n"], "")
            results.append((name, good, float(ended.group(2)), path, why, own))
        else:
            own = text[begun.end():].strip("\n") + "\n" if begun else ""
            reason = stuck or "the game ended with exit code %s %s this check" % (codes[0], "inside" if begun else "before it began")
            good, seconds, path, why, own = judge(name, seed, trace, folder, instrumented, [1], [own], "did not run to its end in a batch: " + reason)
            results.append((name, False, 0.0, path, why, own))
    return results


def run_one(check, folder, project, extra_env, instrumented, seed, trace=""):
    """Runs a check once. It passes when every copy ends with no error code, says that something held and that nothing did not, and neither the scripts nor the engine
    print an error. Nothing is run again: a check that fails has failed."""
    name, kind, args = check
    label = label_of(name, seed, trace)
    commands, lasting = commands_of(check, project)
    extra = dict(extra_env(label), **NET_ENV.get(name, {}))
    codes, texts, stuck, seconds = steady.run_copies(commands, folder, label, project, seed, trace, extra, lasting)
    good, _, path, why, text = judge(name, seed, trace, folder, instrumented, codes, texts, stuck)
    return good, seconds, path, why, text


def judge(name, seed, trace, folder, instrumented, codes, texts, stuck):
    """Whether one check passed, from how its copies ended and what they printed. Returns (passed, 0, path of its log, why not, its text)."""
    label = label_of(name, seed, trace)
    text = ("\n" + "=" * 20 + "\n").join(texts) + ("\nFAILED: %s\n" % stuck if stuck else "")
    broken = text.count("SCRIPT ERROR") + engine_errors(text)
    why = []
    if stuck:
        why.append(stuck)
    elif any(codes):
        why.append("exit code %s" % ", ".join(str(c) for c in codes if c))
    if WENT_WRONG.search(text):
        why.append("something did not hold")
    if broken > 0 and not instrumented:
        why.append("%d errors printed" % broken)
    if not SAID.search(text):
        why.append("it did not say that anything held")
    if why:
        text += "\n(run_checks: %s; seed %d)\n" % ("; ".join(why), seed)
    path = os.path.join(folder, "check_%s.txt" % label)
    with open(path, "w", encoding="utf-8") as out:
        out.write(text)
    return not why, 0.0, path, "; ".join(why), text


def says(text):
    """What a check printed, without what differs from run to run and is not the game's: how long things took, the numbers of objects, what was left at the end."""
    kept = [line for line in text.splitlines() if not line.startswith(("INFO", "   (", "Godot Engine v")) and line.strip() and not any(n in line for n in SHUTDOWN_NOISE) and "at: cleanup" not in line and "at: clear" not in line]
    return [re.sub(r"#\d{6,}|\b\d{9,}\b", "#", re.sub(r"\b[\d.]+ ?(ms|s)\b", "# s", re.sub(r"\d{4}-\d\d-\d\dT[\d-]+", "#", line))) for line in kept]


def parted(traces, texts, copies, lasting):
    """Where two runs of a check first differ, or "". (A server is stopped from outside when the others have ended, so how far it got then is not compared.)"""
    for k in range(copies):
        a, b = ([line for line in open(t + ("" if copies == 1 else ".%d" % k), encoding="utf-8", errors="replace")] for t in traces)
        for x, y in zip(a, b):
            if x != y:
                return "parted at physics frame %s%s" % (x.split(" ")[0], "" if copies == 1 else " (copy %d)" % k)
        if len(a) != len(b) and k not in lasting:
            return "one run went on longer (%d and %d lines of trace)" % (len(a), len(b))
    a, b = says(texts[0]), says(texts[1])
    for x, y in zip(a, b):
        if x != y:
            return "printed differently: %s | %s" % (x[:110], y[:110])
    return "" if len(a) == len(b) else "one printed more lines"


def prove(pool, groups, folder, project, extra_env, jobs):
    """Plays each batched check alone and in its batch, and says whether the two are the same: the same verdict, the same lines printed (what differs from run to run and is
    not the game's, as the times, is left out). One that is not the same must go out of BATCHED. Returns the number that differ."""
    alone, batch = {}, {}
    with concurrent.futures.ThreadPoolExecutor(max(jobs, 3)) as threads:
        futures = {threads.submit(run_one, c, folder, project, extra_env, False, 1): ("alone", c[0]) for c in pool}
        futures.update({threads.submit(run_batch, [c[0] for c in g], folder, project, extra_env, False, 1): ("batch", g[0][0]) for g in groups})
        for future in concurrent.futures.as_completed(futures):
            kind, name = futures[future]
            if kind == "alone":
                alone[name] = future.result()
            else:
                for result in future.result():
                    batch[result[0]] = result
    differ = 0
    for check in pool:
        name = check[0]
        a, b = alone[name], batch.get(name)
        if b is None:
            apart = "it never ran in a batch"
        elif a[0] != b[1]:
            apart = "alone it %s, in the batch it %s" % ("passed" if a[0] else "failed", "passed" if b[1] else "failed")
        else:
            lines_a, lines_b = says(a[4]), says(b[5])
            apart = ""
            for x, y in zip(lines_a, lines_b):
                if x != y:
                    apart = "printed differently: %s | %s" % (x[:100], y[:100])
                    break
            if not apart and len(lines_a) != len(lines_b):
                apart = "one printed more lines (%d and %d)" % (len(lines_a), len(lines_b))
        print("%-7s %-30s alone %5.1fs, in batch %5.1fs  %s" % ("SAME" if not apart else "DIFFERENT", name, a[1], b[2] if b else 0.0, apart), flush=True)
        differ += 1 if apart else 0
    print("%d of %d are not the same in a batch as alone" % (differ, len(pool)))
    return differ


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("only", nargs="*", help="run only the checks whose name contains one of these")
    parser.add_argument("-j", type=int, default=os.cpu_count() or 4, help="how many copies of the game to run at once")
    parser.add_argument("--full", "--all", dest="all", action="store_true", help="the slower checks too")
    parser.add_argument("--skip", default="", help="comma-separated names of checks to leave out (tools/test.py leaves out the quarantined ones)")
    parser.add_argument("--seeds", default="1", help="the dice's seeds to run each check with: 1 unless told otherwise (2-6 runs each five times, with five different games)")
    parser.add_argument("--twice", action="store_true", help="run each check twice with the same seed and say where the two runs differ: they never should")
    parser.add_argument("--alone", action="store_true", help="play every check in a game of its own, none in a batch")
    parser.add_argument("--prove-batches", action="store_true", help="play each batched check alone and in its batch and say whether the two are the same")
    parser.add_argument("--cov", action="store_true", help="measure line coverage in a scratch copy of the project")
    options = parser.parse_args()
    folder = log_folder()
    os.makedirs(folder, exist_ok=True)
    quick = [c for c in CHECKS if not (options.all and c[0] == "route_check")]  # the long route check replaces the short one
    skipped = [s for s in options.skip.split(",") if s]
    checks = [c for c in quick + (SLOW if options.all or options.only else []) if (not options.only or any(word in c[0] for word in options.only)) and c[0].split("#")[0] not in skipped]
    seeds = []
    for part in options.seeds.split(","):
        low, _, high = part.partition("-")
        seeds += range(int(low), int(high or low) + 1)
    extra_env = lambda name: {}
    if options.cov:
        import coverage_run
        project, extra_env = coverage_run.prepare(folder)
        checks = [c for c in checks if c[1] in ("scene", "net") and c[0] not in ("route_check", "test_world")]  # these two take too long counted line by line  # a script run with -s has no autoloads, so the counter cannot be there
    else:
        project = os.environ.get("WIZARD_PROJECT") or steady.project_copy()
    times_path = os.environ.get("CHECK_TIMES") or os.path.join(os.path.dirname(folder) if os.path.basename(folder).startswith("run_") else folder, "times.json")
    try:
        times = json.load(open(times_path))
    except (OSError, ValueError):
        times = {}
    batched = set() if options.alone or options.cov or options.twice else set(BATCHED)
    pool = [c for c in checks if c[0] in batched]
    checks = [c for c in checks if c[0] not in batched]
    groups = pack(pool, times)
    if options.prove_batches:
        return prove(pool, groups, folder, project, extra_env, options.j)
    units = [("one", c) for c in checks] + [("group", g) for g in groups]
    weight = lambda u: times.get(u[1][0], 20.0) if u[0] == "one" else STARTUP + sum(times.get(c[0] + "@batch", 5.0) for c in u[1])
    units.sort(key=lambda u: -weight(u))  # the longest first, so the short ones fill the gaps after
    started = time.time()
    failed, different = 0, []
    room = threading.Condition()
    free = [max(options.j, 3)]

    def run(unit, seed):
        kind, what = unit
        copies = len(commands_of(what, project)[0]) if kind == "one" else 1
        with room:  # (a check of two copies takes the room of two)
            room.wait_for(lambda: free[0] >= copies)
            free[0] -= copies
        try:
            if kind == "group":
                return [(check, seed, good, seconds, path, why, text, "") for check, (name, good, seconds, path, why, text) in zip(what, run_batch([c[0] for c in what], folder, project, extra_env, options.cov, seed))]
            check = what
            if not options.twice:
                return [(check, seed) + run_one(check, folder, project, extra_env, options.cov, seed) + ("",)]
            traces = [os.path.join(folder, "trace_%s_%d_%d" % (re.sub(r"[:#]", "_", check[0]), seed, k)) for k in (1, 2)]
            runs = [run_one(check, folder, project, extra_env, options.cov, seed, trace) for trace in traces]
            apart = parted(traces, [r[4] for r in runs], copies, commands_of(check, project)[1]) if check[1] != "script" else ("" if says(runs[0][4]) == says(runs[1][4]) else "printed differently")
            if not apart:
                for trace in traces:
                    for k in range(copies):
                        path = trace + ("" if copies == 1 else ".%d" % k)
                        if os.path.exists(path):
                            os.remove(path)
            return [(check, seed) + runs[0] + (apart,)]
        finally:
            with room:
                free[0] += copies
                room.notify_all()

    with concurrent.futures.ThreadPoolExecutor(free[0]) as pool_of_threads:
        for future in concurrent.futures.as_completed([pool_of_threads.submit(run, unit, seed) for unit in units for seed in seeds]):
            for check, seed, good, seconds, path, why, _, apart in future.result():
                name = check[0] + ("" if seeds == [1] else " seed %d" % seed)
                if seed == seeds[0]:
                    times[check[0] + ("@batch" if check[0] in batched else "")] = round(seconds, 1)
                print("%-7s %-30s %5.1fs%s%s" % ("ok" if good else "FAILED", name, seconds, "" if good else "  see %s  (%s)" % (path, why), "  DIFFERENT: " + apart if apart else ""), flush=True)
                failed += 0 if good else 1
                if apart:
                    different.append(name)
    try:
        json.dump(times, open(times_path, "w"))
    except OSError:
        pass
    print("%d failed, %d checks in %.0fs%s" % (failed, (len(checks) + len(pool)) * len(seeds), time.time() - started, ("  (not the same twice: %s)" % ", ".join(different)) if different else ""))
    if options.cov:
        coverage_run.report(project, folder)
    return failed + len(different)


if __name__ == "__main__":
    sys.exit(main())
