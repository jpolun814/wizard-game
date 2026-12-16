# Read this first, every session

> **!!! HAIKU MODELS: YOU DO NOT DECIDE ANYTHING. EVER. !!!** Haiku is for implementation only. Every question about what to do next, how to implement something, what an error message means, what to change, whether a result is fine, whether to commit, or whether to stop **must go to the `advisor` tool first**. Do not plan, do not think ahead, do not weigh options, do not diagnose. Carry out exactly the step the advisor gives you, then ask again. If the advisor is unavailable, STOP and say so. Full rule: the `haiku-asks-advisor` skill.

A Godot 4.7.2 / GDScript last-wizard-standing duel built by one owner over many sessions. Eight identical wizards (you and seven AI, or friends over a network with AI in empty seats) race through four shrinking generated worlds for spellbook pages and fight. You cast by drawing shapes with the mouse buttons (fast spells) or typing pseudo-Latin chants (rituals). Dark gothic pixel art; the owner's words: "sick as hell", "not a fan of the cartoony style".

The previous 678-line version of this file is archived in `docs/archive/28_claude_md_archive_2026-12-04.md` (the full spell tables, healing rules, wording-rule history, biome lists). Look there only if a chapter below does not answer. **Do not read `docs/archive/` unless the owner asks** (finished plans and old copies, kept only so nothing is lost). `docs/original_vision.md` is the first design document: intent only; trust code and this file.

## Standing orders from the owner (they override anything older)

1. **Every AI decision weighs everything (2026-11-30).** Before touching `scripts/brain/`, read the last section of `docs/handoff/17_redesign_plan.md` and sections 27 and 27a of `23_movement_planning.md`, and say which step of the plan you are doing. One shared picture of every source of information, one score for every possible action, the best one taken. No new hand-set weight, wait, threshold or veto; no decision that skips the picture; no arbitrary fighting styles. If a job conflicts with the plan, tell the owner.
2. **Standard practice only (2026-11-28).** For art, formats, tools, pipelines, architecture, algorithms, testing, networking: use the engine's own method first, then the industry's. Research before building and give the owner links. Never build anything custom. If nothing standard fits, stop and say what you searched.
3. **Player-facing words matter most.** Read `docs/handoff/01_feedback_log.md` and the wording rules below before writing any text a player can read.
4. **Causes, not symptoms.** For a class of problem ("flaky", "keeps happening") sweep the whole codebase for the pattern first and fix the class together. Tests are deterministic (seed, fixed frames); there is no flaky test and no retry. If a test differs between runs or between seeds (`python tools/test.py --seed 2`), the test or the game is wrong: find out which. Never loosen a bar or add a wait. A test builds the room it needs on the stage (`SuiteStage`: only what the test adds) and never relies on what the lab or a seed happens to hold; it opens a real world only when the world itself is the subject, and its header says why. A rule that needs no connection is tested in one process; only an assertion that needs a real link stays a two-process network check. No check is removed until its replacement is committed and a mutation that turns the old check red turns the new one red too. Try a change on the tests it touches (`python tools/test.py --changed`) before a full run. Say how long a job will take and report every ~15 minutes.
5. **Never commit, push or delete the owner's files without being asked.** No `git checkout .`, `git reset --hard`, `git clean`. Commit on `main` only when asked. Keep `art_source/enemies/` and `art/wizard_parts/`. User logs in `user://` are real play data.
6. **Fail openly.** Never pass off a shortcut or a hand-moved number as done. Say what you could not verify (you cannot hear sound or feel controls).
7. **Bugs and failing tests become GitHub issues (2026-12-14).** Every bug found and every red test that stays red gets an issue on `jpolun814/wizard-game` (`gh issue create`), so the work lives there, not in the notes. Search first (`gh issue list --search "<words>"`) to avoid a duplicate. Each issue says what fails, the exact error, the file and line, the seed and command, the rule it breaks, what was ruled out, and the next step. Mark whether it was checked today or only carried from a note. The repo is public: write repo-relative paths only, and no personal details. Notes keep a short pointer to the issue, not the detail. When a fix lands, close the issue with the commit.
8. **A check is a measure of the code, not the goal (2026-12-14).** Gdlint, the tests and any other check stand in for a quality the code must have. The goal is that quality. Before changing code that a check flags, say what quality the check is measuring and whether the code has it now. If it does not, fix the code so it does, even if that is bigger than the task; if the fix is too big, stop and tell the owner. Never make a check stop seeing a problem while the problem stays. A check that measures the wrong thing is the owner's to change, not the agent's to route around. Examples, not an exhaustive list: merging two jobs into one function to get under a function count; splitting or renaming to dodge a line-length or naming pattern; a new `# gdlint:disable`; moving code into a caller just to pass a count. The fix for too many functions, lines or parameters is to move each separate job into its own class or script.

