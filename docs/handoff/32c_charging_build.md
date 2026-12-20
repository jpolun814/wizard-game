# 32c. Building charging (handoff, 2026-12-18; status: planning, batch 6 open)

**Owner, 2026-12-19: keep the 4 s +1 level.** A stroke held 4 s casts one level higher, whatever copies the wizard holds, at the higher cost. This is the build that is in the code now (`scripts/gesture/caster.gd`, `CHARGE_SECONDS`; `Caster.level_for`) and the owner says it works exactly as wanted. The four strength steps (0.5 to 2.0) and the ring plan below are **not** being built. Sections below that describe steps are superseded by this line until they are rewritten.

**Owner, 2026-12-18: the held glow is built (look only: one ring, as thick as the second ring was, grows over the first second and flares when complete; a light in the school colour grows with it). Strength steps and stamina still wait; the owner is deciding two levels (normal, and twice at 3 s) against the four steps below.**

This is the build plan for **charging only**. The design and its reasons are in `32_charging_and_levels.md`. Where this file and that one disagree, **this file wins**: section 4 lists every change to the design, with its date.

**Status: ready to build, once the owner says to start.** Every owner question is answered (batch 6 is in section 6). The rest are defaults, listed in section 7. Nothing is built yet; the parse check passes on the current tree.

**Levels are complete** (owner, 2026-12-18: "I did the levels they're complete. Mark that as done"). Section 15 of `32_charging_and_levels.md` ("After levels") is still empty: no match with levels has been measured.

## 0. Rules for the whole job

