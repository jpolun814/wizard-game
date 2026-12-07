# 17. Redesign plan: the four big files

The game was grown one request at a time, and four files carry most of the weight of that. The owner asked (2026-11-13) for them to be restructured as if they had been planned
whole, with no change in behaviour. This chapter says what is wrong with each, the shape to aim for, and the order to work in. It is a plan, not a record: when a step is done, strike it
out here and say what changed in `02_codebase_map.md`.

## State of play (end of 2026-11-13)

Done, each with the quick set green and the full set showing only the known failures (`16_open_work.md`); the state is as of 2026-11-13 evening:

| File | Was | Now | What moved |
|---|---|---|---|
| `wizard_brain.gd` | 2,866 | about 640 | `BrainStrokes`, `BrainHand`, `BrainChant`, `BrainDanger`, `BrainSight`, `BrainMoves`, `BrainGates`, `BrainExplore`, `BrainMend`, `BrainCombat` and `BrainTravel` (with the choosing of a goal); `think` and `_travel` read as steps; `_cross` is one function per way over; `SkyBrain` shares the senses and the lists |
| `world.gd` | 1,775 | about 650 | `WorldCreatures`, `WorldScenery` (one function per biome), `WorldPages`, `WorldGates`, `WorldSeats`, `MatchEnd`, `WorldStages`; one black-cover helper in `Arena` |
| `wizard.gd` | 1,432 | about 1,130 | `WildShape` (`wizard.bear`), `Pen` (`wizard.pen`), `Lungs` (`wizard.lungs`), `Pad` (`wizard.pad`), `VineHold` (`wizard.vine`) and `BarrierBubble`; `_physics_process` is steps over `_tick_timers`, `_fall`, `_steer`, `_shoved`, `_move_on`. The timed conditions were already `StatusEffects` timers |
| `caster.gd` | 1,218 | about 260 | input, drawing and casting only. The reading of a stroke is `StrokeReader` (`reader`: `read`, `settle`) giving a `StrokeReading`, over `StrokeShapes` (the detectors) and `StrokeMeasure` (the measures), all static and pure |
| `arena.gd` | 1,349 | about 500 | `SpellSpawner` (four recipe tables), `Rituals`, `Casting`, `InsightTip` |
| `mob.gd` | | about 790 | `Stomp` |
| long functions | | none over 60 lines but 20 | `WorldBuilder.build`, `_profile` and `GateBuilder.make_gate`, `SurfaceGen.build`, `World._begin_encounter`, `Pages.plan` and `WorldGraph._lock` are steps over small functions; what is left are tables (`preview_points`, `recognizer_templates`) and drawing code |
| inner classes | | none | each is a file of its own (`CaveDraw`, `RockFace`, `BlankPage`, `MatchTrace`, `Menu*`, `BookArt`, `MouseIcon`, `KeyCap`, `StrokePreview`) |
| `scripts/` | 150 loose files | folders | `core`, `wizard`, `brain`, `arena`, `creatures`, `scenery`, `terrain`, `screens`, `ui`, `fx` beside `gesture`, `spells`, `world`, `hud` (see `02_codebase_map.md`) |

**Not done, and why.**

- **The brain's pieces are cut but not yet independent.** They reach each other through `brain.` (`brain.goal`, `brain.skip`, `brain.route`, `brain.react` and the like are public fields on the brain, which `BrainTravel`, `BrainExplore` and `BrainGates` all write).
  The next step would be a small shared object for the goal and what is given up, not another class. `BrainTravel` also holds the choosing of a goal; that could be its own `BrainGoals`.
- **The manoeuvres** (`BrainMoves.leap`, `wade`, `lift`) are still dictionaries, not classes with `tick` and `done`.
- **Gate crossing by kind is unverified:** `cross_check` needs a seed that has the kind (`NOTE seed N has no flood gate` is printed otherwise); the seeds in its header no longer have them, and seed 13 (the only flood found among seeds 1 to 35) fails the same way before and after the work.
- **`SkyBrain`** still has its own `think`, `_journey` and `_choose_where`, which are the sky's own business (flying, no ground).
- **Movement modes in `Wizard`** (walking, swimming, flying, wild) are still branches in `_fall` and `_steer`.
- **The caster's detector table.** `StrokeReader._read_shapes` claims in an order that is the order the detectors rule each other out; each detector is now asked once, up front (`_detect`). It could become a table only if each row said what it rules out.