## Chapters (`docs/handoff/`): read the one for your job

| Chapter | Read it before you... |
|---|---|
| `01_feedback_log.md` | write player-facing text or design a spell: every owner request, quoted, with the lesson. Skip for pure code or test work |
| `02_codebase_map.md` | change code: scripts, scene tree, coordinates, physics layers, groups |
| `03_gestures_and_spell_design.md` | add or change a spell or gesture. Its last section, "The world has laws", binds every interaction |
| `04_art_and_assets.md` | add anything visible |
| `05_audio.md` | touch sound (`Sfx.cue(owner, event)`) |
| `06_enemies_and_ai.md` | touch creatures or AI wizards |
| `07_testing.md` | say anything is done (short): the one command, the layers, the rules every test follows |
| `31_new_test_suite.md`, `31b_bugs_found.md` | write or extend a test: the full recipe, the work list and the hard rules (it is written for a small model to follow). The bug history is what the tests found; open bugs are GitHub issues |
| `08_working_with_the_owner.md` | reply to the owner |
| `09_godot_pitfalls.md` | debug something strange |
| `11_network_play.md` | touch anything a second machine must see |
| `12_liquids.md` | touch water or lava |
| `13_special_worlds.md` | touch portal fields, ocean or sky |
| `16_open_work.md` | pick the next job (open bugs: GitHub issues, `gh issue list`) |
| `17_redesign_plan.md` (its last section), `18_human_limits.md`, `23_movement_planning.md` (only sections 27 and 27a; the rest is design history that code comments point into), `25_ai_decisions.md` (to measure a change: `python tools/ai_trial.py`, read its header) | touch the AI (`scripts/brain/`) |
| `19_character_creator.md` (its top, "As built", first), `20_making_wizard_parts.md` (the recipe you need, not the whole file) | touch how a wizard looks or moves; make wizard art |
| `21_spell_numbers.md`, `24_spell_terms.md` | add a spell or change how the AI judges one |
| `26_notes_plan.md` | do the owner's notes of 2026-12-04 |
| `27_performance_tracking.md` | add performance tracking (planned, not built) |
| `28_server_bot_audit.md` | make the AI a server seat: what it reads and writes that a player could not |
| `29_authoritative_server.md` | build the dedicated server (planned, not built; the owner's decisions and stages) |
| `32_charging_and_levels.md` | touch spell charging, spell levels or duplicate pages (levels built 2026-12-13; charging not built: why the loop felt flat, from the owner's logs) |
| `32b_levels_build.md` | build spell levels (step-by-step handoff; charging comes after) |
| `33_familiars.md`, `33b_familiars_build.md` | familiars and pages decided at pickup (approved 2026-12-13; being built, not finished: the open items are in the build handoff) |
| `30_jungle_lag.md` | fix the jungle lag (diagnosed, not fixed: the planner's budget, an int bug, the physics catch-up spiral) |

## Run, test and look

```
GODOT="/c/Users/Jordan Polun/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
"$GODOT" --headless --path . --import                          # after adding or changing any asset
python tools/wizard_parts/rebuild_all.py                       # FIRST on a fresh clone (~40 min): wizard art is not in the repo
"$GODOT" --headless --path . --quit-after 200                  # parse check: grep for "SCRIPT ERROR"
python tools/test.py                                           # THE command: the whole suite, 5 Godot processes at once, must stay under 10 minutes; --fast --changed --layer NAME --seed N --workers N, or words to filter by name
```

Run `python tools/test.py` before saying anything is done, and put the result in your report (what is red, and why).
- Screenshots need a window (no `--headless`); pass `--audio-driver Dummy` whenever a window opens. Look at the PNGs; crop low for ground effects.
- Scripts run with `-s` cannot see autoloads (`Sfx`); anything needing the game runs as a scene.
- Python: run via `uv` (`uv run --isolated --with ...`), never pip into system Python; use `python -I` for anything reading downloaded files.
- Long bash heredocs with apostrophes can fail to parse: write the script to a file in the scratchpad.

## Controls

A/D move, W/Space jump, S drop through platform. Mouse buttons pick the school: Left Pyromancy, Right Aquamagy, Middle Aerokinesis, Left+Right Terramancy, Left+Middle Druidry, Right+Middle Umbramancy, all three Necromancy. W at a vine climbs. Tab spellbook (arrows turn pages), Enter chant box, P punch, M mute, Esc pause, F1 debug panel. Internal ids (Fire, Water, Air, Earth, Flora, Shadow, Blood) stay in code; players see the school names (`SpellData.school_name`).

## Player-facing words (current rules)

Applies to spell lines, pages, tooltips, banners, prompts. History of how these were reached is in the archive and `01_feedback_log.md`.
- **A spell page** has: one short plain description a person would say; a damage line from the spell's data ("14 dmg/sec" or "30 dmg"; healing shows "+55 max stamina"); a cost line ("30 stamina", "30 max stamina" for Necromancy). The two stat lines sit at the foot, damage first (`Spell.damage_line`, `cost_line`, `heal_line`).
- **Description style:** say what the spell does in ONE plain sentence; put in a figure only where it defines the spell. No edge cases, counters, how-tos, stroke descriptions, interface talk. The player finds those by playing.
- **Test every line:** would someone say it aloud to a friend? Prefer phrasal verbs (light **up**, slow **down**, wash **away**). "Into" for what something becomes, "to" for direction. A line need not start with a verb.
- **No team words** ("foes", "enemies", "allies"): use "anyone", "whoever", "everything". Spells have no sides.
- **American spelling** everywhere, including code.
- **Diegetic vs non-diegetic:** the book speaks to a wizard in a world where magic is real (no key names, no game words). Prompts speak to the human (may name keys, imperative, short). The waiting room is non-diegetic.
- **One name per thing** everywhere. Show before telling: add a line only for what the player cannot otherwise see. A silent failure gets one short word on screen ("Misfire").
- **Status tooltips** say what the state does to whoever has it, as short fragments with no full stops; never what to cast against it.
- **Do not present a line as final until the owner confirms it;** show the whole changed list, not one line.

## Rules that bind every change

1. **Spells reflect something real and are counterable.** The gesture is a picture of the effect; never an arbitrary shape free in the school. The dearer the spell, the more involved the stroke. Shapes must be distinct within a button combination (add the picture to `GestureTemplates.preview_points`; `tests/unit/gesture_reads_itself_test.gd` checks every spell's picture reads as itself).
2. **Never build a spell the owner has not approved as an idea.** Propose first (the thing, school, gesture, why it is not like an existing spell, the line next to the nearest confirmed one). Names are words people already say. No near-duplicates. New spells go to the smallest school (goal 12 each); light is not one school's job.
3. **The world has laws; spells only make things.** Water puts out fire from any source, oil lengthens any fire, lightning shocks the wet, force shatters ice. Written once in `Elements`, `Damage`, `Substances`; they act on what a thing IS (groups, wet/burning/oiled), never on which spell made it. Never `if node is Fireball` or `if school == "Fire"` in an interaction. Nothing in the brain names a spell: spell facts live in spell data (`Spell.strikes`, `helps`, `drawn`, `BodyStates.TABLE`) and the AI reads them.
4. **No code-drawn pictures** for world objects. Real pixel art from free sources, credited in `art/CREDITS.md` (CC0, CC-BY or any free licence; tell the owner before using share-alike or non-commercial). You may draw pixel art only as a Python script in `tools/` writing a PNG into `art/` (`tools/wizard_parts/`), original not a redraw, drawn at the size shown. Say which you drew. **Never make sounds** or AI-generated music; find free ones (NOX SOUND Essentials, CC0, first). If nothing free fits, ask.
5. **One pixel size:** 1 art pixel = 1 world pixel, camera zoom 1.5, nearest filter, whole-number scales only, 16 px tiles composed 2x2. Exception: a spell may grow smoothly with its power (owner, 2026-12-13; `32_charging_and_levels.md`).
6. **Don't make things solid or harmful unless the real analogue would be** (Firewall is passable, Barrier touches only projectiles, Black Hole does no damage, Stonefall hits everyone under it, the caster included).
7. **Consistency within a role** (all melee enemies are skeletons; schools are shown by outline and tint, not by creature).
8. **Everything left to chance comes from the world's seed.** Nothing in `scripts/` calls `randf()`, `randi()`, `pick_random()` or `shuffle()`; use `Dice` (its top says which). `tests/static/dice_only.py` fails on any other roll.
9. **Don't change what they didn't ask about.** Fix the named things, check nothing broke, report briefly. When the owner reverses one rule, make the smallest change that does it.
10. **No floating or one-way platforms;** map pieces stand on ground or hang from rock. When unsure, ask the owner one clear question rather than guessing big. Exception (owner, 2026-12-14): the waiting room and spell lab (`scripts/arena/lab.gd`) have a raised stone shelf that holds the familiar bottles; no other floating platform is allowed.
11. **Healing is always maximum stamina** (`Wizard.heal`, via `Mending` in `scripts/wizard/mending.gd`). Every wizard starts with a different heal (`Pages.HEALS`). Laws are in `Mending`.
12. **Once cast, a spell has no team:** it hurts whoever it touches, the caster included. Exceptions: a shot cannot hit its own caster while still inside their body, and a Raise Dead skeleton never attacks its master (`SpellTargets`).

## Code style and structure

- **Comments:** plain English `##` doc comments saying *why*. **Names:** after what a thing is now; rename when a feature changes.
- **One script per spell effect.** Never branch on a spell's name in a shared script. Simple effects extend `SpellEffect`; bigger ones are their own Node or a recipe in `scripts/spells/` (`CasterSpells`, `AimedSpells`, `PlacedSpells`, `ShapeSpells`, via `SpellSpawner`). A new `class_name` registers only after `godot --import`.
- **Every spell joins group `"danger"` and implements `danger_at(point)`;** anything else in `"danger"` (lava) must too. A new state needs an icon (`tools/wizard_parts/status_icons.py`), entries in `StatusBubbles.ORDER`, `NAMES`, `TIPS` and `_states`, and an entry in `BodyStates.TABLE`.
- **Find nodes through groups**, not tree scans (`"fires"`, `"clouds"`, `"shots"`, `"rocks"`, `"mobs"`, ...; list in `02_codebase_map.md`). Anything that burns joins `"fires"`. Check types with the class, not name strings.
- **Ask the object, don't reach into it:** no `_underscore` access across scripts; no static world-state flags.
- **One helper, not copies** (`SpellTargets`, `GestureTemplates.bounds()`, `PixelFx`). Gesture code (`scripts/gesture/`) knows nothing about spells and must load under `-s`.
- **Use the engine** over hand-rolled bookkeeping. **Delete dead code** in the change that makes it dead, with credits and docs.
- **GDScript traps:** `mob.velocity.x = f()` where `f()` sets `velocity.y` loses the `y`; `var x := dict["k"]` does not parse; never `load()` a texture into a local inside `_draw()` (use `preload()`); more in `09_godot_pitfalls.md`.
- **Refactor one thing at a time** and re-run checks after each step.
