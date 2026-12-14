# 31b. Bugs the new test suite found

> **2026-12-14: new bugs and red tests go to GitHub issues** (`jpolun814/wizard-game`, standing order 7 in `CLAUDE.md`). Issues #1 to #25 carry the open items from this file, with the status checked on that date. This file is the history of entries already closed; do not add new open entries here.

One entry for every red test. Nobody fixes these in the job of building the suite, except a crash of one or two obvious lines outside `scripts/brain/` (chapter 31, section 6): such a
fix goes in the entry too. A stronger model fixes the rest, after reading what the file's own chapter says (for `scripts/brain/`: the last section of `17_redesign_plan.md` and sections
27 and 27a of `23_movement_planning.md`, as the owner's standing order 1 requires).

Format of an entry (copy it):

```
### The test that found it (layer/file, test name)
- **Found:** date, seed, the command.
- **Exact error:** the line the runner printed, unshortened.
- **Where:** file:line of the game script, if the log names one.
- **Expected:** the rule it breaks (CLAUDE.md rule or the spell's data).
- **State:** open | fixed (by whom, which line) | not a bug (why).
```

## Open

### static/resources_exist
- **Found:** 2026-12-06, seed 1, `python tools/test.py static/resources_exist`.
- **Exact error:** `res://data/ai/moves.json does not exist  (first at scripts/brain/brain_moves.gd:10)`
- **Where:** `scripts/brain/brain_moves.gd:10` (`const FILE := "res://data/ai/moves.json"`). `data/ai/` holds only `human_limits.json`, `priors.json` and `stroke_drift.json`.
- **Expected:** every `res://` path a script names exists. Either the file is written at run time and the constant is a path to write, or the file was lost. It is in the brain: read the redesign plan before touching it.
- **State:** open.

### soak/biome_soak_test (seat 3, "Rival3": no progress for 20 game seconds)
- **Found:** 2026-12-06. Seed 1: all nine biomes pass. **Seed 2: `portals` fails. Seed 3: `mountains` fails.** `python tools/test.py --seed 2 soak` and `--seed 3 soak`.
- **Exact error (seed 2):** `portals: Rival3: no progress for 1200 frames (since frame 570), still at (28670.33, 3515.841)`
- **Exact error (seed 3):** `mountains: Rival3: no progress for 1200 frames (since frame 540), still at (28670.05, 3515.959)`
- **Where:** not known. Read it as a lead, not a verdict: **the same wizard, `Rival3`, stops at almost the same spot (x about 28,670, y about 3,516) in two different biomes and seeds**, a spot near the right
  edge of a 900-tile (28,800 px) world and far down (row about 110). That looks like where a seat is set down, or a hole in the way-finding map, not chance.