- Read `CLAUDE.md` (all of it), `docs/handoff/02_codebase_map.md`, `docs/handoff/09_godot_pitfalls.md`, `docs/handoff/11_network_play.md` and `docs/handoff/29_authoritative_server.md`.
- **Standing order 1 (the AI):** before touching `scripts/brain/`, read the last section of `17_redesign_plan.md` and sections 27 and 27a of `23_movement_planning.md`, and name the plan step in the report. The AI gets no "charge when" rule and no new weight, wait or threshold. Its facts come from spell data and what it can see (doc 28).
- **Rule 3 (nothing in the brain names a spell):** which spells charge is spell data (step C1), never a list in code.
- **Never commit, push or delete** the owner's files unless asked.
- **Randomness:** only through `Dice`. Nothing in `scripts/` calls `randf()`, `randi()`, `pick_random()` or `shuffle()`.
- **Checks.** The test suite was removed on 2026-12-18 (memory `test-suite-removed-2026-12-18`; follow-up issues #81 to #83). So each step's "done when" is: (a) the parse check, `"$GODOT" --headless --path . --quit-after 200` with `grep "SCRIPT ERROR"` (it must print nothing); (b) a windowed screenshot or GIF where the step is visible (`--audio-driver Dummy`, no `--headless`); (c) a scripted scene check where one fits, run as a scene (`Sfx` and `Net` are autoloads and scripts run with `-s` cannot see them). Report that the suite is gone. Do not claim tests passed.
- **Words a player reads** (the rings, pickup text, tooltips) are drafts until the owner confirms them. Show the full list.
- **Sounds:** free and credited (`05_audio.md`). Never make a sound. Propose them to the owner (step C10).
- **Issues:** every bug found goes to GitHub (`gh issue create`), searched first. The charging issue is **#86**. Close it with the build's commit (standing order 7), not before.
- **Defaults:** where the model does not force a change, keep today's behaviour and report the default. Do not ask the owner about it, unless the default changes something the owner would feel (see section 6).

## 1. What the code does today (checked 2026-12-18)

1. **A stroke is read only when every button is up.** `Caster.read` (`scripts/gesture/caster.gd`) appends every cursor sample while any button is down, and `Caster._end` reads the whole stroke on release. Only `Caster.glimpse` reads a stroke while it is held, to show a rival's trail (item 9).
2. **No spell uses a held button after the stroke.** `record.buttons` is read only by `Caster`, `Pen`, `PersonInput`, `Pad` and `InputRecord`. So "hold" is new.
3. **The mask only grows.** A button pressed later joins the school (`Caster.read`: `_active_mask |= held`). So Left, then Right, becomes Terramancy. Default: keep this. The ring colour follows the current school.
4. **Release is "every button up".** A school with two or three buttons ends only when the last one lifts.
5. **The cursor is recorded in the world, with no camera correction.** `scripts/wizard/person_input.gd` appends `_wizard.get_global_mouse_position()` (lines 32 and 113). The screen follows the wizard, so a stroke drawn while walking is bent by the walk. This is human limit 13 in `docs/handoff/18_human_limits.md`. **Owner decided (batch 5): accept it.** Charging while walking bends the shape too.
6. **`InputRecord` has no view centre** (`scripts/wizard/input_record.gd`). Not needed under item 5. The person's screen centre is only in the match log (`person` record: `view_x`, `view_y`).
7. **Spawn point.** Directional spells on the simple effect path leave from `_muzzle(c)`, the staff's gem at release (`scripts/spells/spell_spawner.gd` ~line 93), not from where the stroke began. **Not yet traced:** recipe-based directional spells (`barbs.gd` `_begin(origin)` and others) take their origin from the recipe. Check each one in step C5.
8. **The trail stays lit today.** `Caster._stroke_alpha` is 1.0 while any button is down. The owner keeps it lit while charging (section 4).
9. **`Caster.glimpse` reads a watcher's view of a stroke once, and caches it by `[mask, first point]`** (`caster.gd` ~line 279). So a watcher who saw only the first leg of a long hold keeps that first read until the stroke ends. Today's strokes last under a second, so this rarely mattered. Charging holds last seconds, so it will matter. It is a build note for step C9 (the brain) and for the rivals' read (step C8). Not an owner question.
10. **Stamina regeneration today:** `scripts/wizard/wizard_body.gd` lines 182 to 190. `since_spend` counts up each tick and resets on each spend (`wizard.gd` ~line 645). Regeneration runs once `since_spend` reaches `Wizard.REGEN_DELAY` (1 s), and drawing does **not** block it (`wizard.casting` only changes the pose). So a stroke held for a second today regenerates after its cast's 1 s. **Changed by the owner's batch 6 answer (section 2, item 8).**
11. **The body is layered.** The wizard is several `AnimatedSprite2D` layers (`scripts/wizard/parts_sprite.gd` `_layers`, plus `scripts/wizard/magic_layer.gd`), each with its own shader. The rings must come from **one silhouette**, not one outline per layer. `CanvasGroup` is the candidate (https://docs.godotengine.org/en/stable/classes/class_canvasgroup.html). **Not verified** in this session: whether it can wrap the existing layers without changing the scene tree. Check it in step C4.
12. **The AI's hand.** `Pen` (`scripts/wizard/pen.gd`) draws for `draw_time` and lets go on the last position. `draw_time` comes from `brain.draw_time(spell)` (`scripts/brain/wizard_brain.gd` line 169), which is `BrainStrokes.skilled_stroke`: **each spell's time is taken from recorded people** (`data/ai/human_limits.json`). So the AI already draws each spell at a human speed. `Pen.DRAW_TIME` (0.8 s) is only the default. The AI does not hold the buttons after the stroke yet. `Pen.drop` (a bear, a faint, a death) drops a stroke with no reading, so a bear never charges.
13. **Timing is in ticks.** `Caster.read_lag` already counts ticks. Every time in the charge (the rings, the step time) is counted in physics ticks, so a person, a brain and the server reach the same step from the same input records.

## 2. The charge, as decided

Numbers are starting values to tune. Time is counted in physics ticks: `TICKS_PER_STEP = round(1.0 × Engine.physics_ticks_per_second)`. **The step time is 1 s** (owner, 2026-12-18; design section 3's 0.8 s is superseded).

**The model in one line:** holding the buttons is the charge. The spell is read from the whole stroke at release, as today. The rings show how long the buttons were held, and that sets the strength.

1. **The clock starts when the buttons go down** (owner). Every 1 s of holding adds one ring, up to three. No cap on the hold: the wizard may hold as long as they like, and the strength stops at three rings.
   - **Steps = min(3, floor(ticks held ÷ TICKS_PER_STEP))**. Ticks held are counted the same way in `Caster` (the person) and `Pen` (the AI), so the same records give the same step on every machine.
2. **The cursor is free** (owner). It may move, wander or shake while holding. The stroke keeps being drawn and shown as today, lit. Walking bends it (item 5 of section 1, owner-accepted).
3. **At release, the stroke is read as today** (owner). If it reads as one of the 30 charging spells, the spell is cast at the strength of the steps reached. If it reads as anything else, the spell is cast as today, at today's strength.
4. **Stamina is paid at release**, from the spell read at release (owner). A charge that does not cast costs nothing.
5. **Strength by steps** (design section 3): steps 0 (released before the first ring) 50%; 1 100% (today's strength); 2 150%; 3 200%. This is the factor `F(steps)` = [0.5, 1.0, 1.5, 2.0]. Each level multiplies this per the levels formula (design section 4, rule 8).
   - **What the factor multiplies:** a number that means strength (damage, throw, lift, pull, a count of things, healing) is multiplied by `F`. A count is rounded down, with at least 1 (design section 4, rule 8). A size is multiplied by `sqrt(F)` (design section 4, rule 8). A **time to take effect** is divided by `F` (see Blizzard, step C3).
   - **The effect on casts (from design section 15's medians, button down to cast):** every measured charging spell has a median under 1 s, so **none reaches the first ring by being drawn; each releases at 50% unless it is held for a full second.** These are Barbs (0.2 s), Frostbolt (0.1 s), Pebble (0.2 s), Fire Breath (0.4 s), Spark (0.5 s), Spore Puff (0.4 s), Ignite (0.2 s), Gust (0.2 s), Scythe (0.3 s), Tide Surf (0.4 s), Stonefall (0.6 s), Eldritch Blast (0.8 s), Push (0.8 s) and Insect Plague (0.9 s). This is the largest effect of the change: most of the owner's most-cast spells are now a 50% cast unless held. The owner set the 1 s step (batch 6, Q2) knowing the effect was 50% for quick casts (design section 2).
6. **The rings:** one per step, in the school's colour, with a thin dark border between rings (owner). Each ring **grows outward** over its step's 1 s (owner), so the player sees the charge building. No cue on the cursor.
7. **The breaking blow:** a blow of 6 or more (`Wizard.INTERRUPT_DAMAGE`, applied in `Wizard._interrupt_cast`) ends the stroke with no cast, as today. Nothing is paid, since payment is at release. Confirm in step C6.
8. **Stamina regeneration during a hold: decided** (owner, batch 6 Q1). From the first ring on, a hold stops stamina coming back, for any stroke held that long, whether it charges or not. A stroke held under 1 s regenerates as it does today. Today a hold does not stop regeneration (item 10 of section 1), so this is a change, and it is the owner's.
9. **Movement is normal** while charging (design section 4, rule 6).
10. **The school** is the buttons at the start. A later press joins the mask as today (item 3 of section 1). The ring colour follows the current school (default).
11. **Aim** is today's: a held directional spell goes the way its stroke ran (owner).
12. **What rivals see:** the shape stays lit, so a rival or the AI can read the spell from the trail. The rings show how long the stroke has been held, in the school's colour. **Rings show on every held stroke** (owner, batch 5): a held Breathe or Sneak shows rings too, so a ring is not a sign of a charge.
13. **Non-charging spells** have no steps. Only the 30 spells in design section 9's table charge (step C1).
14. **The AI** (standing order 1): see step C9.
15. **Network:** see step C8.

## 3. Measures (before and after)

Both were run on 2026-12-18 and are the "before" numbers. Neither gates the build.

**The prefix sweep** (`docs/handoff/32_measure/prefix_sweep.gd`). It cuts each spell's picture at its corners and mid-stroke and reads each cut with the game's reader (tolerance 0.20). Run with `"$GODOT" --headless --path . -s docs/handoff/32_measure/prefix_sweep.gd`. **Result (296 cuts, 75 spells):** 92 cuts read as the wrong chargeable spell. The worst: Spore Puff (14 pauses: Glowcap, Great Oak, Liana, Lily Pads, Wild Shape), Pebble (12), Water Jet (11), Barbs (11), Gust (8), Ignite (7), Fire Breath (7), Icicles (6), Scythe (5). **Under section 2, this no longer starts a wrong charge** (nothing is committed mid-stroke). It only shapes what a watcher guesses from a partial trail. After step C1 the sweep must read the `charges` field instead of its own list.

**The stillness measure** (`docs/handoff/32_measure/stroke_stillness.py`). Run with `uv run --isolated --with zstandard python -I docs/handoff/32_measure/stroke_stillness.py`. It reads only `match_*` logs (not the owner's `net_*` logs). **Result (481 logs, 4801 button-held runs):** a still stretch of 0.8 s followed by movement, mid-stroke, happened in 5 runs (0.10%). It measured the withdrawn stillness rule, so it is history; keep it.

**Caveats:** runs include clicks and very short holds, and the logs are one owner's play from before levels.

## 4. Decisions (2026-12-18)

- **Levels:** complete (owner). Not yet measured.
- **The clock starts when the buttons go down** (owner).
- **The cursor is free while holding; walking bends the stroke** (owner, batch 5 Q1). **Supersedes** design section 4.1 (cursor still for 0.25 s, then a read).
- **The stroke is read again at release, as today** (owner). **Supersedes** the frozen stroke of an earlier draft.
- **The cost is paid at release** (owner). **Supersedes** design section 4.1 ("pay at start").
- **Rings grow outward over each step** (owner).
- **The shape stays lit** (owner). **Overrides** design section 4.4 ("rivals see only the school and the rings").
- **Rings on every held stroke** (owner, batch 5 Q2).
- **Rings are one per step, in the school's colour, with a thin dark border** (owner). This answers issue #86's question.
- **Hemorrhage: no code blocks charging.** The shake moves the cursor, and the recognizer decides whether the shape is recognized (owner).
- **Aim is today's** (owner). **Overrides** design section 4.1's rule that the cursor steers a held directional spell.
- **No feedback before the first ring other than the growing ring** (owner).
- **The tutorial lesson waits until after play** (owner). Design section 13 is the plan for later.
- **F1 control to force a step:** default, as levels have one.
- **Stamina stops from the first ring on, for any hold** (owner, batch 6 Q1).
- **Step time 1 s** (owner, batch 6 Q2). It supersedes the 0.8 s in design section 3.

## 5. Build steps

Each step: the files, what to change, and "done when". Steps C1 to C4 can be done first, in order. C8 and C9 need the owner's answers to batch 6 first.

### C1. Which spells charge is spell data

- **Files:** `scripts/core/spell.gd` (the `Spell` class), and the 30 `.tres` files in `data/spells/`. Find each file by its `spell_name` (`grep -l 'spell_name = "Barbs"' data/spells/*.tres`).
- **Change:** add `@export var charges := false` to `Spell`, with a `##` comment saying it marks the spells whose strength grows with the hold (design section 9). Add the line `charges = true` to each of the 30 spells in design section 9's "Spells that charge" table: Barbs, Blizzard, Bramble, Earthquake, Eldritch Blast, Fire Breath, Firewall, Flaming Sphere, Frostbolt, Geyser, Gust, Hailstorm, Icicles, Ignite, Insect Plague, Jolt, Pebble, Push, Rocket Jump, Scythe, Spark, Spore Puff, Stalagmite, Stonefall, Thorn Whip, Thunderclap, Tide Surf, Tornado, Updraft, Water Jet. Do not touch the other 45.
- **Done when:** (a) `grep -l "^charges = true" data/spells/*.tres | wc -l` prints 30; (b) the parse check passes; (c) `docs/handoff/32_measure/prefix_sweep.gd` reads `charges` from the `.tres` (replace its `CHARGES` list with the field) and still prints 92 cuts; if the number changes, say why.

### C2. Steps from ticks held

- **Files:** `scripts/gesture/caster.gd`.
- **Change:** add `const TICKS_PER_STEP` computed as `round(STEP_SECONDS * Engine.physics_ticks_per_second)`, with `const STEP_SECONDS := 1.0` and a `##` note that it is the owner's choice (2026-12-18), tunable after play. Add `var _held_ticks := 0`: set to 0 when the first button goes down (`_begin`), and added to once per `read` tick while `_active_mask != 0`. Add `static func steps_for(ticks: int) -> int: return mini(3, ticks / TICKS_PER_STEP)`. In `_resolve` (or where `info` is built for the cast), add `info["steps"] = steps_for(_held_ticks)`.
- **Done when:** (a) parse check passes; (b) a scene script (`docs/handoff/32_measure/charge_steps_check.gd`, to be written) feeds `Caster.read` a stream of `InputRecord`s with the button held for 0.99 s, 1.00 s, 3.00 s and 10 s, and asserts steps 0, 1, 3, 3; (c) the report lists the values.

### C3. Strength by steps

- **Files:** `scripts/core/spell.gd` (add `static func step_factor(steps: int) -> float` returning `[0.5, 1.0, 1.5, 2.0][steps]`); `scripts/spells/spell_cast.gd` (add `var steps := 0` and `func factor() -> float`); each chargeable spell's script (the list in C1); `scripts/spells/spell_spawner.gd` and the recipes (`scripts/spells/*_spells.gd`) to pass `steps` through.
- **Change:** each chargeable spell multiplies **its strength number** by `c.factor()`, as its growing number is already set from `c.grown(...)` (levels build, `32b` step 5). Counts use `maxi(1, floori(value * factor))`. Sizes use `sqrt(factor)` (C4). **Blizzard is the exception:** its `CHILL_TO_FREEZE` is a time to take effect, so divide it by the factor: quick release (0.5) freezes after 10 s, full (2.0) after 2.5 s. Apply the existing limit (never under 0.25 s) after dividing. Check each of the 30 spells in design section 9 for a time-to-effect and treat it the same way; the list is Blizzard only, unless the check finds another.
- **Done when:** (a) parse check; (b) a scene check casts Barbs at steps 0 and 3 and counts thorns: 2 and 10 (5 × 0.5 rounded down is 2; 5 × 2 is 10); casts Blizzard at steps 0 and 3 and reads its freeze time: 10 s and 2.5 s; (c) a screenshot of Spark at steps 0, 1, 3.

### C4. Size and the rings

- **Files:** the five spells that grow with size (Flaming Sphere, Frostbolt, Ignite, Pebble, Stonefall) and their scripts (`32b` step 5, item 6 for the art); `scripts/wizard/` for the rings (new script `scripts/wizard/charge_rings.gd`, `class_name ChargeRings`, extending `Node2D`, child of the wizard).
- **Size change:** the node's scale is multiplied by `sqrt(factor)`. Check the 2x art covers the smallest size: a quick release is 0.71 × 0.5 = 0.35 of the 2x art, shown smaller, with mipmaps (design section 4, rule 3). It is fine, but say so in the report.
- **Rings:** one silhouette for all of the wizard's layers. First, check `CanvasGroup` (https://docs.godotengine.org/en/stable/classes/class_canvasgroup.html): whether it can wrap `parts_sprite.gd` layers and `magic_layer.gd` without changing the scene tree. If it cannot, stop and tell the owner, because a per-layer outline would ring the hat, robe and staff apart. Draw the rings as one outline in the school's colour, one ring per step, growing outward over its 1 s, with a thin dark border between rings. Check how `Flare` and `Glowcap` stay visible in darkness and copy that. The ring art, if drawn, is by a script in `tools/wizard_parts/` (CLAUDE.md rule 4).
- **Done when:** (a) parse check; (b) a windowed GIF of a wizard holding 0, 1, 2, 3 rings, showing the outward growth and the school colour; (c) a screenshot in darkness.

### C5. Recipe-based directional spells

- **Files:** `scripts/spells/barbs.gd`, `ice_spear.gd`, `fireball.gd` and the other recipe effects; `scripts/spells/spell_spawner.gd`.
- **Change:** for each of the 30 chargeable spells, find where its origin comes from (`c.origin` or `_muzzle(c)`). A directional spell that takes `c.origin` would leave from the press point, not the wizard. Under the owner's model the stroke is read at release, so the press point can be far away after a walk. Decide per spell with the owner if it is not already the muzzle, and report.
- **Done when:** a table in the report, one row per chargeable spell: where it spawns, checked by reading the code. No change without owner agreement if the answer is "press point".

### C6. Breaking blow

- **Files:** `scripts/wizard/wizard.gd` (`_interrupt_cast`, ~line 766; called from `take_damage`, ~line 583).
- **Change:** confirm that a blow of 6 or more during a hold ends the stroke with no cast, and that nothing is spent (payment is at release). Change nothing if it already does.
- **Done when:** a scene check holds a Barbs stroke for 1.2 s, hits the wizard for 6, releases, and asserts no thorn was cast and the stamina is unchanged.

### C7. Stamina during a hold

- **Owner's answer (batch 6, Q1): stop from the first ring on.** In `scripts/wizard/wizard_body.gd` (lines 182 to 190), while the wizard's caster reports a hold with `steps >= 1` (one full second held), do not run `_restore_stamina`. Restart `REGEN_DELAY` on release, as the design says. A hold under one second changes nothing.
- **Done when:** a scene check holds for 2 s and records the stamina, for the chosen answer.

### C8. Network

- **Reading list (required):** `docs/handoff/11_network_play.md`, `docs/handoff/29_authoritative_server.md`, `docs/handoff/28_server_bot_audit.md`.
- **Files:** `scripts/arena/casting.gd` (`spawn_seen`, `casts_to_persons`, `predict`, around lines 67 to 230); `scripts/arena/arena.gd` (`shown_stroke`, ~line 511); `scripts/wizard/wizard_net.gd`.
- **Change:**
  - The steps travel with the cast: `info["steps"]` goes through `spawn_seen` and `casts_to_persons` so a remote machine spawns the right strength.
  - `Casting.predict` computes the same steps from the same ticks held, so a predicted cast matches the server's.
  - Remote rings: the hold's start tick (or the step count) travels next to `shown_stroke` (`arena.gd:511`, `WizardNet.thinned`), so a rival's rings show the same count on every machine.
- **Done when:** (a) parse check; (b) a two-machine check (one host, one client, `--netserver` as the network docs describe): the client's cast shows the same strength number as the host, and the rival's rings match. Report what could not be run here. A two-machine run on this machine is not the owner's network; say so.

### C9. The AI's hand and its reads

- **Reading list (required):** the last section of `docs/handoff/17_redesign_plan.md`; sections 27 and 27a of `docs/handoff/23_movement_planning.md`; `docs/handoff/28_server_bot_audit.md`; `docs/handoff/25_ai_decisions.md` (for measuring a change: `python tools/ai_trial.py`, read its header).
- **Name the plan step** in the report.
- **Files:** `scripts/wizard/pen.gd` (`begin`, `tick`, `drop`); `scripts/brain/brain_hand.gd` (`begin_cast`, ~line 219); `scripts/brain/move_queries.gd` (`draw_time`, line 35); and every read of `strikes_at`, `parts_at` or `cost_at` for the brain's own casts (`grep -rn "strikes\|parts_at\|cost_at" scripts/brain`; the planner reads listed in `32b_levels_build.md` step 10.1: `move_queries.gd` 80 to 95, `plan_spells.gd` 25 and 79, `move_body.gd`, `drag_reads.gd` 49).
- **Change:**
  - `Pen` holds the buttons after its draw time until `ticks held >= steps × TICKS_PER_STEP`, then lets go. The `steps` is a new argument to `Pen.begin`.
  - The brain's candidate actions include "hold for k steps" for each charging spell it could cast. The brain scores each in the same picture as its other choices (`brain_attack.gd`, `brain_places.gd`, the move planner). No "charge when" rule, no new weight.
  - Every read of `strikes_at`, `parts_at` and `cost_at` for the brain's own casts takes the steps it would hold for. Without that, it values a 0.2 s Barbs at double its strength, and its planner plans Rocket Jump, Updraft, Tide Surf, Gust and Push throws at 2x their reach and falls short.
  - **Build note:** `Caster.glimpse` caches the first partial read per stroke (item 9 of section 1). Holds now last seconds, so a watcher can keep a stale read. The fix is to re-read the trail at each ring time, or on each change of the trail. Decide in the build; no owner question.
  - The brain reads rings only as they are drawn. It judges a rival's stroke by its trail and the rings, not by the rival's step state beyond those (doc 28's rule; design section 7).
- **Done when:** (a) parse check; (b) `python tools/ai_trial.py` runs (read its header), and the report says how often the brain holds for steps and at what strength it casts; (c) a windowed GIF of a brain's Barbs hold to one ring.

### C10. Sounds

- **Files:** `scripts/wizard/` (the step), `05_audio.md`, `art/CREDITS.md`.
- **Change:** one free, credited sound per step, a clearer one at the third ring. Find candidates (CC0 first; NOX SOUND Essentials) and **propose them to the owner** before they are used. Never make a sound.
- **Done when:** the owner picks, and the sounds play at the right steps (report that the sound could not be heard here).

### C11. F1 control

- **Files:** `scripts/ui/debug_panel.gd`.
- **Change:** a control to force the steps (0 to 3) for the person's next casts, for testing. Hidden while `Net.online()` is true (the same rule as the levels control: `32b` step 9).
- **Done when:** a windowed screenshot of the panel and one forced Spark at 3 steps.

### C12. Measures and the record

- **Files:** `tools/loop_measures.py` (or a new script in `tools/`); `docs/handoff/32_measure/`.
- **Change:** add the ring measure: the share of casts at each step, and the share released under 1 s, from the `stroke` and `controls` records of the match logs. Port the two scripts in `32_measure/` to `tools/` if the owner wants them kept.
- **Done when:** the script runs on the owner's real matches (the `match_` logs) and the numbers are in section 3 of this file.

### C13. Docs, issues and the owner's design doc

- **Change:** fill in `32_charging_and_levels.md` section 15 ("After levels") when the owner has played a match with levels (step C12 runs on it). Close #86 with the build's commit. Update `16_open_work.md` when the build lands.
- **Done when:** the commit message and the issue close say what was built.

**Not in this build:** the tutorial lesson (design section 13), until after play (owner). It is a later step.

## 6. Batch 6 answers (2026-12-18)

- **Q1, stamina during a hold: stop from the first ring on, for any hold** (owner's answer; the recommended option). Today a hold does not stop regeneration (item 10 of section 1). Known cost, accepted by the owner: a Breathe or Cauterize held for the first full second cannot regenerate while it is drawn. Breathe restores stamina, so it stops working during its own draw until the first ring.
- **Q2, step time: 1 s** (owner's answer, "bump to 1s"; the recommended 0.8 s was not chosen). This supersedes the 0.8 s starting value in design section 3. Eldritch Blast and Push, which sat on the 0.8 s line, are now well short of the first ring, like the other measured charging spells. No measured charging spell reaches the first ring by being drawn alone (section 2, item 5).

## 7. Notes for later

- **Defaults the builder keeps (report them, do not ask):** the ring colour follows the current school (item 10 of section 2); a non-charging spell casts at today's strength (item 3 of section 2); the breaking blow casts nothing (item 7 of section 2); the F1 control (step C11); a press that adds a button joins the mask (item 3 of section 1); the words of the rings and any tooltip stay drafts until confirmed.
- Hemorrhage: no code (decided).
- The AI's reads of rivals' levels (the brain never reads a rival's ledger; doc 28's rule). Rival charge steps are read from the rings and the trail only.
- Design section 13 (the tutorial lesson): later, after play.
- `Caster.glimpse`'s cache (step C9, build note).
