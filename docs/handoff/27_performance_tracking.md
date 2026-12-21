# 27. Performance tracking (planned 2026-12-04; built 2026-12-04, uncommitted)

## As built (2026-12-04)

Built on the working tree while Session E of `26_notes_plan.md` was still open (its report does not exist; the owner chose to build now). The tracking is read-only. Where the build differs from the plan below:
- **Files:** `scripts/core/perf_timer.gd` (`PerfTimer`), `scripts/ui/perf_recorder.gd` (`PerfRecorder`: the file, the 0.1 s summary, hitches, L, K and the counter), `tools/read_perf.py`, `tools/perf_chart.py`. Checks: `tests/unit/perf_timer_test.gd` (removed 2026-12-18), `tests/checks/perf_recorder_check` (removed 2026-12-18) (registered), `tests/checks/perf_determinism_check` (removed 2026-12-18) with `perf_determinism_world` (registered; each variant runs in its own process, because a second world in one process does not repeat the first).
- **The shared name** is `MatchRecorder.stem_for(world)` (a meta on the world, so whichever recorder asks first makes it); it replaces the stamp logic in `MatchRecorder._ready`. The stem is `<stamp>_w<n>`; the files are `match_<stem>` (or `net_`) and `perf_<stem>`.
- **The clock:** `MatchRecorder.clock()` while the match log is written (`writing()`); otherwise the perf file counts its own, the same way (a network game with share-logs off writes no match log).
- **Two additions to the perf record:** `over_20`, `over_25`, `over_33`, the frame counts over those gaps, because the reader needs the share of frames and a 0.1 s window of min/mean/max cannot give it.
- **Hitch context:** the last three match records of the kinds that explain a hitch (`MatchRecorder.recent()`), and the counts the flags read (`MatchRecorder.counts()`). A `portal` record is written by `FieldPortal.open()`.
- **Parts:** `planner` (around `MovePlan.work` in `move_do.gd`), `brains` (around `brain.think`, which contains the planner's time), `scenery` (every per-frame function in `scripts/scenery/`, wrapped: the body is now `_process_body` / `_physics_body`), `portals` (`FieldPortal._process`), `liquids` (`Pond._flow`), `terrain` (`Terrain.dig`, now a wrapper around `_dig`).
- **Process priority** is 1000: Godot runs lower values first, so the recorder runs last.
- **Keys:** L and K are read in the recorder's `_unhandled_key_input`, not while the chant box is open. The counter is a `CanvasLayer` owned by the recorder (not a HUD scene edit); the setting is `GameSettings` `perf_counter`.
- **Budget:** `PerfRecorder.budget`, 50 MB, oldest perf file first; `MatchRecorder`'s 400 MB is separate.
- **Not sent:** a network game's perf file stays on the person's machine; only the match log is sent.

Purpose (owner): the owner plays real matches and the game writes down how it ran, so that a reader (the owner, or an agent) can open the logs afterwards and see **where and when** jitter and lag happen and **which part of the game** caused them. Written so a smaller model can build it. Build it **after** the jitter work of `26_notes_plan.md` item 8 (Session E) is finished; read that session's report first.

Rules for the builder: read `AGENTS.md` and this chapter first. Do not commit. Python only through uv (`uv run --isolated --with zstandard python -I ...`). Standard practice only (AGENTS.md): use Godot's own tools, named below, and the JSON Lines format the game's logs already use. Read these before writing code (not re-read when this chapter was written):
- `Performance` (monitors, `add_custom_monitor`, `get_custom_monitor`): https://docs.godotengine.org/en/stable/classes/class_performance.html
- `RenderingServer.viewport_set_measure_render_time`, `viewport_get_measured_render_time_cpu`, `viewport_get_measured_render_time_gpu`: https://docs.godotengine.org/en/stable/classes/class_renderingserver.html
- Godot's performance guide: https://docs.godotengine.org/en/stable/tutorials/performance/index.html
- JSON Lines: https://jsonlines.org (the game's `JsonLog` writes it).
Report every 15 minutes. If a step does not match the code, stop and tell the owner.

## What exists

`MatchRecorder` (`scripts/ui/match_recorder.gd`) writes one JSON Lines file per world to `user://match_logs/` (`match_<stamp>_w<n>.jsonl.zst`) through `JsonLog` (`scripts/core/json_log.gd`): casts, hits, AI decisions, objects, states and so on, each with `t` (seconds since the world began) and `type`. It records only matches a person plays (`MatchRecorder.attach`: `Library.real_match()`, not `Net.dedicated`). It records **nothing about performance**. Its folder is kept under 400 MB (`BUDGET`, `_forget_old`). `tools/read_match.py` and `tools/log_reader.py` read the files. `tests/tools/perf.tscn` (removed 2026-12-18) is a one-off probe, not tracking.

## The owner's decisions (2026-12-04)

- **Where:** a **sidecar file per world**, `user://perf_logs/perf_<stamp>_w<n>.jsonl.zst`, with the same `<stamp>` and `<n>` as the world's match log and the same clock `t`, so a reader merges the two by time. It has its **own 50 MB budget**, oldest deleted first (do not touch the 400 MB match budget).
- **When:** always on in real matches the person plays (same conditions as `MatchRecorder.attach`, but also in network games on the person's own machine; **never the dedicated server**).
- **A steady summary every 0.1 s**, and **a detailed record for any frame over 25 ms** (a hitch).
- **Frame pacing:** each summary holds the spread of the frame gaps (min, mean, max, and the standard deviation) of the frames in it, from real clock ticks (`Time.get_ticks_usec`), not the smoothed `delta`.
- **CPU and GPU render time** per frame (the viewport render-time measurement).
- **Named suspects timed with Godot custom monitors:** the AI planner (`MovePlan`) and each AI's thinking; the world scenery and weather (squall, rain, embers, fog); portals, liquids and terrain changes; spells in flight, clouds, fires and lasting effects.
- **Context on every record:** biome, world number, world age; counts alive (wizards, mobs, shots, clouds, lasting spells); whether a portal opened, a page was read, or a world is collapsing; and once in the file's head, the window size, fullscreen and vsync.
- **Keys (owner: no F keys):** **L** writes a "lag just happened" marker and saves the last 10 s of fine detail; **K** shows or hides a tiny fps counter (off by default). Both are ignored while the chant box is open.
- **Overhead under 1 ms per frame, proven.** The tracking is **read-only**: it never changes game state, never uses `Dice`, never touches the physics, and a check proves a seeded match behaves identically with it on and off.
- **Reading:** a script that prints a summary and the worst hitches with what the game was doing, and an HTML chart (below). The agent reads the logs straight from the folder.

## Design

### The recorder: `scripts/ui/perf_recorder.gd`, `class_name PerfRecorder extends Node`
- Attached from where `MatchRecorder.attach(self)` is called (`scripts/arena/arena.gd` line ~96) by a static `PerfRecorder.attach(arena)` with the same guards, except: allowed when `Net.online()`, refused when `Net.dedicated`. Static flags `force` and `silent` like `MatchRecorder`'s, so checks and the AI arena do not write to the person's folder.
- The file name must share `<stamp>` and `<n>` with the world's match log. `MatchRecorder` keeps these in private statics (`_stamp`, `_world_number`): add one small public static function to `MatchRecorder`, `static func stem() -> String` (`"match_<stamp>_w<n>"` minus the prefix, or the network equivalent), and have `PerfRecorder` build its path from it. Do not read the private variables from outside (AGENTS.md "ask the object").
- Use `JsonLog.create(base)` and `JsonLog.write(t, type, fields)` so the file is JSON Lines and is packed with zstd the same way. Folder `user://perf_logs`, a `BUDGET := 50 * 1024 * 1024` and a `_forget_old` that follows `MatchRecorder._forget_old` (read it and copy its method, not a new scheme).
- `t` is the world's age as `MatchRecorder` uses it (`_clock += delta`): use the same source so the merge by time lines up. Read how `_clock` is made and share it (a public getter `MatchRecorder.clock()`), do not keep a second clock.
- Each frame (in `_process`, with `process_priority` very low so it runs last, and `process_mode` always): read `Time.get_ticks_usec()`, work out the real gap since the last frame, add the frame to a 0.1 s accumulator and to a ring buffer of the last 10 s of frames (at most 700 entries: `{t, gap_ms, process_ms, physics_ms, cpu_ms, gpu_ms, sections}`).
- Every 0.1 s write one `perf` record: `frames`, `gap_min`, `gap_mean`, `gap_max`, `gap_sd` (ms), `process_ms`, `physics_ms`, `cpu_ms`, `gpu_ms` (means), `draws`, `primitives`, `nodes`, `objects`, the section times (below: total ms and max ms in the 0.1 s), the context (biome, world, world age, counts, flags). Round to 0.1 ms. Keep each record small.
- A frame whose real gap is over 25 ms also writes a `hitch` record at once: the same fields for that frame alone, plus the sections' times in that frame, and the three most recent `MatchRecorder` events if cheap to know (cast, hit, portal), so the hitch carries its own cause.
- **L:** write `lag_mark` with the world age, then write the ring buffer's frames as `frame` records (the last 10 s). Ignore a second L within 2 s. Put the keys in `_unhandled_key_input` (the chant box's line edit takes the keys while it is open, so they do not arrive). Show a short "Lag marked" line to the person using the existing floating text, since a key with no reply would be taken for broken (AGENTS.md "never rely on sound alone"): one word on screen.
- **K:** show or hide a small `Label` in the HUD corner (find how the HUD is built, `scenes/hud.tscn`; an interface element is allowed) with `fps` and the worst frame of the last second, e.g. `60  worst 19 ms`. Off by default. Remember the choice in `GameSettings` (find how other settings are stored and add one, e.g. `perf_counter`).
- Window size, mode and vsync: write once in a `head` record (`DisplayServer.window_get_size()`, `window_get_mode()`, `window_get_vsync_mode()`).
- GPU and CPU render time: once, `RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)`; read `viewport_get_measured_render_time_cpu` / `_gpu` each frame. These do not exist on a headless run: record `-1` there and say so. Check the numbers on a **windowed** run (`--audio-driver Dummy`).

### The timers: `scripts/core/perf_timer.gd`, `class_name PerfTimer extends RefCounted`
- Static `begin(name: StringName)` and `end(name: StringName)` using `Time.get_ticks_usec()`; the totals and maxima per frame are kept in a static dictionary, cleared each frame by the recorder after it reads them. When no recorder is attached, `begin` and `end` return at once (one `if` on a static bool). They must never use `Dice` or touch the game.
- Register each name once with `Performance.add_custom_monitor("wizard/<name>", Callable(PerfTimer, "last_ms").bind(name), [], Performance.MONITOR_TYPE_TIME)` (check the exact signature in the docs for 4.7 first), so Godot's own debugger shows them too.
- Put the pairs only at the **owning loop** of each suspect, and say in the report which loop. Find them; do not guess:
  - `planner`: `MovePlan.work` (`scripts/brain/move_do.gd` / the planner file).
  - `brains`: each brain's whole tick (`WizardBrain`'s physics or process entry).
  - `scenery`: the world scenery's per-frame work (`scripts/arena/world_scenery.gd`, and `Squall`, `EmberRain`, `MistBank`, light shafts, the jungle rain).
  - `portals`: `FieldPortal`'s per-frame work (portal world).
  - `liquids`: `LiquidGrid` and `Pond` stepping.
  - `terrain`: `Terrain.dig` and anything that rebuilds terrain or its collision.
  - **Spells, clouds, fires and lasting effects:** these run in their own `_physics_process` on each node, so there is no single loop to time. Do **not** edit every spell. Instead record, in the context, how many exist in each group (`"shots"`, `"clouds"`, `"fires"`, `"lasting"`, `"danger"`) and the frame's physics time, and say in the report that a spell's own cost can only be inferred from these. If the owner wants a true per-spell timer, that is a separate job; ask.

