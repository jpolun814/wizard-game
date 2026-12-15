# 31. The new test suite: your job, step by step

Written 2026-12-06 for a small model (Haiku 5.5) to finish building. **Read all of this before you do anything.** Every decision is already made by the owner. You
do not design anything: you copy the patterns that already work and fill in the list in section 8. When you do not know what to do, **stop and ask the owner in chat**
(section 3). Do not guess.

The owner deleted the old suite on purpose and asked for a new one, built from scratch, that runs **in 10 minutes or less** on this PC (6 cores).
Where it stands now: the runner and one finished, passing example of every layer exist and run in about 2 minutes. Your job is the rest of the tests.

## 1. What is built (all of it passes, except two real findings)

```
python tools/test.py            everything (the owner's one command). Today: 11 jobs plus 9 soak jobs, about 2 minutes.
```

| Layer | Folder | What it is | The example you copy |
|---|---|---|---|
| static | `tests/static/*.py` | Python scans of the files. No engine. | `dice_only.py` (a rule scan), `resources_exist.py` (an asset audit) |
| lint | (none) | gdlint with its default rules, over `scripts/` | nothing to write |
| unit | `tests/unit/*_test.gd` | rules with no world: laws, parsing, round trips | `substances_laws_test.gd`, `gesture_reads_itself_test.gd` |
| audit | `tests/audit/*_test.gd` | a loop over EVERY item of a kind (spells, mobs, chants...) | `spell_data_test.gd` |
| scene | `tests/scene/*_test.gd` | a real scene run frame by frame | `wizard_moves_test.gd` |
| spells | `tests/spells/*_test.gd` | every spell and every chant cast in a real scene | `spell_cast_test.gd`, `ritual_cast_test.gd` |
| determinism | `tests/determinism/*_test.gd` | the same seed gives the same result | `world_generation_test.gd` |
| soak | `tests/soak/*_test.gd` | a real 8-wizard AI match, nine biomes at once | `biome_soak_test.gd` |

Helpers you use (all in `tests/support/`, all written, read each once): `suite_room.gd` (`SuiteRoom.open`, `SuiteRoom.frames`), `suite_tape.gd` (`SuiteTape.walk`,
`.jump`, `.say`, `.give`), `suite_body.gd` (`SuiteBody`, a stand-in body for the laws). `tests/support/check.gd` and `steady_peer.gd` are old leftovers: **never use them.**

Files in `tests/` that are not yours (old leftovers, never touch or run them): `looks/`, `reference/`, `yardstick/`, `legacy_brain/`, `tools/`, `parts_picture.gd`.

## 2. Facts about this machine (checked, do not re-derive)

- Godot 4.7.2 is at `C:\Users\Jordan Polun\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe` (the runner has it; the env var `GODOT` overrides).
  In Git Bash it is `"/c/Users/Jordan Polun/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"`. The project path has a space in it: always quote paths.
- gdUnit4 6.2.3 is in `addons/gdUnit4`. A failing test exits with code 100. Its XML report is read by the runner.
- **A new `class_name` does not exist for Godot until `godot --headless --path . --import` has run.** The runner does this by itself when a script is newer than Godot's class
  list. If you run Godot yourself and see `Identifier "X" not declared`, that is why.
- Keys and mouse do not work headless. You drive a wizard through `wizard.tape_in` (`SuiteTape`), a way the game itself provides. You never fake input events.
- The waiting room (`scenes/lab.tscn`) grants unlimited stamina so that nothing costs anything. A test that looks at a cost sets `wizard.infinite_time = 0.0` first.
- In Godot a script error stops the program at a debugger prompt and waits for ever. The runner kills such a job and reports the error. Many errors in one test means the
  test never gets to its later lines: fix the first error first.
- **`gdUnit4` stops a test at its FIRST failed assertion.** So a test that loops over many items must COLLECT every problem into a `PackedStringArray` and assert once at
  the end (see `spell_cast_test.gd`). Otherwise a run names only the first bad item.
- Python: standard library only for a scan. A scan that needs a package says so in a PEP 723 header (see the docstring of `tools/test.py`) and the runner runs it under `uv`.
  Never `pip install` anything.
- Writing files: use the file Write and Edit tools. A shell heredoc loses doubled backslashes.
- The wizard art is on this machine but is not in git. Nothing you write may depend on it being in git.