- **What "progress" means in the test:** moved 12 px from where it last made progress, cast, took a page, or its stamina changed (resting to get stamina back counts). A dead or fainted wizard is not judged. The bar is 20 game seconds (1,200 frames), the owner's.
- **Expected:** a living AI wizard acts at least once in 20 seconds (the owner's goal: it acts like a human). If it is genuinely stuck, this is the brain or the nav map (`scripts/brain/`, `scripts/world/world_nav.gd`): read the redesign plan before touching it. If the wizard is in fact doing something the test does not count as progress, say what and the definition is the thing to change (with the owner).
- **State:** open, needs a look by a stronger model. Not triaged: the test has not been proved wrong or right.

### lint/gdlint
- **Found:** 2026-12-06, seed 1, `python tools/test.py lint`.
- **Exact error:** `Failure: 6016 problems found` with gdlint's default rules over `scripts/`.
- **Where:** everywhere. By rule: max-line-length 5,340; class-definitions-order 557; class-variable-name 61; max-returns 20; unused-argument 17; max-public-methods 11; max-file-lines 3; trailing-whitespace 2.
- **Expected:** the owner chose gdlint's default rules and "must pass". The code uses long lines on purpose, so the suite is red on lint until the code is restyled or the owner changes the rule (a `.gdlintrc` turning off line length and definition order would leave about 115).
- **State:** open (owner's decision stands; told twice).

### static/laws_name_no_spell (Step A, the law files)
- **Found:** 2026-12-06, `python -I tests/static/laws_name_no_spell.py` (the scan has no seed).
- **Exact error:** `scripts/spells/elements.gd:190: checks for the spell class SpellEffect`
- **Where:** `scripts/spells/elements.gd:190`: `elif fire is SpellEffect:` inside `Elements.put_out`.
- **Expected:** CLAUDE.md rule 3: a law acts on what a thing IS (wet, burning, groups), never on its class or which spell made it. Put-out should branch on the fire's groups or a method on the fire (`quench`, `end`), not on its class.
- **State:** open. The brain is not involved; this is the owner's script.

### static/american_spelling
- **Found:** 2026-12-06, `python -I tests/static/american_spelling.py`.
- **Exact error:** `scripts/brain/wizard_brain.gd:65: travelling` and `scripts/screens/stroke_preview.gd:90: travelling`
- **Where:** `scripts/brain/wizard_brain.gd:65` (a comment on `goal`, in the brain: not edited here); `scripts/screens/stroke_preview.gd:90` (a comment).
- **Expected:** CLAUDE.md, code style: American spelling everywhere, including comments (`traveling`).
- **State:** open. Two comment words only.

### static/credits_audit
- **Found:** 2026-12-06, `python -I tests/static/credits_audit.py`.
- **Exact error (folders, count of uncredited files):** `art/ 1`, `art/aseprite/ 1`, `art/backgrounds/mountains/ 1`, `art/backgrounds/ocean/ 3`, `art/fx/ 35`, `art/mobs/giant/ 2`, `art/mobs/goblin/ 2`, `art/mobs/knight/ 2`, `art/mobs/sentinel/ 2`, `art/props/ 51`, `art/tiles/ 9`, `art/ui/ 2`, `art/ui/skins/gothic/ 16`, `audio/ 2` (the audio files are `audio/epilogue__blow*`, credited by no event in the Sound table).
- **Where:** `art/CREDITS.md`, its tables. Many art rows describe files in words or with placeholders (`art/fx/fire_<height>`, `fire_bolt_hit`) that the rule in the credits audit does not match as a path.
- **Expected:** CLAUDE.md, art rule 4: every file is credited. Either the rows name the files (the owner's table) or the audit's reading of the table is too strict; the owner decides which.
- **State:** open (owner's file to credit; the audit is strict on purpose: a row covers a file only by a path or an event).

### static/sounds_audit (clipping)
- **Found:** 2026-12-06, `uv run --isolated --with soundfile --with numpy python -I tests/static/sounds_audit.py`.
- **Exact error:** `audio/insect_plague__hurt_3.ogg clips (6 full-scale samples in a row)`; the same for `intro__hurt_3.ogg`, `mob_basic__hurt_3.ogg`, `mob_bone_wizard__hurt_3.ogg`, `mob_dark_wizard__hurt_3.ogg`, `mob_dummy__hurt_3.ogg`, `mob_earth_melee__hurt_3.ogg`, `mob_giant__hurt_3.ogg`, `mob_knight__hurt_3.ogg`, `mob_pyre_wizard__hurt_3.ogg`, `mob_runner__hurt_3.ogg`, `mob_turret__hurt_3.ogg`, `wild_shape__hurt_3.ogg`; and `audio/intro__page.ogg`, `audio/library__page_1.ogg`, `audio/spellbook__page_1.ogg` clip (3 in a row).
- **Where:** the files under `audio/`.
- **Expected:** the chapter's rule: no sound clips (more than 2 full-scale samples in a row). A 3-sample run may be a natural peak; the owner decides whether the rule is right for it.
- **State:** open (the owner's sound files; the sounds were not changed).

### audit/states_test (two tests: all states shown in full; every bubble names a state)
- **Found:** 2026-12-06, seed 1, `tests/audit/states_test.gd` run by hand (not through the runner).
- **Exact error:** `33 states are not shown in full:` with, for each of `mired`, `tangled`, `swallowed`, `slipping`, `shaken`, `smothered`, `heavy`, `breathless`, `drained`, `featherlight`, `skystep`: `not in StatusBubbles.ORDER, so no bubble is drawn for it`, `no name in StatusBubbles.NAMES`, `no tooltip in StatusBubbles.TIPS`. Second test: `1 bubbles name no state: cross is drawn as a bubble but is not a state anywhere`.
- **Where:** `scripts/wizard/body_states.gd` (TABLE: `mired` line 16, `heavy` line 32, `drained` line 34, and the others in the same table) against `scripts/wizard/status_bubbles.gd` (`ORDER` line 10, `NAMES` line 19, `TIPS` line 20). `cross` is in `ORDER` only.
- **Expected:** CLAUDE.md, "A new state needs an icon ..., entries in StatusBubbles.ORDER, NAMES, TIPS and _states, and an entry in BodyStates.TABLE." Every state in the body table is shown with a name and a tip. `cross` is a bubble with no state behind it.
- **State:** open. The test is right about the list. Whether `drained`/`mired` etc. should be shown is the owner's call (the mudslide spell names `mired` in its own code).

### audit/spell_sounds_test (test: every spell has at least one sound)
- **Found:** 2026-12-06, seed 1, run by hand.
- **Exact error:** `3 spells make no sound: Faint: no sounds at all; Frost Bridge: no sounds at all; Sneak: no sounds at all`
- **Where:** `data/spells/faint.tres`, `data/spells/frost_bridge.tres`, `data/spells/sneak.tres` (no `sounds =` line).
- **Expected:** chapter 31, step B6: an empty `sounds` on a spell is a finding. CLAUDE.md: a cast is heard (`Sfx.cue`).
- **State:** open. The owner decides whether these three should have a sound.

### audit/spell_facts_test (strikes and helps)
- **Found:** 2026-12-06, seed 1, run by hand.
- **Exact error:** `Pebble: strikes has the key 'fall', which the spell's comment does not list` and `Adrenaline: helps has the key 'deals', which the spell's comment does not list` and `Adrenaline: helps has the key 'takes', which the spell's comment does not list`.
- **Where:** `data/spells/pebble.tres:18` (`"fall": 760.0`), `data/spells/adrenaline.tres:15` (`helps = {"deals": 1.5, "haste": 10.0, "takes": 0.6}`). The list of keys is the comment block above `strikes`/`helps` in `scripts/core/spell.gd` (lines 40 to 68).
- **Expected:** spell facts live in the data and each key is one the AI reads and the comment documents (chapter 31, B7). Either the comment is missing these keys, or the data has keys nothing documents.
- **State:** open. Either the header in `spell.gd` gets the keys, or the data loses them. Owner's call.

### scene/controls_test (test: no key bound to two actions, except W)
- **Found:** 2026-12-06, seed 1, run by hand.
- **Exact error:** `keys bound to more than one action: Space is bound to jump, let_go`
- **Where:** `project.godot`, the `let_go` action (`physical_keycode":32`, Space) next to the `jump` action (Space is its second key).
- **Expected:** chapter 31, D12: no key is bound to two actions except W (jump and climb). CLAUDE.md names W/Space as jump and says "W at a vine climbs", and does not name Space for hopping off a vine.
- **State:** open. Owner's decision: keep Space for both, or move `let_go` to another key. Not changed here.

### scene/hud_test (test: every status bubble has a tooltip)
- **Found:** 2026-12-06, seed 1, run by hand. The same finding as audit/states_test, from the HUD side.
- **Exact error:** `1 bubbles break the tooltip rule: cross: no tooltip`
- **Where:** `scripts/wizard/status_bubbles.gd` (`ORDER` lists `cross`; `TIPS` has no `cross`).
- **Expected:** CLAUDE.md: a new state needs entries in StatusBubbles.ORDER, NAMES, TIPS.
- **State:** open (see the entry above for `cross`).

### scene/wizard_states_test (test: every state with a public way to put it on shows on the bubbles)
- **Found:** 2026-12-06, seed 1, run by hand (judged with the runner's rules).
- **Exact error:** `2 states do not show: tangled: put on the wizard (tangle), it does not show on the bubbles (the bubbles show []); silenced: put on the wizard (mute), it does not show on the bubbles (the bubbles show [])`
- **Where:** `scripts/wizard/status_bubbles.gd`: no line mentions `tangle` at all (so `tangled` is never shown; the same gap as the audit's `tangled: not in StatusBubbles.ORDER`). The `silenced` bubble is set only from a Silence zone (line 145, `Silence.covers`), not from `mute_time` that `Wizard.apply_debuff("mute", ...)` sets (`scripts/wizard/wizard.gd:850`).
- **Expected:** CLAUDE.md: a state shows as its bubble; a state put on a wizard shows on the wizard.
- **State:** open. The test is right: the bubbles miss these two. Whether `mute` should draw `silenced` is the owner's call (the mute is a cast block, so it may be meant to show).

### scene/match_rules_test (test: every page on the floor is picked up by a wizard that reads it standing under it)
- **Found:** 2026-12-06, seeds 1 and 3, run by hand (judged with the runner's rules).
- **Exact error (seed 3):** `32 of 35 pages could not be picked up: the page at (15312, 3648) was not taken (the wizard holds 0 before and 0 after reading it) ...`; seed 1: `33 of 39 pages could not be picked up` (for example `the page at (13520, 3584) was not taken (the wizard holds 1 before and 1 after reading it)`).
- **Where:** `scripts/terrain/page_pickup.gd` (`is_under`, `take`) and `tests/scene/match_rules_test.gd` (the method: the wizard is placed 20 px above each page, falls 30 frames, then gets one read).
- **Expected:** a page a wizard stands under and reads is taken (CLAUDE.md: the book, Tab, reads the page underfoot).
- **State:** open, a question. A few pages are taken, so the pickup works; whether the rest are unreachable in the world (lying in rock or out of reach) or the test's method is wrong is not known. Not triaged: the owner or a stronger model should check one failing page by eye before deciding.

- **Owner's answer (2026-12-06):** someone should look at one failing page by eye (seed 1, the page at 13520, 3584) before this is called a game bug or a test fault. Still open; the test stays red.

### spells/laws_matrix_test (water against a flame, with its control)
- **Found:** 2026-12-06, seed 1, full runner run.
- **Exact error:** `2 of 6 water spells broke the water law: Bathe: its water wets no point near it (it made 0 water nodes in the room); Geyser: its water wets no point near it (it made 1 water nodes in the room)`
- **Where:** `tests/spells/laws_matrix_test.gd` (the search for a point a spell's water wets, near its water nodes); `scripts/spells/geyser.gd` and `scripts/spells/self_mending.gd`-style caster water (Bathe wets the caster, it makes no water node).
- **Expected:** a water spell's water wets a point near it, and a flame there goes out.
- **State:** open. The matrix counts six water spells (`made_of` has water): four pass with their control; Bathe and Geyser are the two in the error. Bathe's water is on the caster, so the matrix has no water node to meet a flame; this needs a case for a body, which is a test design question. Geyser's water is not found near its node: needs a look at where its water wets. Not a verdict on the game until someone checks by eye.

### spells/spell_effects_test (each spell does something; its applied states show)
- **Found:** 2026-12-06, seed 1, full runner run.
- **Exact error:** nine spells whose data says they apply a state where no one it was cast at (the rival in front, or the caster) showed it: Blizzard (`frozen`), Bramble (`slowed`), Fight or Flight (`confused`), Firewall (`burning`), Geyser (`wet`), Mudslide (`slowed`), Oil Slick (`oiled`), Spore Puff (`slowed`), Vacuum (`choking`).
- **Where:** `tests/spells/spell_effects_test.gd`: the rival stands 110 px in front and no more. Most of these are area or ground spells (a wall, a slick, a cloud, a pull) that reach only where they lie, so a rival standing away from them is never in them.
- **Expected:** each state shows on whoever stands in the spell's reach.
- **State:** open, probably test geometry. The test needs each area spell's reach (its `extent()` or strike point) before it can say a spell misses. Not called a game bug until that is done.

### spells/spell_cleanup_*_test (test fault fixed, not a bar change)
- Three reds in the first run were the test reading too short a time: Tornado keeps its time in `parts` (its `lasts` is 0); Supernova's sun is in `strikes` (after 5.8 s, lives 6.3 s); Cauterize sets its caster alight for `Substances.BURN_SECONDS`. The test now reads those times (`_seconds_of`). The bar is the same: nothing left after the time, unless in `lasting`.
- **Not run here (over 600 frames, per the chapter):** Breathe, Headwind, Vacuum, Hemorrhage, Mud Mask, Obsidian Armor, Decoy, Healing Spring. They are not checked for cleanup yet.

### spells/laws_matrix_test: wind row (Push)
- **Found:** 2026-12-06, seed 1, spells layer.
- **Exact error:** `Push: its wind node reaches no point near it (it made 0 nodes in the room)`.
- **Where:** `scripts/spells/push_zone.gd` (its `winds` node, `blows_at`); `tests/spells/laws_matrix_test.gd` (the 40-frame wait after the cast).
- **State:** closed, test fault. Push's zone lives half a second (`LIFE` in push_zone.gd), and the test looked for it only after a 40-frame wait. The test now looks for the reach every frame while the node lives. Push, Geyser and Bathe now pass (Bathe is judged on the caster: it makes no water node).

### spells/harm_laws_test: Spark on a dry creature
- **Found:** 2026-12-06, seed 1.
- **Exact error:** `Spark: a dry creature in front of it took no harm (the spell did not hit it)`.
- **Where:** `scripts/spells/spark_strike.gd` (strike lands on `SpellTargets.ground_below`, width 26); `tests/support/suite_mob.gd` (a point stand-in, no body shape).
- **State:** open. Jolt passes (wet takes more, dry takes some). Spark at feet level, at 8 px above it and at the stroke's spot all hit nothing. Either the stand-in is outside the strike's hit box or the strike does not reach a creature this way. Needs a look at how a strike chooses bodies.

### spells/spell_effects_* (the seven school files replace spell_effects_test)
- **Found:** 2026-12-06, seed 1. The single effects file timed out at gdUnit's five-minute limit, so it was split by school; the split files are `spell_effects_{fire,water,air,earth,flora,shadow,blood}_test.gd`.
- **Test fault fixed (not a bar change):** the first rival was placed 110 px in front of a fire-side cast, and an oil slick cast there lights at once on the lab's lava (the world's law). Applying spells are now cast on the side with no fire within 260 px; a rival is placed on each spell's own reach (`danger_at`, or the slick's `lies_at`); a rival is given no brain so it does not walk off; a state the spell did not put on (one it already had before the cast) does not count; the state loop is untyped (a typed loop over a freed rival raised engine errors).
- **Fight or Flight:** its outcome is chance (the cast's dice: fight shows `confused`, flight shows `fleeing`), so one run can show only one. Either passes for it.
- **Result, seed 1:** Fire, Air, Blood, Shadow pass. Still red:
  - **Bramble and Spore Puff (game finding):** their data says `slowed`, but their code gives a wizard `tangle` (bramble.gd:84, spore_puff.gd:169); only creatures get `slow`. The test is right to call it red. Open: decide whether the data or the code is right.
  - **Blizzard (game finding, probable):** its data says `frozen` and `slowed`; its code gives a wizard only `slow` (blizzard.gd:77); `frozen` is only for creatures. Open, same question.
  - **Mudslide and Oil Slick (open, test geometry suspected):** the oil row in `oil_and_cloud_laws_test.gd` passes (a slick under a still mob oils it), so a wizard on a slick is not the cause. A probe showed a rival stood still on a laid slick is oiled. The effects file still shows no `oiled` (and no `slowed` for Mudslide), so something in the rival's placement or its reach search is still off. Not called a game bug yet.

### Full runs, 2026-12-06 (seeds 1, 2, 3)
- **Time:** seed 1 224 s, seed 2 226 s, seed 3 229 s (budget 600 s). Reds: seed 1 15 of 70, seeds 2 and 3 16 of 70 (the extra one is a soak).
- **Soak, seeds 2 and 3 (open):** `soak/biome_soak_test[portals]` (seed 2) and `[mountains]` (seed 3): Rival3 makes no progress for 1200 frames, stuck at about (28670, 3516). Same AI-stuck case logged earlier. The AI is not edited here (scripts/brain is off-limits to this job).
- **sounds_audit (open, real):** 15 sounds clip (full-scale samples in a row): `intro__hurt_3`, `intro__page`, `library__page_1`, `mob_*__hurt_3` (13 of them), `spellbook__page_1`, `wild_shape__hurt_3`. Run directly, the audit exits 1 with those lines. The runner's summary shows the wrong reason ("uv: --isolated is a no-op"), because the judge reads the first stderr line. The log has the real lines. Runner reporting fault, open.
- **static/american_spelling (open):** "travelling" at scripts/brain/wizard_brain.gd:85 (and stroke_preview.gd:106 in an earlier run). Not edited (scripts/brain is off-limits).
- **static/resources_exist (open):** `res://data/ai/moves.json` does not exist (scripts/brain/brain_moves.gd:13).
- **static/credits_audit (open):** one uncredited file under art/.
- **Lint (open):** gdlint reports 41 problems.

### Closed after the owner's answers (2026-12-06)
- **Bramble and Spore Puff (game change, owner's decision: match the data):** wizards are now given `slow` (not `tangle`) by `scripts/spells/bramble.gd` and `scripts/spells/spore_puff.gd`, as their data says. Creatures were already slowed. Both effects rows pass.
- **Blizzard (test fault, closed):** the code does slow at once and freezes a body after `CHILL_TO_FREEZE` (5 s) in the snow. The effects test watched too briefly to reach the freeze. The watch now covers the 5 s for spells that apply `frozen`. Blizzard passes.
- **Spark on a dry creature (test fault, closed):** Spark damages only physical bodies that its shape overlaps; the test's SuiteMob is a plain Node2D with no body, so Spark could never hit it. Spark is now judged on a real `scenes/mob.tscn` creature, by the health it loses, after the spawn wait. Both lightning rows pass.
- **Page pickup:** left red by the owner's choice until someone looks at one page by eye.

### Closed in the last round (2026-12-06)
- **Mudslide (game change, owner: "walk slower and be unable to jump"):** a wizard in the mud now gets `slow` (the Slowed bubble) and `sink` (no jump). Before, it got only `sink`, which has no bubble, name or tip, so it showed nothing. The `sink` state still has no bubble of its own; that is a gap to decide later.
- **Oil Slick (test fault):** the effects test cast the slick at a rival standing on the lab's lava side, so it lit at once. An oil slick is now cast on the clear side of the caster and the rival stands there; every other spell keeps the old placement (a rival in front on the facing side), since aimed spells fly that way.
- **Result, all seven school effects files: green (seed 1).**

### Full runs after these changes
- Seed 1: 222 s, 11 of 70 red. Static (4), lint, audits (3), controls, hud, match rules (page pickup, on purpose).
- Seed 2: 211 s, 12 of 70 red. The same 11 plus `soak/biome_soak_test[portals]` (Rival3 stuck).
- Seed 3: 207 s, 12 of 70 red. The same 11 plus `soak/biome_soak_test[mountains]` (Rival3 stuck).
- Still not checked by the cleanup test: Breathe, Headwind, Vacuum, Hemorrhage, Mud Mask, Obsidian Armor, Decoy, Healing Spring.

### Long-lived spells (2026-12-06)
- **New file:** `tests/spells/spell_cleanup_long_test.gd` runs the eight spells the school cleanup files skipped (Breathe, Headwind, Vacuum, Hemorrhage, Mud Mask, Obsidian Armor, Decoy, Healing Spring), with a 2400-frame cap (40 s).
- **Result:** all eight ran, none skipped, all green: nothing they made is left standing after its time unless it is in "lasting".

### Page pickup: closed (test faults, 2026-12-06)
You asked me to work out the page pickup red for myself. Three test faults, no game bug in pages:
1. **Tape seam (`scripts/wizard/wizard.gd`, `tape_in`):** a wizard played its tape once and kept its place (`_tape_at`), so a second tape given to it was never played. Giving a tape now starts it from the first record (a setter resets `_tape_at`). This is a test seam, changed as the job allows. It is why 33 of 39 pages failed.
2. **Pages already in the book:** the book does not take a page it already has (the game's law, `PagePickup.take`). The test now reads only pages the book lacks.
3. **Leftover world:** a world from an earlier test in the same file was still in the tree, and a wizard's read looks at every page in the tree, so it read pages from the old world. The test now frees any old host before it starts.
- **Result:** the match rules file is green (3 of 3, seed 1). The page test covers all 39 pages it can read; the book-held ones are skipped by design.

### Controls: Space bound to let go (closed, game change, owner's decision)
- Space was bound to both jump and let go (`project.godot`). Owner: Space should not be let go. Let go's key is now empty; moving left or right off a vine already lets go (`scripts/wizard/vine_hold.gd`, the sideways check), which is what the owner asked for. Controls test passes.

### Cross bubble: closed (game change, owner's decision: remove it)
- `scripts/wizard/status_bubbles.gd`: "cross" was in the bubble order but nothing ever turned it on, so it was a dead entry with no name, tip or state. Removed from the order. Its icon stays: the spellbook draws it (`scripts/screens/spellbook.gd`).
- HUD test passes. The states audit still fails only on the 30 states not shown in full (logged).

### scene/wizard_death_test (a dead wizard moved 150 px when handed a walk): closed test-side (chapter 32, step 2; owner's choice 2026-12-07)
- Found 2026-12-06 by the reviewer (chapter 32): the exact text `a dead wizard asked to walk right moved -150.2 px with the tape, against -5.4 px settling with none`, seen in a graveyard world whose seed came from `Dice.fresh()` (which one: unknown), state open.
- After step 2 the world comes from the runner's seed, so the test now sees a different world. Run alone (`python tools/test.py --seed N wizard_death`): red on seeds 1, 2, 7, 9 and 10; green on 3, 4, 5, 6 and 8. Run packed with the other scene files: red on seed 3, green on seeds 1 and 2. Packed and alone differ on seeds 1 and 3 (a difference the process causes, not found).
- The numbers in the failures are not the 5 px the test assumes: settling with no tape is -124.7 px, -143.4 px or 135.3 px, so the dead body is still sliding 60 frames after the drain. The walk window (frames 90 to 120) is then the slide going on, so the test is measuring the slide, not the tape. Suspected cause, not verified: a dead body rolls down the graveyard's ground. Whether a dead body should slide that far is the owner's call.
- Later, after the match rules file changed (its person is now found before the brains go off): the full runs, packed, give red on seed 1 and green on seeds 2 and 3; alone, seed 1 is red. The verdict depends on the seed and on what ran before in the process.
- Bar not changed. Status, updated 2026-12-07: closed test-side. The owner chose "wait until the body stops". `scene/wizard_death_test` now waits, in windows of 30 frames, until the dead body moves no more than 1 px in one window (cap 600 frames, then the test fails with "the dead body never came to rest"), then measures the tape with the same bar. Green alone on seeds 1 to 10; the scene layer gives the same verdicts packed and alone on seeds 1 to 3. Whether a dead body should slide that far is still a game question, now outside this test.

### spells/every_spell_test (Supernova and Thunderclap leave flames behind): closed test-side (owner asked the advisor, 2026-12-07)
- The new spell file (chapter 32, step 4) judges each spell's cleanup once, with the rival in front that the state checks need. Supernova and Thunderclap then leave a `body_flames` node (`scripts/wizard/body_flames.gd`) on that rival. The rival stands in the lab's own fire, and a burning body keeps its flames. The node is not one the spell made.
- Without the rival (a probe, restored afterwards) the check passes. Supernova is judged for the first time: the old school files skipped it (over 600 frames), and the long file does not list it.
- Closed test-side: the cleanup check does not count a rival's own body flames for a spell whose old cleanup file had no rival (every spell except Faint and Leech). Those old files could never have counted them, so the bar is the same as before. Faint and Leech had a rival in their old cleanup file, so everything under the rival still counts for them. The skipped nodes were checked with a probe (removed): only `body_flames`.
- Refused: standing the rival clear of fire first. Thunderclap throws the rival 336 px and Supernova 1700 px, so it would land in the lab's lava anyway; and an earlier clear-side placement for all applying spells broke Frostbolt and Water Jet.

### static/resources_exist (`data/ai/moves.json` is missing): fixed 2026-12-07, owner chose to remove the feature
- The loader (`scripts/brain/brain_moves.gd`) and `tools/estimate_moves.py` were removed. The AI uses the same defaults as before (0.5 success, walk 1.0, no waits table, held = as long again). The step log that the estimator read is still written (`move_do.gd`); removing it is a separate job.
- `scripts/brain/brain_moves.gd` reads `res://data/ai/moves.json`. The file is not in the repo and not at HEAD. The brain falls back to `{"waits": {}, "success": {}, "held": []}`.
- `tools/estimate_moves.py` builds the file from recorded matches (its `LOG_FOLDER` argument). Run on an empty folder (2026-12-07), it writes the file anyway, and the output does not match that fallback: it adds `from` and `jump_fit` keys and fills `success` with 0.5 for each move. The brain's fallback for a missing move is also 0.5, so the values would probably play the same, but the file is not the fallback, so it was not kept.
- Open: the owner chooses whether to build the file from their real logs. That changes AI timing. Until then the job stays red.

### static/sounds_audit (16 clipped clips): open, source file is clipped
- 13 files are `*__hurt_3.ogg` and they are byte-identical (one source: `oga/80-CC0-creature-SFX_0/hurt_04.ogg`). The other 3 are byte-identical to one source: `rpg_audio/Audio/bookFlip1.ogg` (`page_1`), for `intro__page`, `library__page_1` and `spellbook__page_1`.
- `tools/prepare_art.py` copies these files with `shutil.copy`: no level change. So the flat tops are in the source recordings, not made by a tool. Nothing in `tools/` can fix it.
- The packs are not on this machine, so the source could not be checked. Open: swap to another variant from the same pack (or a different pack) that is not clipped. That is the owner's choice of sound.

### audit/states_test (10 body states have no name, tip, order slot, bubble trigger or icon): open, owner decision
- The 10 states: mired, swallowed, slipping, shaken, smothered, heavy, breathless, drained, featherlight, skystep. Each is in `BodyStates.TABLE` and none is in `StatusBubbles` (ORDER, NAMES, TIPS, `_states`), and none has an icon in `tools/wizard_parts/status_icons.py`.
- Triggers found: `mired` is `sink_time` (mud), `drained` is `drained_time`, `smothered` is `lungs.smothered`, `heavy` is pace from `obsidian_time`, `featherlight` is the Featherfall state, `skystep` is granted by `rituals.gd` through `grant_air_jump`, which is the same effect as the existing `extra_jump` bubble (a duplicate name).
- Not applied anywhere in the game: `swallowed`, `shaken`, `slipping` and `breathless`. Their only reader is the AI planner (`brain_attack.gd`), and `strikes["states"]` is not applied to a body by any game code. A bubble for them would never light.
- Open, for the owner: which of these should have a bubble at all, the wording of the 10 names and tips, and whether `skystep` should be merged into `extra_jump`. Draft wording, unconfirmed: mired "Move slower\nCannot jump"; drained "Move slower\nCast less\nMove less well"; smothered "Cast a little less"; heavy "Move slower\nFire cannot hurt"; featherlight "Fall slowly"; breathless "Cannot be hurt by lack of breath"; swallowed "Cannot move or cast"; slipping "Less grip when moving"; shaken "Cast less\nMove a little less"; skystep "Jump again in mid-air" (duplicate of extra_jump).

- Update 2026-12-07: `skystep` renamed to `extra_jump` (the chant `volo iterum` now gives the existing Extra jump state). `swallowed`, `shaken` and `slipping` removed: nothing applied them. `breathless` stays (chant `teneo`).
- Sources for the clipped sounds, as named in `tools/prepare_art.py`: `oga/80-CC0-creature-SFX_0/hurt_04.ogg` and `rpg_audio/Audio/bookFlip1.ogg`. Neither was in Downloads on 2026-12-07.
- Update 2026-12-07 (owner's decisions, wording still unconfirmed for the player):
  - `smothered` removed. Vacuum still holds the breath through `lungs.smothered`; the player sees "Holding breath", then "Choking" (existing). Its 5% cast loss was removed from `BodyStates.TABLE` and from the AI's picture (`brain_picture.gd`), so the AI no longer counts that loss.
  - mired: name "Trudging" (owner's choice).
  - featherlight: name "Light as a feather" (owner's suggestion).
  - breathless (the Blessing of the Deep Breath chant): the owner said do not change the chant's name. The state's bubble name is still open: "Holding breath" is already the name of the Vacuum/Golem bubble, so the owner needs to pick.
  - drained: the owner's idea is to fold it into bleeding; not yet confirmed, and it changes the AI.
- Update 2026-12-07: `breathless` removed. The Deep Breath chant (`teneo`) already runs through `Lungs.grant_deep`, the same holding state as underwater, and its bubble is "Holding breath" (the existing `holding` bubble). The unused `breathless` row and the chant's unread `parts` entry were deleted.
- Update 2026-12-07: mired and featherlight now have a name, tip, bubble and icon (drafts, unconfirmed). Icons were drawn by me in `tools/wizard_parts/status_icons.py` (original 9x9 pixel rows, not a redraw). Mired: a boot sinking into mud. Featherlight: an upright feather. Wording: mired "Trudging" (tip "Move slower\nCannot jump"), featherlight "Light as a feather" (tip "Fall slowly"). Still missing: heavy and drained (drained waits on the owner's decision about bleeding).
- Update 2026-12-07 (owner's decisions): `drained` folded into `bleeding`. The walking slow, cast and move losses now apply while a wound is open (`Hemorrhage.on`), not through a separate timer; the AI reads the wound's time left. `heavy` folded into `sturdy`: the Obsidian Armor slow (0.75) is `sturdy` and still applies only while the armor is on, so the golem's own slow is unchanged. The sturdy tip now says "Move slower". The Obsidian Armor state in its data is renamed to `sturdy`.
- Confirmed by the owner 2026-12-07: mired is "Trudging" (tip "Move slower\nCannot jump"); featherlight is "Light as a feather" (tip "Fall slowly").

## Found outside the level work (2026-12-13)

- **`scene/movement_replay_test` failed on seed 3.** The walk runs into a pond there. In the real run the world puts a pond's slow and sink on the person one tick before the copy does (the copy leaves world-applied states to the server, per the test's own comment). Water is not covered by this probe, so the test's world is now pinned to seed 1, which is dry on this walk, and a check fails the test if a pond lies within 400 px of the start. The comparison itself is unchanged. A separate probe for wading (the pond's slow and sink in both paths) is still needed.
- **Body physics differs under tick grouping on a slope landing (open, cause not found; predates the level work, 2026-12-13).** Checked on HEAD: HEAD's code, with the world pinned to 1 and `WIZARD_SEED=2`, gives the same tick-91 position-only gap (0.001465 px). Reproduction: `WIZARD_SEED=2`, with the world's `next_seed` pinned to 1, the test's jump-then-walk tape. At tick 91 the four-ticks-per-frame run differs from the one-tick-per-frame run in position only (0.0015 px; velocity and floor normal match). Ruled out: no node is in the `movers` group in that world, and the AI rivals are more than 3,400 px away. Not ruled out: the cause itself. This matters for Stage 3 rewind and prediction. The pin that exposed it was removed, and the test is back at HEAD. Unpinned, seed 2 passes.
- **Seed 3 pond timing in `scene/movement_replay_test` (open, 2026-12-13).** On seed 3 the walk runs into a pond. The real run applies the pond's slow and sink one tick earlier than the copy (`sink_time`, `slow_time`, largest gap 0.3 s). Pond states are left to the server by design, so the copy does not apply them. Checked 2026-12-13: HEAD's code (the tracked files of HEAD, laid over a copy of the project) fails the same way on seed 3, at tick 65. So this red predates the level work. A pinned world that avoids the pond was tried and rejected: it hides the mismatch rather than fixing it.
- **`network/server_sweep` seed 3, full run (open, 2026-12-13).** Three checks at the start of the batch (`sweep_check`, `:ground`, `:push`) failed with "never reached the waiting room" after 150–178 s. The same job run alone on seed 3 passes (241 s). The likely trigger is the copy refresh at the start of the run, not yet proven. Not retried as a fix: the cause must be found first.

## Duplicate Ignite fireballs in a multiplayer waiting room (open, reported by the owner 2026-12-13)

- **Symptom:** standing still in the waiting room of a networked game, one Ignite cast makes two Fireballs.
- **Evidence:** the owner's game log `net_2026-12-13T21-39-48_w1` holds 20 Fireball spawns for 10 Ignite casts. Each pair spawns about 0.1 s apart at the same spot, and both are removed (`gone`) within about 0.1 s of spawn at that spot. The cast records are one per stroke. Other spells show the same doubling in the same log (Ice Spear 8 for 4 Frostbolts, Flaming Sphere 8 for 4, Thorn 20 for 2 Barbs).
- **Ruled out:** `cast_spawn.gd` is unchanged from HEAD. The level changes in `casting.gd` and `spell_spawner.gd` change cost and effect level, not what is spawned. `tools/run_checks.py cast_check` (two copies, joined to the server) passes all seven variants, including "each cast was spawned here exactly once", so the walking stroke in that check does not reproduce it.
- **Next step:** a standing-still variant of the cast check, with a temporary print in `cast_spawn.gd` `_make` and `_take_predicted` (the spell, the wizard, luck and the tick each side compares). Find the field that differs, fix its cause, add a regression test in the network layer. Do not widen `PREDICTION_MATCH`.
