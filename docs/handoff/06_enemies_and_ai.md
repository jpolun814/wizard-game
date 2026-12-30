# Creatures and the AI wizards

## Creatures (`Mob.kinds`, one `MobKind` resource each in `res://data/mobs/`)

The world's dangers are mostly the other wizards. The creatures are few, and each has a place:

| Kind | Where | What it does |
|---|---|---|
| `basic` (skeleton) | the graveyard's dead (`Mob.roams`), a crypt's guard (`Mob.guards`: at its post until a wizard comes near), a skeleton raised by Raise Dead | walks to whoever it notices, winds up for 0.3 s (leans, flashes, plays its attack), then hits; a wizard who moved away during the wind-up is missed |
| `knight` | the castle's guards (`Mob.guards`) | stands at its post until a wizard comes near, fights them, and walks back |
| `giant` (`effect` "smash") | the ground floors of the first two worlds' castles (as built, a third world's castles have none: they hold no ground floor from which a giant or a knight would not notice someone where they start), the tutorial | draws its leg back for 0.9 s, then stomps the ground in front of it: the first stomp that catches a wizard sticks them in the ground for 3 s, a second throws them; it breaks stone walls and boulders anywhere within its reach, hurts a Decoy there, and jumps a ledge that holds it up while it chases someone |
| `dummy`, `turret` (`effect` "dummy") | the waiting room, the tutorial | a practice target that heals when left alone; the turret charges a glowing orb for 0.45 s, then shoots |
| `earth_melee`, `runner` (`effect` "knockback") | the tutorial | skeletons whose blow knocks a wizard back; the runners are fast |
| `eagle`, `hound` | summoned by spells (Eagle, Bloodhound) | flying bird / tracking beast |
| `dark_wizard` (role `wizard`) | every match | not a creature: gives wizard figures their Insight name and line |

The sentinel (`Sentinel`, an eye that shoots a laser) is not a `Mob` (the tutorial has one). Piranhas (`Piranhas`) are a shoal in a pond.

## Design rules for creatures

1. **Same role, same creature.** A school is shown only by colour (an outline and a slight tint). The owner rejected a differently drawn earth skeleton.
2. **Every attack is telegraphed** and can be dodged. Add a warning to anything new. A swing once begun is seen through at the one it was begun at (`Mob._swing_at`): it misses if they fall or get away, and is never spent on the next to come by.
3. **Hitboxes match the body,** not the weapon. `PixelArt.CHARACTERS[...]["body"]` is measured from the art.
4. **Spawning:** a creature arrives through a summoning fade and can't act or be hurt until it finishes.

## The AI wizards (`WizardBrain`, `SkyBrain` in the sky)

The owner wants them indistinguishable from people, playing under a person's body, view and limits (`18_human_limits.md`). For the full decision architecture, read `25_ai_decisions.md`.

- **Casting** goes through the real recognizer: `BrainHand.begin_cast(spell, stroke, draw_time)` draws the stroke in front of it over `draw_time`, then `caster.cast_stroke`. A blow of 6 or more while it draws interrupts the spell. Strokes come from `GestureTemplates.preview_points` (and `BrainShapes.drawn`), with a hand's wobble (`BrainHand.handed`, measured in `data/ai/stroke_drift.json` and `data/ai/stroke_read.json`) and a shaky hand while its own screen shakes (`BrainHand.shaken`).
- **Sight** is a screen of its own (`Eyes`: the person's window size and camera rest, smoothed like the camera), so it sees only what a person in its place would.
- **How it decides:** every spell, chant, place and errand is scored in one currency from what spells say about themselves (`Spell.strikes`, `Spell.helps`, `heal`, `covers`) and from what the wizard sees and believes (`BrainPicture`, `BrainBelief`, `AttackModel`, `ThreatModel`, `SelfModel`, `StaminaValue`, `HandOptions`, `BrainPlaces`, `BrainGoals`). There are no per-spell rules, reactions, or arbitrary fighting styles.
- **Difficulty (`BrainLevel`):** levels 1–9 only adjust human limits (reaction, aim/wander, typing speed, memory), never the decision rules.
- **When you add a spell,** describe what it does in its `.tres` (`strikes`, `helps`, `parts`, `drawn`, `leaves`); the brain reads the data directly (`AttackModel.possible`). Measure AI changes with `python tools/ai_trial.py` (read its header).

## How the AI gets about a world

- **The map of the ways.** `Walkways` (`scripts/world/walkways.gd`) is the one set of rules for where a wizard can stand and the moves between (walk, step, fall, jump), shared by the generator's reachability test and the wizards. `WorldNav` finds paths over it, kept to tiles that can be left as well as come to. `WizardRoute` follows a path: when to jump, how fast, when it is stuck. In the ocean a wizard out of its depth swims straight for its goal instead (`BrainTravel.swim`).
- **Exploring:** in a match it knows only the pages it has seen (`BrainExplore.note_sights`) and walks to unexplored squares (`BrainExplore.choose_explore`), and it plans only through ground it has seen (`BrainExplore.toward_known`).
- **Gates and crossings:** the AI has no code for them (removed 2026-12-23, #94): worlds have no gates, and the rooms with an AI in them (sparring, duel) are flat. Each makes its map from the ground alone (`Lab.map_room`).

## Raised skeletons

A skeleton raised by Raise Dead is a `basic` `Mob` with `master` set. `MobPrey.pick` (`mob.prey`) skips the master and picks the nearest skeleton of another master to fight;
`MobPrey.target` prefers that one; with no one to fight it keeps near its master (`_follow_master`); it falls when its master falls. In a network match the machine that drives
the master drives the skeleton, named `Raised_<master>_<cast count>` on every machine; the others show a puppet.

## Match logs (`MatchRecorder`)

Every match someone plays is written by `MatchRecorder` (`scripts/ui/match_recorder.gd`) to `user://match_logs/match_<time>_w<world>.jsonl.zst`, one file per world, keeping the folder under 400 MB (oldest go first; controlled by `GameSettings` `"record_logs"`).

- **Format:** JSON Lines (`.jsonl`) packed with Zstandard on a worker thread once closed (`scripts/core/json_log.gd`; `compression/formats/zstd/compression_level=4` in `project.godot`). Quitting waits for packing (`JsonLog.wait()`).
- **Contents:** every wizard's state ten times a second, every cast, blow, AI choice, page read, cauldron event, fall, shot, and the player's own inputs. Listed at the top of `scripts/ui/match_recorder.gd`.
- **Reading & calibrating:** Python tools read `.jsonl` and `.jsonl.zst` through `tools/log_reader.py` (`zstandard` package). Read logs with `python -I tools/read_match.py [folder]`; `tools/measure_human.py` writes `data/ai/human_limits.json` from recorded player strokes; `tools/estimate_priors.py` writes `data/ai/priors.json`.
- **Human-limit tables:** `data/ai/human_limits.json` (`tools/measure_human.py`), `data/ai/stroke_drift.json` (`ai_tools/measure_drift.gd`), and `data/ai/stroke_read.json` (`tools/measure_read.gd`, `BrainReads`).