## 3. Rules that bind you, with no exceptions

**Never:**
1. Run a git command that changes anything: no `commit`, `push`, `reset`, `checkout`, `clean`, `stash`, `restore`. Only read-only git (`status`, `diff`, `log`).
2. Delete or edit a file outside the new suite. The new suite is: `tests/static/`, `tests/unit/`, `tests/audit/`, `tests/scene/`, `tests/spells/`, `tests/determinism/`, `tests/soak/`,
   `tests/support/suite_*.gd`, `tests/engine_error_ignore.txt`, and `tools/test.py`. The only other edits allowed are the two kinds in section 6.
3. Edit anything under `scripts/brain/`. Not even one line to fix a crash. Put it in the bug list.
4. Loosen, skip, delete, or add a retry or a longer wait to a test to make it pass. A red test stays red.
5. Run `tools/run_checks.py` or the old `tools/test.py` (it has been replaced; the old one is in `docs/archive/`).
6. Touch real saves: every Godot job the runner starts has its own empty save folder. If you run Godot by hand for a test, set `APPDATA` to a new empty folder first.
7. Use `randf()`, `randi()`, `pick_random()` or `shuffle()` in `tests/` either. Anything left to chance comes from the seed (`WIZARD_SEED`, read as in the examples).
8. Add a spell, a creature, a sound or any game content. You only test.
9. Edit `CLAUDE.md`, `docs/handoff/07_testing.md`, the pre-commit hook or `.github/`. The owner's helper does that (section 10).

**When you are stuck, or cannot tell whether a red test is a test fault or a game finding: stop and ask the owner in chat.** Say what you tried, the exact error, and what
you expected. Do not guess and do not work around it.

**Report every 15 minutes** while you work: which step, what passed, what is red, the time of the last full run.

**Style** (CLAUDE.md, summarized): American spelling everywhere, including code and comments (`color`, not `colour`; `center`; `gray`). Comments are plain English `##`
doc comments saying WHY. Names say what a thing is. A test's failure message names the item and says what was wrong in plain words. No `_underscore` access across
scripts: if a test needs something that is private, ask (it may need a seam, section 6).

## 4. The rules every test follows

1. **Rules, not numbers.** Test what CLAUDE.md and the data say must hold, never a figure the owner may retune. "Water puts out fire" yes; "a burn lasts 5 seconds" no
   (read `Substances.BURN_SECONDS` if you must compare).
2. **A loop over everything, so the next spell is covered too.** Loop `SpellData.spells`, `RitualInput.RITUALS`, `SurfaceGen.BIOMES`, the files in `data/mobs`. Never a
   hand-picked three.
3. **Collect, then assert once** (section 2). The message says how many of how many failed and names each.
4. **Same every time.** Start from the seed; wait for a number of frames (`SuiteRoom.frames`) or for the thing itself, never for the clock. No `randf()`, no `Time`, no
   `await get_tree().create_timer(...)` to wait for the game. A test must give the same answer twice.
5. **Open scenes with `SuiteRoom.open`**, which puts them under a `MatchHost` as the game does. (Without one, `SmokeVeil` and others fail.)
6. **A long loop prints `print("PROGRESS ...")` for each item.** The runner kills a job whose log is silent for 5 minutes.
7. **Say what you could not test.** Sound: a test can say a cue was asked for (`Sfx.recording`, `Sfx.heard`), never how it sounds. Controls: it can say a key is bound, never how
   it feels. Write that limit in the test's header comment.
8. **One file, one job.** A test file of about 5 to 15 tests, named `what_it_covers_test.gd`. A test file takes 5 to 40 seconds. If it takes more than 60, tell the owner.
9. **A setup that must be true is checked, not assumed** (the soak asserts it has 8 wizards played by brains). A test that cannot fail because its setup was empty is useless.
10. Name test functions `test_what_must_hold_in_plain_words`. A reader should know the rule from the name.

## 5. How to run

```
python tools/test.py                    everything (about 2 minutes now; it must stay under 10)
python tools/test.py --fast             static scans, lint, units, audits (well under a minute)
python tools/test.py --changed          the fast layers plus scene tests that mention a script you changed (git status)
python tools/test.py wizard_moves       only jobs whose names contain this word
python tools/test.py --layer spells     one layer
python tools/test.py --seed 7           another seed: a good test passes on any seed (try 2 or 3 seeds before you call a new test done)
python tools/test.py --list             the job names
```