**Watch the AI by eye before going further** (`tests/tools/arena_sim.tscn -- seed=7 seconds=300 watch=1`, in a window). The checks prove the brain still casts, crosses and fights; only the owner can say it still looks like a person.

## What is already done

- Dead code, unused flags, old mobs, the learned AI, finished plans and stale comments are out (commits `a411d0b` to `3a86064`).
- `Arena` has a `class_name`, and `SpellSpawner` (`scripts/spells/spell_spawner.gd`) holds what each spell makes. `arena.gd` went from 1,349 to 836 lines. This is the pattern to repeat:
  a `RefCounted` class that is given its owner, keeps one job, and is reached through a public field (`arena.spawner`). The compiler finds every missed reference, so a step is quick to check.

- The brain's pieces are out (2026-11-13), and `wizard_brain.gd` went from 2,866 to about 640 lines; see the table above. Each piece keeps the state only it writes; what several write (`goal`, `skip`, `route`, `react`, `settle`) is a public field of the brain.

- `World`: `WorldCreatures`, `WorldScenery`, `WorldPages`, `WorldGates`, `WorldSeats` (placing the wizards, brains, the roster, books of the fallen), `MatchEnd` and `WorldStages` are out (2026-11-13), and `_raise_biome_life` is one function per biome. `world.gd` is now about 650 lines (from 1,775). The match's `@rpc` methods must stay on the `World` node (an RPC needs a node), as small stubs that call the piece.

- `Caster._end` is now four steps (2026-11-13): it reads the stroke, `_read_special` finds the shapes the recognizer cannot tell apart, `_settle` decides the flicks, crosses and flames, and `_resolve` casts or misfires. The detector chain is still an if/elif list inside `_read_special`; the table the plan asks for (a detector as an entry) is not done.
- `Wizard._physics_process` is now a few lines over `_tick_timers`, `_fall`, `_steer`, `_shoved` and `_move_on`, with `_walking_speed()` for the speed factors. The status list (`WizardStatus`) and movement modes are not done: the timers are public fields that spells, the brain and the tests read directly, so each would have to be moved with its readers.

## Ground rules for every step

- **Behaviour does not change.** A refactor that fixes a bug or adds a feature is two changes: make them apart.
- **One move at a time, then `python tools/run_checks.py`** (the quick set, 56 checks, about 100 seconds). Run the `--full` set after a whole file is done. Known failures are in
  `16_open_work.md`; a new one is a regression.
- **Public names, not reaching.** When a moved piece needs something from its owner, make that a public method of the owner (as `Arena.landing` and `Arena.ground_below` now are). Do
  not read another class's `_underscore` members.
- **State goes with the code that changes it.** A field moves with the functions that write it. If two pieces both write a field, it belongs in a third place that both are given.
- **Tests that reach into private members are tests to fix**, not reasons to keep a member private (the stalagmite and ridge checks did this).
- Python edit scripts go in the scratchpad; a regex that moves code must keep each file's line endings (some files are stored with CRLF: `git ls-files --eol`).

## `scripts/brain/wizard_brain.gd` (2,866 lines, 138 functions, 93 variables, 103 constants)

**What is wrong.** One class holds every part of the AI's mind. Its own header says it works in four layers, but the code does not: the layers are not separate, and 354 lines
read `wizard.` directly. The big functions are the ones that grew a branch for every new situation: `_travel` (159 lines), `think` (158), `_attack_stroke` (99, a branch per
spell), `_cross` (98, a branch per kind of gate), `_choose_goal` (79). The constants of a dozen unrelated skills share one list at the top, and the variables of each skill
(`_typing`, `_camped`, `_settle`, the explore squares, the shot trackers) sit together with the rest. The functions call each other in every direction, so they cannot be moved to
other files unchanged: GDScript has no partial classes, and a base class cannot call a method that only a subclass has.

**The shape to aim for.** A small `WizardBrain` that owns the frame loop and the goal, and a handful of skills, each a `RefCounted` that is given the brain and keeps its own state:

| Skill | Takes from the current file |
|---|---|
| `BrainSight` | `_look_about`, `_note_sights`, `_notice_decoys`, `_nearest_foe`, `_seen_feet`, `_seen_center`, the shot trackers (`_incoming_shot`, `_track_shots`, `_watchers`), `_sight_is_limited` |
| `BrainExplore` (done in part: `brain.explore`, squares and where to look) | `_choose_goal`, `_choose_explore`, `_square_of`, `_through_known`, the page and portal goals, `_watch_progress`, `_stuck_on_goal` |
| `BrainTravel` (done: `brain.travel`, with the goal choosing) | `_travel`, `_path`, `_raw_path`, `_way*`, `_swim*`, `BrainMoves` (done) holds `_wading`, `_leaping`, `_lifting`, `_climb_oak`, the route and nav calls |
| `BrainGates` (done: `brain.gates`) | `_cross`, `_choose_gate`, `_work_gate`, `_clear_gate`, `_gate_stroke`, `_crossing_ahead`, `_toll_between` |
| `BrainCombat` (done: `brain.combat`) | `_attack`, `_assailed`, `_choose_defence`, `_choose_repel`, `_footwork`, `_safe_side`, the danger tests (`_lethal_at`, `_in_shoal`, `_scorched`, `_volcano_near`) |
| `BrainHand` | every stroke and its hand: `_attack_stroke`, `_surf_stroke`, `_breath_stroke`, `_push_stroke`, `_bridge_stroke`, `_tend_stroke`, `_begin_cast`, `_handed`, `_shaken`, `_drag_ok`, `_densify` and the line helpers |
| `BrainMend` (done: `brain.mend`) | `_mend`, `_tend`, the chant typing (`_type_then_say`, `_open_chant`, `_break_typing`), the bonfire |

- `_attack_stroke` and `_cross` should stop being branches on a spell's name or a gate's kind: a spell (or a gate) knows how the AI casts it, in a table or on its own `Spell`
  resource, as `CLAUDE.md` section 9 already asks for the effects.
- The constants go with the skill that uses them. The magic numbers that are really a person's limits stay in `data/ai/human_limits.json`.
- `SkyBrain` (the same job in the sky) should use the same skills where they apply (sight, hand, mend) and not a second copy.
- Do the pure, state-free helpers first (the line and offset helpers, `_drift_table`, `_quickest_stroke`, `_densify`): they move as `static` functions and need no new fields.
- The safety net is wide: `brain_spells_check`, `brains_start_check`, `route_check`, `cross_check`, `gate_check`, `tutorial_ai_check` (fails already), `arena_sim`, and the sims in
  `CLAUDE.md` section 12. After the brain is touched, run all of them, and watch a sim by eye: the owner judges the AI by what looks like a person.

## `scripts/arena/world.gd` (1,775 lines, 93 functions, 44 variables)

**What is wrong.** A `World` is a match's world, and the file does the work of seven things: it builds the map and the backdrop, dresses the biome (landmarks, graves, trees, the gale,
sky and sea), raises the creatures that roam (the dead, the knights, the giant) and shares them over the network, seats the wizards and gives them brains, runs the collapse into the
next world, keeps the gates and what crosses them, and ends the match (stats, the win screen, the epilogue). The fields tie them together: `_gale`, `_squall`, `_sea` and `_timed` are
set by the dressing and read by the frame loop; `_dead` and `_dead_sent` belong to the roaming creatures; `_seats` and `_markers` belong to the wizards. The biome dressing is one
135-line function (`_raise_biome_life`) with a branch per biome, and `_begin_encounter` (103) and `_build_map` (73) are long for the same reason.

**The shape to aim for.** `World` keeps the frame loop and the order of the match. Each of these is a class the world is given:

| Piece | What it holds |
|---|---|
| `WorldScenery` | `_lay_landmarks`, `_plant_graves`, `_grow_trees`, `_raise_the_gale`, `_raise_biome_life`, `_lay_sea`, `_raise_clouds`, `_wash_out_the_color`, thorns and gas; and the fields it sets (the gale, the squall, the sea, the timed nodes). One function per biome, chosen by a table, not one function with a branch each. |
| `WorldCreatures` | the dead, the knights, the giant, the roamers, and `_share_the_dead` (the host's sharing); with the constants `DEAD_*`, `KNIGHT_*`, `GIANT_*` |
| `WorldSeats` (done: `world.seat_work`) | `_spawn_wizards`, `_places`, `_stand_at`, `_new_brain`, the roster, `_watch_falls`, spectating |
| `WorldStages` | `_begin_collapse`, `_collapse`, `go_to_stage`, `go_to_biome`, `_build_nav`, `_on_ground_dug` |
| `WorldGates` | `_watch_gates`, `_name_gates`, `closed_gates`, `crossings`, `gate_target`, `gate_kinds`, `open_gates`, `go_to_gate` |
| `WorldPages` | `_lay_pages`, `_lay_sky_pages`, `_lay_clusters`, `_cluster_spots`, `_drop_pages`, `_tell_pages_left` |
| `MatchEnd` | `_on_player_died`, `_record_match`, the stats screens, `_end_with_epilogue`, `_back_to_room`, `debug_win` and `debug_lose` |

- `WorldBuilder` (tiles) and `WorldGraph` (the plan) already exist and stay as they are.
- Several of these will want a small shared object for what they all read (the graph, the seed, the biome, the tile size). Make it one `WorldContext` rather than passing the world.
- The tests reach into `world._squall`, `world._seats` and a few more: give them public names when the piece moves.
- The safety net: `flow_check`, `collapse_check`, `cluster_check`, `brains_start_check`, `ocean_world_check`, `sky_world_check`, `test_stages`, `test_world` (fails on seeds 7, 15, 23 already),
  `eruption_check`, the showcase `life` scenario with a seed for each biome, `net_match_check`, and `dedicated_check`.

## `scripts/wizard/wizard.gd` (1,432 lines, 100 functions, 109 variables, 65 constants)

**What is wrong.** The body, every status that can happen to it, every way it moves, and the way it looks are in one class. The statuses are each a few fields, a timer and a branch in
`_physics_process` (127 lines): freeze, shield, obsidian, wild shape, sneak, surf, rocket, haste, adrenaline, daze, rage, silence, blind, the breath and drowning. The ways of moving
(walk, swim, fly, climb) are branches in the same function. Painting (`_animate`, `_dress`, `_draw`, the overlays) is mixed in with it. The header still says "the player's and the
three others'", which was true once.

**The shape to aim for.**

- **`WizardStatus`:** the timed effects, each one a small object with `tick`, `blocks_cast`, `speed_factor`, `damage_factor` and `ends`, held in one list, instead of one field and one `if` per effect. A new effect becomes one class, which
  is what `CLAUDE.md` section 9 asks of spells.
- **Movement modes:** walking, swimming, flying and climbing as separate small pieces chosen each frame, so `_physics_process` is a few lines that pick one.
- **`WizardLook`** (it exists for the figure) takes the animation and the overlays.
- `take_damage`, stamina and the wounds stay in `Wizard`: they are the body.
- The network sharing (`share`, `_tell_others`, `_follow`) is a separate concern too; see `11_network_play.md` before moving it.
- The safety net: `parity_check`, `limits_check`, `puppet_swing_check`, `likeness_check`, `lab_revive_check`, `dark_check`, every spell check (statuses are spell effects), `ocean_world_check`,
  `sky_world_check`, and the network checks.

## `scripts/gesture/caster.gd` (1,218 lines, 62 functions)

**What is wrong.** One function, `_end` (224 lines), turns a finished stroke into a spell: it tries each detector, applies the special cases (the flame that is read again without
flames, the Firewall's up-and-out, the sizes and costs, the targeting types), and hands the result on. Every spell that needed a special read added a branch to it.

**The shape to aim for.** `_end` as a short list of steps (read the stroke, resolve the spell, measure it, pay, hand it on), with each special read as an entry in the detector table
(`scripts/gesture/`) rather than a branch. The gesture code must stay free of the spells and of autoloads (it loads under `-s`; `CLAUDE.md` section 9). The safety net is `test_gestures` (784
checks), `pieces_check`, `ritual_check`, `group_*_check` and the brain's stroke checks.

## Order

1. The brain's pure helpers, then its skills one at a time, `BrainHand` first (most self-contained), `BrainTravel` and `BrainGates` last (most tangled).
2. `World`: `WorldScenery` and `WorldCreatures` first (the dressing and the dead share the most fields, so decide who owns them), `MatchEnd` and `WorldGates` next, the rest after.
3. `Wizard`: the status list first; movement modes after.
4. `Caster._end`.

After each file: update the map in `02_codebase_map.md`, the line counts above, and `CLAUDE.md` where it names a function that moved.

## Smaller things seen on the way (not part of the redesign)

- `scripts/wizard/wizard.gd`'s header says "the three others'": there are seven others in a match.
- `wizard_brain.gd`'s `_begin_cast` warns about a stroke with a point that is not a number; it is defensive code for a fault in the gesture code. Find the fault, then remove the guard.
- `intro.gd` is 762 lines for a cut-scene, and `library_screen.gd`, `menu.gd` and `stats_screen.gd` build their screens in code in long functions. They have not been looked at for structure.

---

# The AI's decisions: one picture, one scoring (plan, 2026-11-30; APPROVED by the owner the same day; BUILT in one rewrite, see the section after it and chapter 25)

**Owner, 2026-11-30:** every source of information (and more as they are found) is considered for every single decision. This takes up the utility AI parked on
2026-11-28. Standard methods: utility AI (https://en.wikipedia.org/wiki/Utility_system ; considerations,
https://www.oreilly.com/library/view/game-ai-pro/9781351647748/xhtml/25_Chapter13.xhtml ), one shared store every decision reads
(https://en.wikipedia.org/wiki/Blackboard_system , cited from knowledge), influence maps for where it is safe to be
(https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter30_Modular_Tactical_Influence_Maps.pdf ).

## The shape

1. **The picture** (`BrainPicture`): everything known and inferred, refreshed in one place: self, each rival (seen, guessed, with how sure), the world, what stands in it,
   what is coming. Only through `Eyes`, `BrainSight`, `BrainProfile` (ch. 18). The sources are the tables of chapter 23, sections 27 and 27a, which stay open to more.
2. **The options**: everything it could do now (each spell and where, each chant, each dodge, stand, each way to walk or fly, each place to make for, punch, nothing).
3. **One score** in one unit (points of maximum stamina): what it is expected to gain and avoid losing over the next few seconds, less what it uses up (stamina, time
   standing or exposed). Every option is scored from the same picture by the same outcome model: harm done, harm taken, stamina after, position after, what is gained.
4. **The best is taken.** An input is added once, to the picture or the outcome model, and so reaches every decision it bears on.

"Considered for every decision" means: every decision reads the whole picture, and a source counts wherever it changes an outcome. A check will fail when a decision reads
the world behind the picture's back, or when a source in the picture is read by nothing.

## Every decision as it is now, and what replaces its hand-set parts

| Decision (where) | Hand-set now | Replaced by |
|---|---|---|
| Which attack (`AttackValue.weigh`) | score powers (`scarcity`, `sharp`), x0.25/0.6 blood, x0.2 own already there, style x1.4, shield x0.3/1.8, close-range x0.4/1.4, recovering x2, dear x1.8/0.5, repeat x0.25 | the outcome model (chance to land, answer, own position after); stamina price |
| Worth figures (`attack_value.gd` top) | their rate 9/s, lava 90, spill 40, thorns 24, cut short 20, bear 40, jolted 4, room 12, caster splash 0.5 | harm and time worked out from the picture; any that cannot be are listed to the owner |
| Cast on itself (`HelpValue`) | light 25, haste 15, ambush 30, find 25, covered 0.35, walled 0.6, kept 0.6, snail 150, small blows 0.3, heavy 30, horizon 8 | the same outcome model: what changes over the horizon with and without it |
| Stamina (`StaminaPrice`) | cycle 1.5 s, typical blow; sees two sources partly | every need and source (ch. 23 s. 27) |
| Answering a shot (`choose_defence`) | jump 1/2, turn 0.6+1.6 skill, shield 0.5/1.2, carry 0.7, picked at random | harm avoided and position after, each way |
| Answering a stroke, a stone, fire (`_react`, `answer_stroke`) | fixed order; always step out | options like any other |
| A rival too close (`choose_repel`) | `TOO_CLOSE` 95, lifted x1.7, slowed 3 s | already near worth; joins the one list |
| Escape from harm (`safe_side`, `blink` in `on_hurt`) | 40% maximum, coin toss | safety of places (influence map) |
| Footwork (`BrainCombat.footwork`) | NEAR 190 / FAR 330 with style, aggression, caution shifts; random strafe and hop; stand under roof against three named spells | score of standing or being at each nearby place |
| Fight or leave (`_feel_strength`, `caution`, crowded) | BOLD 0.62, TIMID 0.3, careful 0.5, wounded 1/3, waits, three-in-one-place | value of fighting on against value of going, from both strengths |
| Chase, flee, run past (`chase`, `flee`) | distances, rest times | movement planner, asked by value |
| Where to go (`choose_goal`, `pick_page`) | fixed order: page, portal 75%, hunt, exit, explore; kit 1.6 | each goal's worth over its time and risk |
| The way there (`MovePlan`, `move_do.gd`) | share of strength a goal is worth (0.3/0.2/0.16, +0.3 held) | the goal's own worth and the stamina price |
| Resting and healing (`mend`, `heal_chant`, `REST_*`) | rest below 20 until 90; heal below half until 92%; chants in a fixed order | standing still and each heal as options |
| Chants outside a fight (`tend`, haste in `travel`) | each chant named with its own condition and wait | chant effects in data, scored as spells are |
| Creatures, burning (`assailed`, `_toward_water`) | reach 150, run commits, fixed priority | options like any other |
| Gates and crossings (`BrainGates`) | 14 tries, wait times, order of cover | value of what lies past, cost of each way |
| Flying (`SkyBrain`) | its own rules and circling | the same options and scoring, with flight's outcomes |
| Punch, jump over a rolling ball | always when in reach | options like any other |
| Spell names still in the brain | 13 lines (`python tools/ai_rules_check.py`) | spell data |
| Typed waits and pauses | 46 lines (same check, `--all`) | looking at what is there |

**Kept, because they are a person's limits, not choices (ch. 18):** reaction and drawing time, typing speed, aim wander, screen, memory.
**Owner, 2026-11-30:** no fighting styles assigned to AIs: `style` goes. `aggression` comes from the difficulty level: ask when its step is reached.

## Order, each step measured before the next

0. **The yardstick:** a frozen copy of today's brain to duel the new one against (as in the 2026-11-14 mission), plus the drills; the old on/off comparison is gone.
1. **The picture**, moving what is already known into it, behavior unchanged (checked: same seed, same match).
2. **The outcome model and score**, first for answering (shots, strokes, stones, escape).
3. Footwork and fight-or-leave.
4. Travel, goals, resting, healing, chants.
5. Attacks and self-spells onto the same score, deleting the multipliers one at a time with a measurement for each.
6. Gates, the sky, creatures. Then delete what is left and add `ai_rules_check.py` to `test.py` (needs the owner's approval to edit it).

**Risks, said ahead:** it may play worse at times between steps; an AI thinks at most a few milliseconds a frame for eight wizards, so options are scored when something
changes, not every frame; some figures (how much a page is worth) may have no way to be worked out, and those are brought to the owner, not typed quietly.
Old drills that test removed switches are shown to the owner before any change.

## What the sources say about numbers (read 2026-11-30; this sharpens the plan above)

- **Choose by maximum expected utility:** for each action, sum over outcomes of probability times value, take the highest (Game AI Pro ch. 9 section 9.3,
  http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter09_An_Introduction_to_Utility_Theory.pdf ; https://en.wikipedia.org/wiki/Expected_utility_hypothesis ).
- **The usual game "utility AI" does NOT meet the owner's aim:** the same chapter's response curves and weights are hand-designed ("more art than science"). Do not copy
  that part. Values here are the game's own units from spell data and state.
- **A flat figure standing for an unknown (the typical blow of 14) is replaced by the expectation over the belief**, not by another figure.
- **A belief still needs a start (a prior):** uniform (https://en.wikipedia.org/wiki/Rule_of_succession , with its criticisms), estimated from data (empirical Bayes,
  https://en.wikipedia.org/wiki/Empirical_Bayes_method ), or expert-chosen; Southey et al. (https://arxiv.org/abs/1207.1411 ) used Dirichlet(2,2,2) in the small game, an
  expert's in the large one, and name logged human play as a source of better ones. **Here: estimate priors from the recorded matches where they cover the thing.**
- **Not yet backed by a source (check or replace):** `StaminaPrice._lost` (this project's own construction on the bid-price idea); the starting belief of one attack, and one
  cast spread over all spells (not the rule of succession, which is one per kind).

## Done in one rewrite (2026-11-30)

The owner asked for the whole rewrite at once instead of the steps above. What was built, where each method comes from and what is still outside the one score is in
`25_ai_decisions.md`. The steps and the table above describe the brain that was replaced (`tests/yardstick/` holds it).
