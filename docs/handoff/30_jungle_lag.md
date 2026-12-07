# 30. The jungle lag (diagnosed 2026-12-05; fixed in part 2026-12-05: see "Done" below)

## Done (2026-12-05)

The owner asked for the fix. Items 1 and 2 of "Proposed fix" are built; item 3 is not (it changes the feel of the whole game, so it waits for the owner).

- **Item 1, the int bug:** `MovePlan.effort` is a float (`scripts/brain/move_plan.gd`). Flights are now charged in full, so a flight costs about as much time per unit as any other work (before, a flight's steps were dropped).
- **Item 2, one budget for the match:** `scripts/brain/plan_budget.gd` (`PlanBudget`). The match holds one (`MatchState.plan_budget`, `MATCH_TICK` = two wizards' worth, 120 units a physics tick). Each thinking wizard asks for a share: the total split between the wizards who asked in the tick before, so a lone thinker still gets 60 as before and a crowd of eight gets 15 each. `MoveDo.tick_thought` and the way out (`get_out`) both take from it. A brain made with no match (tests, a single brain) has its own budget of one wizard's worth, so it plays as before. Counted, not timed: the match plays the same on any machine. Standing order 1: this is a compute cap, not a weight in any decision; a plan can only come out slower, never a different choice.
- **Measured** (headless, seed 15058962, 40 s, `tests/tools/perf.tscn ... track=1`, three runs each, before then after). The planner's worst single frame: jungle 25.6, 15.9, 15.5 ms before; 9.6, 9.6, 9.6 ms after. Graveyard (one run each): 18.2 before, 11.4 after. The planner's average per frame hardly moved (jungle about 1.5 ms before and after). Headless did not reproduce the owner's windowed 8-wizard stutter (the physics ticks stayed at 60 a second: no catch-up spiral), so the stutter itself is **not yet verified fixed**.
- **Checks:** `tests/unit` 114 tests pass. `run_checks` on the brain checks: `brain_spells_check` fails on the same seeds before and after, and fails **fewer** "the brain cast it" lines after (seed 2: 1 against 4; seed 3: 0 against 4). The others that fail are the same before and after (heal, punch, controls, gestures, laws, spell sweep, room sense, behind wall, dither, hit source, new spells: the owner's work in progress, not this change). `test_nav` and `mob_sweep_check` failed once in a 101-check run at `-j 4` and pass alone at `-j 1`, deterministic under `--twice`. `movement_paths_check` and `route_check` pass `--twice`.
- **Not done:** `tools/ai_trial.py` was not run: it compares the brain with the pre-rewrite yardstick, not with the code before this change, so it cannot measure this. A before-and-after match test of this change is still owed. Static checks stopped `tools/test.py` at `resource_check.py` (`tests/tools/batch_run.tscn` points at an untracked `batch_run.gd`, the owner's file); not touched.
- **Item 3 (owner's call):** `max_physics_steps_per_frame` (default 8) is unchanged. Lowering it trades the catch-up spiral for slower play under load.


The owner played a match on 2026-12-05 (logs stamped `2026-12-05T12-30-39`): every world ran smoothly except the jungle. Several earlier sessions benchmarked this without finding the cause. This chapter is the diagnosis, the evidence, what was ruled out, and the proposed fix. **No code was changed.** The temporary probes used in the investigation were removed (`git diff` was clean afterwards).

Before touching `scripts/brain/` for the fix, follow standing order 1 in `CLAUDE.md` (read the last section of `17_redesign_plan.md` and sections 27 and 27a of `23_movement_planning.md`, and say which plan step the work is). The fix below is about computing budget, not about what the AI decides, but it will shift timing slightly. This continues `26_notes_plan.md` item 8 / Session E (the planner part: "charge `MovePlan` work ... so it ... cannot spike").

## The finding in one paragraph

It is not the jungle as such: it is **the jungle when it is world 1, with all 8 wizards alive**, which happened in most of the owner's recent matches. In the jungle each AI movement plan (`MovePlan`) does about **6x the work** of a plan in other worlds. The planner's budget (`MoveDo.THOUGHT := 60` units per frame) is **per wizard**, not per world, so when jungle plans take 6x as long most of the 7 AI wizards are planning at once. The unit of work is also **mispriced**: flights are charged about 5x less than they cost, partly because of an **int truncation bug** (`var effort := 0` in `move_plan.gd`, flight steps add `0.1`, which is lost). A physics tick that goes over 16.7 ms makes Godot run up to 8 catch-up physics ticks in the next frame (`max_physics_steps_per_frame`, default 8, not set in `project.godot`), each of which runs every brain's planning again. That spiral is how one frame got 366 ms of planner time.

## Evidence 1: the owner's own logs (all 18 perf logs on the machine)

Logs live in `%APPDATA%\Godot\app_userdata\wizard-game\perf_logs` (and `match_logs` beside them). Read with `uv run --isolated --with zstandard python -I tools/read_perf.py [FILE]` (see `27_performance_tracking.md`). The parts are **exclusive** times (`PerfTimer` subtracts nested parts), so `planner` is the planner alone.

Per world (fps counted against the world clock `t`; "AI ms/frame" is the sum of all brain parts per frame):

| log | world | biome | fps | frames over 33 ms | AI ms/frame | planner ms/frame |
|---|---|---|---|---|---|---|
| 2026-12-04T11-27-42 | w1 | graveyard | 52.7 | 9.0% | 5.52 | 0.32 |
| 2026-12-04T11-28-39 | w1 | jungle | 53.7 | 7.5% | 6.64 | 1.23 |
| 2026-12-04T12-21-31 | w1 | jungle | 22.5 | 28.7% | 74.74 | 27.12 |
| 2026-12-04T13-24-13 | w1 | jungle | 31.5 | 19.2% | 32.05 | 10.47 |
| 2026-12-04T13-24-13 | w2 | graveyard | 59.3 | 2.1% | 1.52 | 0.03 |
| 2026-12-04T13-24-13 | **w3** | **jungle** | **59.9** | 0.9% | 0.77 | 0.22 |
| 2026-12-04T13-24-13 | w4 | mountains | 60.0 | 0.6% | 0.31 | 0.00 |
| 2026-12-04T13-34-13 | w1 | jungle | 51.0 | 8.3% | 6.72 | 1.04 |
| 2026-12-04T13-34-13 | w2 | portals | 57.4 | 3.9% | 2.63 | 0.13 |
| 2026-12-04T13-34-13 | w3 | graveyard | 59.9 | 1.5% | 0.70 | 0.01 |
| 2026-12-04T13-34-13 | w4 | sky | 59.8 | 1.6% | 0.96 | 0.00 |
| 2026-12-04T13-44-13 | w2 | mountains | 59.7 | 1.2% | 1.37 | 0.10 |
| 2026-12-04T13-44-13 | w3 | graveyard | 59.7 | 3.9% | 1.16 | 0.06 |
| 2026-12-04T13-44-13 | **w4** | **jungle** | **59.8** | 2.9% | 1.32 | 0.08 |
| 2026-12-04T15-26-44 | w1 | jungle | 13.9 (t 30-60) | | 169 (t 30-60) | 62.5 |
| 2026-12-04T15-28-46 | w1 | ashlands | 54.7 | | 5.4 | 0.15 |
| 2026-12-05T12-30-39 | w1 | jungle | 41.8 | 14.9% | ~9-14 | 2.81 |
| 2026-12-05T12-30-39 | w2 | graveyard | 59.2 | 2.3% | ~2.5 | 0.24 |
| 2026-12-05T12-30-39 | w3 | portals | 59.8 | 1.5% | | |
| 2026-12-05T12-30-39 | w4 | mountains | 59.8 | 1.1% | | 0.04 |

What the table shows:
- Every bad world is a **world 1**. The jungle as world 3 or 4 (2 to 3 wizards left) ran at 60 fps.
- Inside one world the cost falls as wizards die: `2026-12-04T13-24-13_w1` jungle ran at 12 fps with 8 wizards (t 30-90, AI 129-133 ms/frame), 16 fps at 5.8 wizards, 54-60 fps at 4-5 wizards (AI 3-6 ms).
- 8 wizards in another world is fine: ashlands world 1 with 8 wizards was 54 fps with 5 ms of AI. So it is **the jungle times many wizards**.
- The 2026-12-04 runs were on older code and far worse (brains 85-107 ms/frame). Today's run, on current code, is milder but the same shape.

Today's jungle (`perf_2026-12-05T12-30-39_w1`), every 30 s:

| t | wizards | frames over 33 ms | AI parts ms/frame | biggest parts |
|---|---|---|---|---|
| 0 | 8.0 | 2.7% | 3.2 | planner 0.7, brains 0.6, route_walk 0.4 |
| 30 | 7.8 | 17.4% | 10.5 | planner 2.2, brains 1.8, route_walk 1.6, goals_pages 0.9 |
| 60 | 7.0 | 23.4% | 13.7 | planner 3.1, brains 2.1, route_walk 2.0, goals_pages 1.3 |
| 90 | 7.0 | 20.1% | 12.2 | planner 3.8, route_walk 1.8, brains 1.6 |
| 120 | 6.3 | **72.7%** | **35.5** | planner 14.9, route_walk 8.8, brains 2.9, goals_pages 2.5 |
| 150 | 5.3 | 10.5% | 8.8 | planner 3.2, route_walk 1.3 |
| 180 | 5.0 | 17.1% | 6.3 | brains 2.0, places_harm 1.3 |

The graveyard after it (5 down to 3 wizards) stayed at 1.8-3.8 ms and 1.5-3.2% over 33 ms.

Average cost per frame, today, by part (ms):

| part | jungle w1 | graveyard w2 | mountains w4 |
|---|---|---|---|
| planner | **2.81** | 0.24 | 0.04 |
| route_walk | **1.57** | 0.21 | 0.04 |
| brains (own time) | 1.25 | 0.70 | 0.17 |
| goals_pages | **0.80** | 0.02 | 0.02 |
| scenery | 0.52 | 0.25 | 0.13 |
| places_route_go | 0.43 | 0.18 | 0.04 |
| explore_path | 0.31 | 0.01 | 0.01 |

Today's jungle had **1,924 frames over 25 ms that added up to 100 s of its 213 s**. Summed over those hitch frames: planner 17.95 s, route_walk 9.16 s, goals_pages 6.76 s, brains 6.30 s, explore_path 2.37 s, places_harm 2.12 s, places_route_go 2.03 s, places_spell_way 1.44 s, move_on 1.42 s, scenery 1.35 s.

Worst hitches today (all jungle w1):

| t | gap ms | planner ms | next parts |
|---|---|---|---|
| 12.98 | 425.6 | **366.1** | route_walk 9.3, brains 7.0, goals_pages 4.5 |
| 12.71 | 250.4 | 226.9 | route_walk 3.4 |
| 150.70 | 210.8 | 50.8 | explore_path 49.4, route_walk 22.4, goals_pages 14.5 |
| 147.41 | 210.0 | 37.7 | route_walk 24.7, explore_path 18.0, goals_pages 10.9, explore_harm 10.0 |
| 12.85 | 192.6 | 84.0 | route_walk 8.3 |

The jungle world of today was seed **15058962** (first record of `match_2026-12-05T12-30-39_w1`). It has 6 world-made Mudslide pits and 6 Bramble patches (12 `lasting` objects) as permanent hazards.

**Log quirks found on the way:** the `process_ms` and `physics_ms` fields (Godot's `TIME_PROCESS` / `TIME_PHYSICS_PROCESS` monitors) are not trustworthy as written: some hitch records show `process_ms` 5148, some perf records show physics 0.04 ms in a heavy frame, and physics_ms of 20-27 ms in a graveyard running at 59 fps. Trust the `gap_*` fields and the `parts`. The perf logs do not record how many physics ticks ran in a frame, so the catch-up spiral is inferred, not measured (adding `Engine.get_physics_frames()` deltas per frame to `PerfRecorder` would measure it). `tools/read_perf.py` sorts hitches by a `gap` key and the records use `gap_ms`; its "hitch" list order and numbers looked right, but check this. Perf records' `parts` values are `[total, max]` lists; hitch records' are plain numbers.

## Evidence 2: a headless A/B on the same seed

`tests/tools/perf.tscn` runs a real world with the AI awake (the player walks right). Same seed, 40 s, 8 wizards, the first world forced with `biome=`:

```
GODOT="/c/Users/Jordan Polun/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
"$GODOT" --headless --path . tests/tools/perf.tscn -- seed=15058962 seconds=40                  # jungle
"$GODOT" --headless --path . tests/tools/perf.tscn -- seed=15058962 biome=graveyard seconds=40
"$GODOT" --headless --path . tests/tools/perf.tscn -- seed=15058962 biome=mountains seconds=40
"$GODOT" --headless --path . tests/tools/perf.tscn -- seed=15058962 biome=ashlands seconds=40
```

With temporary timers in `MovePlan` (removed; the patch script is described under "How to probe again"), totals over 40 s:

| | jungle | graveyard | mountains | ashlands |
|---|---|---|---|---|
| plans begun (`MovePlan.new` with spells) | 59 | 57 | 23 | 76 |
| `work()` calls | 1,852 | 311 | 239 | 594 |
| total planner work (effort units) | **123,087** | 19,317 | 15,198 | 37,034 |
| total planner time | **2,606-2,759 ms** | 486-499 ms | 397 ms | 906 ms |
| longest single `work()` call | 12-22 ms | 10-15 ms | 4.2 ms | 5.3 ms |
| edge jobs and flights queued (`_todo` items run) | **10,864** | 205 | 688 | |
| places looked out from, on the ground | 2,641 | 1,100 | 652 | |
| places looked out from, **in the air** | **2,413** | 0 | | |
| flights simulated (`_fly_now`, untimed path) | **981** | 12 | 119 | |
| flights simulated tick by tick (driven, lifted, jets) | 186 | 135 | 394 | |
| places counted "near a peril" (`_near_peril`) | 72% | 0% | 0% | |

The same number of plans, each doing about 6x the work. Split by kind of plan (jungle run j5):
- plans with spells that ran out of places: 54, 3,538 places, **113,943 effort**; graveyard: 53, 731 places, 19,317 effort.
- walking-only sub-plans (`_walk`) that ran out: 14, 968 places, 10,856 effort (graveyard: none). Minor.
- plans that reached the goal: 47 (213 places) against 61 (369).
- the walk was short enough to cap the spell search at `SHORTCUT_PLACES` (60) in 42 of 58 jungle plans; 2 had a walk that hurts; 14 had no way on foot.

So the jungle's extra cost is in the **spell plans' flights and mid-air places**: each place in the air (`_from_air`) queues 3 drop flights (`hang-1/0/1`), each simulated up to `FLY_MOST` (7 s). Not yet pinned down: **which spells** the jungle's AI wizards held that make so many air places (`_carry_on` emits air places at `move_plan.gd` line ~801; see `_emit`). Worth logging the spell names in `_carries`/`_launches` per plan in the jungle against the graveyard. The pages a world deals differ by biome (`Pages`), so the movement spells the AI holds in world 1 differ too.

Headless frame times do **not** separate the jungle from the graveyard (frames over 33 ms: 39-52 against 76-79; worst 67-135 ms against 82-137 ms): the window, rendering and the tick spiral are what make the owner's jungle bad. Use the planner totals, not headless frame times, as the measure.

## Evidence 3: the effort unit is mispriced (and an int bug)

`MovePlan.work(budget)` counts "effort" so the game is the same on any machine. Its comment says "about 20 is a millisecond's"; measured overall it is about **40-47 units per ms** headless on this machine, so the budget is roughly honest for places and edges. But:

- **Flights:** `_fly_now` adds `2` per flight, then `(body.time - clock) / MoveBody.STEP * FLIGHT_STEP_EFFORT` per loop step (`FLIGHT_STEP_EFFORT := 0.1`). `var effort := 0` (line 80) is an **int**. Verified in Godot 4.7.2 with a scratch script: 50 times `effort += 0.1` leaves `effort` at **0**, and `+= 2.1` adds 2. So each one-step tick (the `body.tick(dir)` branch for driven, lifted or jetted bodies) is charged nothing, and the `body.fly()` branch loses its fraction. Measured: untimed-path flights were charged **8.1 units/ms** in the jungle (1.7 in the graveyard) against ~45 for everything else; the summed step charge that was lost was 6,552 units in 40 s in the jungle. **One flight took 18.9 ms** while charged ~2-3 units.
- `tests/tools/plan_cost.tscn` (plans alone, fixed movers, no perils) reports "the longest slice of those asked for 20 units of work": 4.8 ms jungle, 3.0 graveyard, 4.4 mountains, 3.2 castle, so a 20-unit slice can be 5x the comment's 1 ms in any biome. Alone, plan sizes were not jungle-specific (median 42 ms jungle, 31 graveyard, 43 mountains, 216 castle): the jungle's extra comes from what a real match feeds the planner (the spells held, the perils, `knows`).
- Also uncharged, but small in measurements: `PlanPerils.on` cache misses (jungle 97-206 ms per 40 s, one miss up to 5 ms; graveyard 2 ms), `_ground_seen` (`planner_ground`, small), `_worst_peril` (calls `peril_at` on every peril).

## Evidence 4: the budget is per wizard, and the tick spiral

- `MoveDo.tick_thought` (from `wizard_brain.gd` line ~193) runs `plan.work(THOUGHT)` once a physics tick per AI wizard; `MoveDo.get_out` (from `brain_travel.gd` line ~194) can run another `work(THOUGHT)` for a way out of harm in the same tick. No call of `work()` in `scripts/` is unbudgeted (`grep "\.work("`). So one tick's planning is up to (thinking wizards) x (1 or 2) x 60 units, with no world-wide cap.
- Godot's `physics/common/max_physics_steps_per_frame` is the default 8 (`project.godot` does not set it). After a frame over 16.7 ms the next frame runs extra physics ticks, each running every brain again.
- Reconstruction of the 366 ms planner frame at t 12.98 (inferred): 7 brains x ~7.5 ms (60 units at the flights' 8 units/ms) is ~52 ms a tick; about 7 ticks makes 366 ms. Consistent with the catch-up limit; not measured.

## Ruled out (each tested)

- **"Near a peril" widening.** `_from_ground` thinks of every spell from any place within `NEAR_PERIL` columns of a peril (jungle floors are covered in thorns and mud: 72% of places). Forcing `near := false` cut the jungle's edge jobs (10,864 to 2,876) but ground places rose (2,641 to 7,925) and total work stayed **116,177** units. Not the cause.
- **The walk failing to cap the search** (`SHORTCUT_PLACES`): 42 of 58 jungle plans were capped. Not the cause.
- **Walking-only searches that find no way** (exhaustive A* over the forest): 14 of them, 11k units. Minor.
- **Mudslide and Bramble `peril_at`:** cheap per call (`scripts/spells/mudslide.gd`: a rect test and a lerp).
- **Scenery, liquids, portals, terrain:** under 1 ms/frame in every log.

## Not yet explained

- Which spells make the jungle's air places and flights (see Evidence 2).
- `route_walk` (1.57 ms/frame in the jungle against 0.21) and `goals_pages` (0.80 against 0.02) are also jungle-heavy and are **not** planner time. `route_walk` wraps `BrainTravel._follow_route` (`brain_travel.gd` line ~160): `brain.route.steer`, `_harm_to_go`, `_harm_ahead`, `_lands_in_harm`, `_harmed_here`, `_take_another_way`, `brain.go.thinking()`. Jungle floors are full of harm (thorns, mud), so these harm checks run often. `goals_pages` wraps `BrainGoals._pages` (`brain_goals.gd` line ~101). `explore_path` (`brain.travel.known_path`, a path search per explore candidate) spiked to 49 ms in one frame at t 150.7. These should be profiled the same way once the planner is fixed.

## Proposed fix (items 1 and 2 done 2026-12-05; item 3 waits for the owner)

1. **Charge flights properly:** make `effort` a float (`var effort := 0.0`) and check every place that reads it (`work`'s `until`, `_walk.effort`, `plan_cost.gd`, any log). One line, a real bug. Then recheck how many units a millisecond is and correct the comment on `work` (it says 20; about 40-47 measured, flights aside).
2. **One planning budget for the world, not per wizard:** each physics tick, hand one shared budget to the thinking AI wizards in a fixed rotation (deterministic order, e.g. by seat), instead of `THOUGHT` each. Counted, not timed, so a match still repeats. This is the standard pattern: Recast/Detour's path queue shares one iteration limit per update across all agents (https://github.com/recastnavigation/recastnavigation/blob/main/DetourCrowd/Source/DetourPathQueue.cpp, `dtPathQueue::update(maxIters)`). Include `get_out`'s work in the same budget. Effect: in a crowded jungle each wizard finishes plans more slowly (more hesitation in world 1); the owner accepted slight shifts for this in `26_notes_plan.md` item 8.
3. **Optional, owner's call:** lower `max_physics_steps_per_frame` (https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-property-physics-common-max-physics-steps-per-frame) so under load the game slows a little instead of freezing. Changes the feel of the whole game and may matter for network play (`11_network_play.md`); ask first.

Estimate given to the owner: about 30 min to build 1 and 2, about 1.5 h to prove.

### Proof for the fix
- The headless A/B above on seed 15058962 (jungle, graveyard): the planner's worst single tick, and the worst frame, before and after. Target from item 8: physics under 16 ms on average, worst frame under 33 ms with the AI awake.
- A windowed run of the jungle (`--audio-driver Dummy`, AI awake, `track=1` attaches `PerfRecorder`) and `read_perf.py` on it.
- `python tools/run_checks.py --twice` on the brain checks (determinism), `python tools/test.py`.
- `tools/ai_trial.py` before and after (read its header) to show play is no worse.
- Ask the owner to play a match whose first world is the jungle and press L when it stutters.

## How to probe again

The investigation patched `scripts/brain/move_plan.gd` with a Python script (then restored the file from a copy). To repeat it:
- Add a static dictionary of `[count, total usec, max usec, effort]` per name, and a static `probe_report()` that returns and clears it; print it once a second from `tests/tools/perf.gd`'s `_report()`.
- Time: each `work()` call (top level only; `_walk.work` nests), each `_todo` item, each `_from_ground` / `_from_air`, each `_fly_now` (and which branch: `drive`/`lifts`/`jets` non-empty means ticked), each `PlanPerils.on` cache miss; record `_near_peril` results, plans begun, and how each plan ends (goal reached, places cap, heap empty; spells or walk-only).
- Also record the effort a flight *should* be charged (`(end time - begin time) / MoveBody.STEP * FLIGHT_STEP_EFFORT`) beside what it was charged.
- Back up both files first and restore them by copy; never `git checkout`.
- The scratch scripts used are in the session scratchpad (`instrument.py`, `sumprobe.py`) and may be gone; the description above is enough to rewrite them.

Useful tools that already exist: `tools/read_perf.py`, `tools/perf_chart.py`, `tools/log_reader.py` (`read(path)` is a generator), `tests/tools/perf.tscn` (options `seed=`, `biome=`, `seconds=`, `mode=noai,...`, `track=1`), `tests/tools/plan_cost.tscn` (`seed=`, `biome=`, `plans=`, `spells=`, `show=1`).