It prints, for each job, `ok` or `FAIL`, then a summary per layer, each failure with its reason, the log path, the slowest jobs and the total time. The exit code is the
number of failed jobs. A **SCRIPT ERROR** or an engine **ERROR** line anywhere in a job fails it, except lines listed in `tests/engine_error_ignore.txt` (one line,
`text | reason`; it holds one entry today; add another only for pure shutdown noise and tell the owner).

To run one gdUnit4 file by hand (rare): see how the runner builds the command in `run_job` in `tools/test.py`, and set `APPDATA` to a new empty folder.

**Known red today (both are real, both are logged, neither is yours to fix):**
- `static/resources_exist`: `res://data/ai/moves.json` does not exist, named at `scripts/brain/brain_moves.gd:10` (the brain: bug list).
- `lint/gdlint`: 6,016 problems with gdlint's default rules (the owner chose default rules and "must pass"). Nobody fixes these in this job.

- On seeds 2 and 3 (`--seed 2`, `--seed 3`) one soak job each fails: `Rival3` has no progress for 20 game seconds, at almost the same spot both times. Logged as a GitHub issue; not yours to fix.

Before you start step A, run `python tools/test.py` (seed 1) and check you see exactly those two red and everything else green (19 jobs, about 95 seconds). If not, stop and tell the owner.

## 6. What you may change outside the new suite (nothing else)

1. **A test seam** in `scripts/` (not `scripts/brain/`): a small, plainly named function or field that lets a test see something it otherwise could not (for example one that
   reports a value). Use only when nothing the game already exposes will do. Give it a `##` comment starting "For tests:". **List every seam you add** in your report.
   Prefer the seams the game already has: `wizard.tape_in`, `Sfx.recording`, `MatchState` fields, `chant_box.took`.
2. **A crash fix**, one or two obvious lines (a freed node, a null access), anywhere in `scripts/` except `scripts/brain/`, when a test shows the crash. Say so in your report with the
   file and line. Anything bigger, or anything you are not sure of, goes in the bug list instead.

## 7. A red test: test fault or game finding?

- The failure text is an engine message such as `Invalid call`, `Nonexistent function`, `Identifier not declared`, `Trying to assign`, a parse error, or a null access
  **inside your test file**: it is a **test fault**. Fix the test.
- The failure text is your own message saying a rule was broken ("Ignite: its own picture was cast as [] ..."): it is a **game finding**. Leave the test red and open a
  GitHub issue (`gh issue create`, standing order 7 in `CLAUDE.md`): the exact error, `file:line`, the seed and command, the rule broken, what was ruled out.
- A script error **inside a game script** (the log shows `scripts/...` in the backtrace) is a crash: fix it if section 6 allows, else a GitHub issue.
- If you are not sure which: ask the owner in chat.

## 8. The work: do the steps in order, one at a time

After each step run its **done check**, then run `python tools/test.py` once to see the total time. If the total goes over 10 minutes (600 s), stop and tell the owner which job is
slow. Do not shorten any test yourself.

### Step A: static scans (copy `tests/static/dice_only.py`)

Each is a Python file with a docstring saying what rule it checks, that prints one line per break (`path:line: what`) and exits 1 on any break, 0 on none. Use `ROOT = Path(__file__).resolve().parent.parent.parent`.