### The reader: `tools/read_perf.py`
- Reads a perf log and the matching match log (same stem) with `tools/log_reader.py`. Prints, per world: biome, seconds, average fps, the share of frames over 20, 25 and 33 ms, the 10 worst hitches (time, gap, the section that cost most, the counts, and the events from the match log in the 2 s before it), the lag marks and what was happening 5 s before each, and which sections cost the most on average.
- No argument reads the game's perf folder (`%APPDATA%\Godot\app_userdata\wizard-game\perf_logs`).

### The chart: `tools/perf_chart.py`
- Writes `perf_report.html` (to a path given, default the scratch folder), one self-contained page with inline SVG and no external libraries: (1) frame time over the match with hitches in red, (2) for each hitch a stacked bar of which sections cost what, (3) the lag marks on the timeline with the casts, portals and falls from the match log, (4) a table comparing biomes (average and worst frame, share over 25 ms) across all the matches in the folder. Use the `dataviz` skill's rules for colors and axes if it is available. Look at the page with a screenshot.

## Proofs (each must be able to fail; show it fail once)
1. `tests/unit/perf_timer_test.gd` (removed 2026-12-18): begin and end add up, a name not begun is ignored, nothing happens when no recorder is attached.
2. `tests/checks/perf_recorder_check.gd` (removed 2026-12-18) (+ `.tscn`, registered in the test suite (removed 2026-12-18)): with `PerfRecorder.force` and a temp folder, run a world 120 frames; the file has a `head`, `perf` records about 10 a second, each with the fields above; a deliberate hitch (an `OS.delay_msec(60)` in the test) writes exactly one `hitch` record carrying a section time; the L key writes `lag_mark` and the 10 s lookback frames (simulate the key through `Input.parse_input_event`); the budget deletes the oldest file when over; the stem matches the match log's.
3. **Determinism:** run the same seeded match (find how `tests/checks` (removed 2026-12-18) do it with `--twice` and a seed) for N frames with `PerfRecorder` attached and then not: compare every wizard's position and the world's dice state; any difference fails.
4. **Overhead:** `tests/tools/perf.tscn` (removed 2026-12-18) (read it; add an option to attach the recorder) on a jungle and a portal world with the AI awake, tracking on and off, windowed, `--audio-driver Dummy`: the mean process time difference must be **under 1 ms**; report the numbers. If over, stop and tell the owner.
5. A windowed run of the real game scene for a minute: the file exists, merges with the match log by `t`, `read_perf.py` prints a sensible report, the chart opens and looks right (screenshots).
6. the test suite (removed 2026-12-18) and the test suite (removed 2026-12-18): only the failures that fail on the unchanged code (list them first by running before you start).

## Hand-play checklist for the owner
Play a match, with the counter on (K). Press L when it stutters. Afterwards ask the agent to read the perf folder, or run `uv run --isolated --with zstandard python -I tools/read_perf.py`. Check the counter does not itself make the game stutter.

## Starting prompt
"Read AGENTS.md and docs/handoff/27_performance_tracking.md. First read the report of the jitter session (`docs/handoff/26_notes_plan.md` item 8) and say what it found. Then build the performance tracking exactly as chapter 27 says, in this order: PerfTimer, PerfRecorder, the keys and counter, the reader, the chart, then the proofs. Do not commit. Stop and tell me if a step does not match the code. Report every 15 minutes."