1. `danger_groups.py`: every script under `scripts/` that joins the group `danger` (`add_to_group("danger")`, `add_to_group(&"danger")`) must define `func danger_at(`. Also every script that joins `fires` needs no check. (CLAUDE.md: "Every spell joins group danger and implements danger_at".)
2. `laws_name_no_spell.py`: `scripts/spells/elements.gd`, `damage.gd`, `substances.gd` must contain no spell name and no school test. Get the names from `data/spells/*.tres` (each has a line `spell_name = "X"`). Report a quoted spell name (`"Ignite"`), `.school ==`, and `is Fireball`-style class checks (a `class_name` of any file in `scripts/spells/` after the word `is`). (CLAUDE.md rule 3.)
3. `brain_names_no_spell.py`: nothing under `scripts/brain/` may contain a quoted spell name from `data/spells/*.tres`. A spell's facts live in its data (CLAUDE.md standing order 1, rule 3). Report each.
4. `no_load_in_draw.py`: inside any `func _draw(` of any script under `scripts/`, no call `load(` (use `preload`). A function body ends at the next line that starts with `func ` or at a line with no indent.
5. `sound_cues_registered.py`: every written-out `Sfx.cue("owner", "event"` in `scripts/` must have `owner` as a key of `data/sounds.json` and `event` as a key under it. Read `data/sounds.json` first and look at its shape; skip a cue whose arguments are not both plain quoted strings.
6. `american_spelling.py`: no British spellings in `scripts/`, in code or comments. Use this list, matched as whole words, case-insensitive: colour, colours, coloured, centre, centred, grey, greys, armour, behaviour, neighbour, neighbours, defence, favour, honour, labour, flavour, harbour, vapour, odour, rumour, tyre, metre, metres, theatre, fibre, litre, manoeuvre, ageing, cosy, travelled, travelling, cancelled, cancelling, modelled, modelling, signalled, jewellery, catalogue, programme, sceptre, plough, mould, smoulder, practise, licence, judgement. For each break print `path:line: the word`.
   (Print the findings; do not fix them: they are in the owner's code. Group the output by word if there are more than 40 lines, and show the first 40.)
7. `credits_audit.py`: every file under `art/` and `audio/` (skip `.import`, `.uid`, and the folders `art/wizard_parts`, `art/chars`) must be covered by a row of `art/CREDITS.md`. A row covers a file when a backticked path in its first cell is a prefix of the file's path (`` `art/tiles/cemetery.png` `` covers that file, `` `art/backgrounds/cemetery/` `` covers everything in the folder). Read `art/CREDITS.md` first to see the table layouts: there are several tables and a section "Our own art". Print each uncovered file's folder (not every file) with the count.
8. `sounds_audit.py` (needs a package: see section 2; header `# /// script` / `# dependencies = ["soundfile", "numpy"]` / `# ///`): every sound named in `data/sounds.json` has its file; every `.ogg` and `.wav` under `audio/` decodes, is not empty, is not silent (peak under 0.001), does not clip (peak at 1.0 for more than 2 samples in a row); every key in `data/sound_levels.json` is a real sound. Look at both JSON files first to see their shape. If the audio files are named in a different way than you expect, ask.

**Done check A:** `python tools/test.py static` runs 10 jobs (the two old ones plus these 8). Every one runs without a Python error. Any that prints real findings is red: that is expected for some. Write each red one in the bug list.

### Step B: audits (copy `tests/audit/spell_data_test.gd`)

Each loops over every item and collects problems, as the example does.
1. `chants_data_test.gd`: every `RitualInput.RITUALS` entry has `kind` (`ritual` or `toggle`), `name` (not empty), `text` (not empty, lowercase letters and spaces only); no two chants share their `text`; every chant of kind `ritual` that names `parts` has a list of dictionaries each with `where` and `does`.
2. `mobs_data_test.gd`: every file in `data/mobs/` loads (JSON or resource: look at what is there first) and has what the other files have (compare the keys across files: the keys every file has are the required ones; print the keys you used in a comment). The scene `scenes/mob.tscn` exists.
3. `states_test.gd`: every state in `BodyStates.TABLE` has an entry in `StatusBubbles.ORDER`, `NAMES`, `TIPS` (find them in `scripts/wizard/`; look at their shapes first), and every state a spell `applies` or `removes` (`Spell.applies`, `Spell.removes`) is a state that exists.
4. `biomes_data_test.gd`: every name in `SurfaceGen.BIOMES` has an entry in `SurfaceGen.LOOKS` with a `tiles` key, and `MatchState.biome_for(seed, stage)` for seeds 1 to 20 and stages 0 to 3 returns a name in `SurfaceGen.BIOMES`, and the first three stages of one seed never repeat a biome.
5. `pages_data_test.gd`: look at `scripts/core/pages.gd`. Every name in `Pages.HEALS` is a spell that has a `heal` line; every spell with a `heal` line appears there or is documented in a comment why it does not (if neither, that is a finding).
6. `spell_sounds_test.gd`: every spell's `sounds` dictionary names sounds that exist in `data/sounds.json`; an empty `sounds` on a spell is a finding.
7. `spell_facts_test.gd`: for every spell: `strikes` and `drawn` and `helps` dictionaries have no key the AI would not read: look at the header comments of `scripts/core/spell.gd` which list each key; report any key not listed. (Rule: spell facts live in the data and nowhere else.)

**Done check B:** `python tools/test.py audit` runs 8 jobs. Each runs to a verdict with no test fault.

### Step C: units (copy `tests/unit/substances_laws_test.gd`)

Each has no world. Use `SuiteBody` as the stand-in body where a body is needed.
1. `dice_test.gd`: `Dice` (scripts/core/dice.gd; read its header): the same seed gives the same sequence twice; two different seeds give different sequences; `Dice.of(...)` for the same key gives the same generator numbers. No test throws a die of its own.
2. `stroke_measure_test.gd` and `stroke_shapes_test.gd`: the detectors in `scripts/gesture/stroke_measure.gd`, `stroke_shapes.gd` are static and pure (points in, answer out). Read both files; for each public static function give it a hand-made list of points whose answer is obvious (a straight line has no turning; a circle's extent is round) and check it. Only assert what is obvious from the function's own doc comment.
3. `input_record_test.gd`: `InputRecord` (`scripts/wizard/input_record.gd`): `duplicate()` equals the original by `same_as`; `to_data()` and the matching reader round-trip a record with every field set; `clear_edges()` clears the edge fields (`jump`, `punch`, `read`, `enter`, `escape`) and keeps what is held (`walk`, `buttons`).
4. `mending_test.gd`: read `scripts/wizard/mending.gd` and `Wizard.heal`. Rule 11 of CLAUDE.md: healing is always maximum stamina. For a stand-in or a wizard made in a scene (use `SuiteRoom` if a wizard is needed): a heal raises `max_stamina`, never above its cap; a heal never lowers it.
5. `chant_accuracy_test.gd`: `RitualInput.grade(words)` (static): the exact text of a chant grades as that chant with accuracy 1.0 and not `unfinished`; a chant typed with one wrong letter still grades as that chant with accuracy under 1.0; the first half of a chant grades as `unfinished`; gibberish grades below `RitualInput.BACKFIRE_BELOW`; every chant in `RITUALS` grades as itself (a loop).
6. `saved_data_test.gd`: settings, stats and the spell compendium. Find how the game saves each (`grep -rn "user://" scripts/`) and, for each: save a value, load it back, and require it is the same; load with the file missing (an empty save folder: the runner gives you one) and require no error; load with a damaged file (write garbage into the file at its `user://` path first) and require no crash. Use the game's own save and load functions. If a function is private, ask (it may need a seam).
7. `heal_rule_test.gd` (skip if step 4 covered it): every starting heal in `Pages.HEALS` is a spell with a `heal` line.

**Done check C:** `python tools/test.py unit` all run to a verdict with no test fault.

### Step D: scene tests (copy `tests/scene/wizard_moves_test.gd`)

Each opens a scene with `SuiteRoom.open` and drives it with tapes. One file for each area; 5 to 15 tests each.
1. `wizard_stamina_test.gd`: in the waiting room with `wizard.infinite_time = 0.0`: `spend(x)` lowers `stamina` by x and returns true; `spend` more than there is returns false and changes nothing; stamina does not exceed `max_stamina`; stamina comes back over time when nothing is spent (run frames).
2. `wizard_states_test.gd`: loop the states in `BodyStates.TABLE`: put each on a wizard the way the game does (look at how `Substances` or `BodyStates` apply one; if there is no public way, ask) and require the state shows (`StatusBubbles`) and clears. Also: wet then ignite does not burn; burning then soak stops burning (on the real wizard this time).
3. `wizard_death_test.gd`: a wizard drained to zero dies (`dead`, the `died` signal, once); a dead wizard does not move when given a walk tape.
4. `wizard_climb_test.gd`: a wizard at a vine climbs with a tape of `climb = true` records. Find a vine in a world (`Liana`) or skip if the waiting room has none, and say so to the owner.
5. `creatures_test.gd`: for every creature kind in `data/mobs`, make one the way the game does (read `scripts/arena/world_creatures.gd` and `scripts/creatures/`), put it through the laws (soak it, ignite it, strike it with each school's damage kind through `Damage.laws`), and require no script error and that it can die (harm it until its health is gone and require it is freed or marked dead).
6. `terrain_test.gd`: the waiting room has a pond and a lava pit (`Lab.POND`, `Lab.LAVA`): a body standing in the pond becomes wet; a body in the lava burns; a wizard standing on ground is on the floor. Read `scripts/terrain/`.
7. `special_worlds_test.gd`: for each of `portals`, `ocean`, `sky`: open a world in that biome through `SuiteRoom.open("res://scenes/world.tscn", state)` with `state.first_biome`, run 300 frames, require no error and that there is at least one wizard on a valid position. (The runner counts a script error as a failure by itself.) Print `PROGRESS` per biome.
8. `match_rules_test.gd`: in a world (any biome): a page on the floor is picked up by a wizard standing on it (use `world.pages`; read `scripts/arena/world_pages.gd`) and the wizard's `ledger.count()` rises; `MatchState` stages shrink (`MatchState.STAGES` widths strictly decrease and the last has `seconds` 0.0); when only one wizard is left alive the match is won (read `scripts/arena/match_end.gd` for the field that says so; kill the rest by draining them and run frames). Ask if you cannot find how a win is told.
9. `hud_test.gd`: in the waiting room: the HUD's stamina bar value follows `wizard.stamina` (change it, run a frame, compare; read `scripts/ui/hud_bar.gd`); every state in `StatusBubbles.ORDER` has a tooltip text that is not empty and has no full stop at its end (CLAUDE.md: tooltips have no full stops).
10. `camera_minimap_test.gd`: the camera that follows the player has zoom 1.5 (`Vector2(1.5, 1.5)`) after the room settles, and its center follows the wizard after a walk tape. The minimap (`scripts/ui/`): in a world, turn it on the way the chant `minimap` does (`RitualInput.RITUALS["minimap"]`, say it with `SuiteTape.say`) and require it exists and has the world's markers. Ask if you cannot find the minimap's node.
11. `screens_load_test.gd`: open each scene through `SuiteRoom.open`, run 30 frames, and require no error and that `host.current` is not null: `menu`, `lab`, `intro`, `loading`, `tutorial`, `sparring`, `duel`, `library`, `epilogue` (all in `scenes/`), and `world` with a state. A scene that needs something set before it loads (look at its `_ready`) gets it set; say which in a comment. For screens that are not whole scenes (spellbook, stats, wizard maker, pause, podium): find the script under `scripts/screens/` or `scripts/arena/podium.gd`, make it the way the game does (look for where it is made), run 30 frames, require no error.
12. `controls_test.gd`: the controls table in CLAUDE.md as a test: read `InputMap` (`InputMap.get_actions()`); for each action the table names (A/D move, W/Space jump, S drop, Tab spellbook, Enter chant box, P punch, M mute, Esc pause, F1 debug panel) the action exists and is bound to that key and no other action shares a key (W is shared on purpose: jump and climb). If the actions are not in `InputMap` (the game may read keys itself in `scripts/wizard/person_input.gd`), read that file and test what it reads. State in the header: "this proves the keys are bound, not how they feel".
13. `sound_cues_test.gd`: with `Sfx.recording = true` (see `spell_cast_test.gd`): a jump asks for a sound; a punch asks for a sound; a chant said asks for a sound. Header: "this proves a cue was asked for, not how it sounds".

**Done check D:** `python tools/test.py scene` runs every file to a verdict. Run it with `--seed 2` too.

### Step E: spells

1. `spell_effects_test.gd` (copy `spell_cast_test.gd`): for every spell, cast it in a room of its own as `spell_cast_test.gd` does and check, in the next frames:
   - it made something: the number of nodes in the arena grew, or the caster's body changed (stamina, position, a state) within 20 frames. A spell that changes nothing is a finding;
   - **a spell whose data says it `applies` a state puts that state on someone it hits.** Cast it with a rival standing in front (as `NEEDS_A_RIVAL` does in `spell_cast_test.gd`) and run 60 frames; require the state is on the rival or the caster, according to the spell. Skip this check for a spell with an empty `applies`;
   - **it cleans up**: after the spell's `span` or `lasts` seconds (read from the spell, plus 5 seconds, in frames of 1/60 s) nothing of it is left, unless it is in the group `lasting`: count the nodes in the groups `shots`, `clouds`, `fires` before and after; a spell whose nodes are all gone, or that is in `lasting`, passes. A spell that is still there with no `lasting` membership is a finding. This one takes game time: run the cast in its own file `spell_cleanup_test.gd` and keep each spell to at most 600 frames; if the whole file passes 90 seconds, split it by school into several files and tell the owner.
2. `laws_matrix_test.gd`: the laws as a matrix, data-driven by each spell's `made_of` list (`water`, `fire`, `wind`, `ice`, `lightning`, `oil`, `cloud`, `shot`...). For every spell whose `made_of` contains `water`, and every spell whose `made_of` contains `fire`: put a burning thing (a `SuiteBody` with `burning_time` set, in the group `fires`... read `Elements.put_out` and `can_go_out` first) where the water reaches, and require it goes out; and for each such pair run a control (the same burning thing with nothing cast on it must still be burning). Do it with the real spells cast through the caster so that the real nodes meet the stand-in. This is the hardest test: the geometry (a flare follows its caster, a cloud's origin is not where it is: `extent()`) matters. Do water against fire first; when it passes with its control, ask the owner before you do wind and the others.
3. `ritual_effects_test.gd` (copy `ritual_cast_test.gd`): after a chant that grants something (`kind` `ritual`, with `helps` or `parts`): the wizard's state shows it (for `"state": "hasted"` the wizard is hasted, found through `StatusBubbles`/`BodyStates`); `boundless` makes `infinite_time` rise; `haste` makes `haste_time` rise; and a chant said badly (accuracy under `BACKFIRE_BELOW`) hurts the speaker (15 damage per `Rituals.said`) and does not grant. Use `SuiteTape.say` with a one-letter-wrong text for the bad one.

**Done check E:** `python tools/test.py spells`, with the time of each file under 90 seconds.

### Step F: soak: nothing to write

`tests/soak/biome_soak_test.gd` already runs nine biomes as nine jobs. If a biome fails, it is a finding: put it in the bug list with the biome and the message. Do not change the soak's bars (20 game seconds stuck, `NODE_CEILING`, the frame count): they are the owner's.

### Step G: the whole run

Run `python tools/test.py` three times (once with `--seed 2`, once with `--seed 3`). Copy each summary into your report. A test that fails on one seed and not another is a bad test or a real finding about some worlds only: say which seeds. The total time must be under 600 s. If it is not, tell the owner which job is slow and stop.

## 9. Test seams you may need (and how to ask)

If a test cannot see something, the cheapest fix is a one-line read function in the script it belongs to, with a `## For tests:` comment. Examples that may come up: the minimap's node, whether a match is won, a private save function. Before you add one, check whether the game already has a public way (grep for the field). **Never** make a private field public just to read it if a public function exists. List every seam in your report.

## 10. The owner's helper does the rest (not you)

After you finish, the owner's helper (a stronger model) will: rewrite the test sections of `CLAUDE.md` and `07_testing.md` and archive `07b_testing_reference.md`; point the pre-commit hook and `.github/workflows/ci.yml` at the new suite (the owner sees both changes first); and run the reviewer checklist below. You do none of these.

## 11. Reviewer checklist (for the stronger model at the end)

1. `python tools/test.py` three times, seeds 1, 2, 3: total under 600 s each time; same results each time.
2. Every layer in section 1 has more than the example in it; every file listed in section 8 exists (or the report says why not).
3. No file outside section 3, rule 2, was changed: `git status` shows only new files in the new suite plus `tools/test.py`, and any seams or crash fixes the report lists (check each with `git diff`).
4. `scripts/brain/` unchanged: `git diff --stat -- scripts/brain` is empty.
5. No test was loosened: for each test the report says was changed after it failed, read the diff and check the bar is the same or stricter.
6. Spot-check five tests: does each assert a rule the owner stated (CLAUDE.md or a spell's data), not a number? Does each name the failing item in its message?
7. `tests/engine_error_ignore.txt` has only shutdown noise, each with a reason.
8. Every red test has a GitHub issue with the exact error and `file:line` (standing order 7).
9. Real saves untouched: the newest file in `%APPDATA%\Godot\app_userdata\wizard-game\` is older than the start of the run.
10. The report says what no test can see (sound quality, how the controls feel).

## Design the room, do not fit the test to a seed (the stage, 2026-12-15, #62)

A scene test describes the room it needs, and the room is built for that test. It is not a seeded world the test is then fitted to. Three
kinds of test. A stage file names the stage in its header; a seeded-world file says why the world is its subject:

- **U, unit:** a rule over data or plain values, with no tree. Example: `unit/spell_reach_test.gd` (which spells pass to a person, how far they carry).
- **D, designed room:** the test opens `res://tests/support/suite_stage.tscn` through `SuiteRoom.open`, or builds its own room with `SuiteRoom.open_node`,
  and sets up in plain view what it judges. The stage is the waiting room with nothing in it: flat ground, the caster, nothing else.
- **W, seeded world:** kept only where generation or the world itself is the thing under test (world generation, determinism, soak).
  Its file says so in its header.

**The stage.** `SuiteStage` (`tests/support/suite_stage.gd`) pins its own dice (`SEED`, `Dice.reset`), so the runner's `WIZARD_SEED` does not
reach it. Its ground is built from zero heights with no chunks, so no seed is drawn for it. `tests/scene/suite_stage_test.gd` proves this:
the ground is flat, the stage holds nothing, the caster stands on the floor, the ground and the spell luck do not change with the run's seed,
and the opt-ins below are what they claim.

**Opt-ins.** A test asks for a feature before the stage is shown, through `SuiteRoom.open_node` (`stage.ceiling_reach = 6`, `stage.pools = true`).
Each opt-in has a proof in `suite_stage_test.gd` that fails when the feature is removed. Run the proof once with the feature taken out to see it
go red, then restore the file. Current opt-ins: `ceiling_reach` (rock overhead, for Icicles) and `pools` (a water pond and a lava pit, each in a
basin; the basins are checked to be hollow and to hold liquid, after `Pond.ensure_grid()`). A new opt-in follows the same pattern, and a new
feature goes through the game's own public path (the way `Arena._begin_encounter` and `lab.gd` make a pond).

Two more opt-ins, both made through public calls:
- `rivals` (a number): AI wizards with brains, made by `ArenaSpawns.add_wizard`, which takes the brain from the arena's `new_brain` as a match
  does. They are placed on the ground, alternating either side of the caster, `RIVAL_GAP` px apart. Their brains read the gates about them from
  the stage, which answers with none. The proof checks each rival stands on the ground, inside the room and within the gap, at the moment it is placed.
  A rival walks once frames run, so a test that looks at placement checks right after the room opens. A brain that thinks in sight of another
  from the start is a setup choice the test must make on purpose: the stage's rivals start in sight of each other.
- `bottles` (a list of schools): familiar bottles on the ground to the caster's right, past the pools, one per school named, made the way
  the lab makes its bottles but not endless (a bond uses the bottle up). The proof checks one per school asked and none endless.

**Authored scenes.** A test whose subject is an authored scene (`screens_load`, `veil_rows`, `veil_row_c`, or the tutorial's own rows) keeps that
scene. Its header says so. Do not turn it into a stage test.

**Players and state.** A test that needs a rival, a bottle or a network role sets it up in its own file, in plain view, and puts back what it
changed before it asserts. On the stage nobody is revived when the caster dies: base `Arena._on_player_died` calls `end_run()`, which turns casting off, cancels the chant box and shows game over, and casting stays off for the rest of that test. The lab's heal-back
(`heals_wounds`) and unlimited stamina (`WizardStatus.grant_unlimited`) are lab behaviors: a test that relies on one sets it itself.

**Verdicts, not vacuous passes.** When a test loops over things in the room (creature kinds, bubbles, sounds), it asserts that it judged something
(more than zero, or the expected count). A check that cannot fail measures nothing. A negative check (no arrow, not wet) has a control on the same
page that must pass first.

A test that watches what a brain sees counts only the looks it makes after it takes its reference positions: a look already in a record when the watch begins (the rivals on the stage see each other while the room settles) has no `before` to be judged against. See `tests/scene/minds_test.gd`.
