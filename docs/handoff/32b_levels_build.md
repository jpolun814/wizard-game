# 32b. Building spell levels (handoff, 2026-12-13)

This is the step-by-step build for **spell levels only**. The design, and the reasons for it, are in `32_charging_and_levels.md`; read sections 1, 2, 5, 6, 9 and 14 of it first. **Charging is not part of this build.** It gets its own handoff after the owner has played levels. Don't add anything for charging: no `step_factor`, no outline, no hold detection.

Written for a small model. Follow the steps in order. Every step says which files to touch, what to change, and how to know it's done. When something isn't covered here, stop and ask the owner one clear question. Don't guess.

## 0. Rules for this whole job

- **Read first:** `AGENTS.md` (all of it), the test chapters (removed 2026-12-18), and `02_codebase_map.md`.
- **Never commit, push or delete** the owner's files unless asked. No `git checkout .`, no `git reset --hard`, no `git clean`.
- **After each step:** run the test suite (removed 2026-12-18). At the end, run the full the test suite (removed 2026-12-18). Report what's red and why. Don't loosen a test or add a wait to make it pass.
- **After adding a `class_name` or any art:** run `"$GODOT" --headless --path . --import`. Then check that everything parses with `"$GODOT" --headless --path . --quit-after 200` and grep the output for `SCRIPT ERROR`. `$GODOT` is set in `AGENTS.md`.
- **Randomness:** every random choice comes from the world's seed. Read the top of `scripts/core/dice.gd` and `tests/static/dice_only.py` (removed 2026-12-18) first, and roll the way they allow. `Pages.allotment` already does this for pages; follow its pattern. Never call `randf()`, `randi()`, `pick_random()` or `shuffle()` directly.
- **Checkpoints:** when a step says to stop for the owner, carry on with the steps after it that don't depend on the answer, and come back to finish once they answer. Never sit idle.
- **Player-facing words:** the floating "Stonefall 4" text and the seal tooltip lines are drafts. Show the owner the full list before calling them final (`AGENTS.md`, "Player-facing words").
- **The AI (`scripts/brain/`):** standing order 1 applies. Before changing any file there, read the last section of `17_redesign_plan.md` and sections 27 and 27a of `23_movement_planning.md`, and write in your report which step of the plan your change is. No new hand-set weights, waits or thresholds.
- **Fail openly:** say what you couldn't check.

## 1. The measurement tool (before any game change)

**Why:** to compare play before and after levels.
**Source:** the scripts in `docs/handoff/32_measure/` were written for this study. `loop_stats.py` makes `rows.jsonl`; `summarize.py` and `pass2.py` to `pass5.py` read it, plus the logs.

1. Make one script, `tools/loop_measures.py`, from them. It takes the logs folder (default `%APPDATA%/Godot/app_userdata/wizard-game/match_logs`) and prints the measures listed in `32_charging_and_levels.md` section 10.
   - Run it with `uv run --isolated --with zstandard python -I tools/loop_measures.py`.
   - It keeps only the worlds that are `match_*`, have `world == "World"`, have a `person` wizard, 20 or more `key` records, 30 s or more of play, and at least one `brain` wizard.
   - It must print two groups: all such worlds, and the worlds with 7 AI.
2. Add one more measure: how many level-ups a person got per world. It counts `page` records whose page the person already had, or reads the new `levels` field of the `book` record (step 4.6).
3. Run it once and paste the output into a new section 15 of `32_charging_and_levels.md`, titled "Before levels".

**Done when:** the numbers match `32_charging_and_levels.md` section 1 within rounding: 98 worlds, the owner fell 3 times, 88% of looted pages never cast, and so on. New matches played since 2026-12-13 may shift them a little; say so in the report.

## 2. Make spell data match the game (code is truth)

The owner decided (2026-12-13) that **what the game does** is the base. Where a spell's `.tres` disagrees with its script, fix the `.tres`.

1. Known disagreements:

| Spell | `.tres` today | Script | Fix in the `.tres` |
|---|---|---|---|
| Barrier | `cover_lasts = 5.0` | `CasterSpells.BARRIER_SECONDS = 6.0` | 6.0 |
| Eclipse | `cover_lasts = 5.0` | `Eclipse.LIFE = 6.0` | 6.0 |
| Smoke Screen | `cover_lasts = 11.0` | `SmokeScreen.LIFE = 12.0` | 12.0 |
| Fight or Flight | `states` confused and fleeing `3.0` | `FightOrFlight.SECONDS = 6.0` | 6.0 |
| Thunderclap | `throw = 336.0` | `Thunderclap.KNOCK = 560.0` | leave it (below) |

2. **Already checked (2026-12-13):**
   - **Thunderclap: leave the data at 336.** The game throws 560 at the middle and less toward the edge. The AI (`brain_attack.gd` `_thrown`) uses `throw` as the throw it expects on average, so 336 is a deliberate average, not a mistake.
     - Each level grows both by the same 7%: the script's `KNOCK` by 40 and the data's `throw` by 24.
     - Put `"knock": 40` in `levels` for the game, and map the data's `throw` to `"throw": 24` through `levels_strikes` (step 5, item 7).
   - **Fight or Flight: fix the data to 6.0.** `FightOrFlight.SECONDS` (6.0) is how long the rage or fear holds (`fight_or_flight.gd:53-61`). The data's 3.0 for the confused and fleeing states is simply wrong.
3. Then compare every other spell the same way: each number in the `.tres` (`strikes`, `helps`, `heal`, `blows`, `lasts`, `cover_lasts`, `absorbs`) against the constant in its script. The list of scripts and constants is in step 5. Fix plain disagreements, and list anything unclear for the owner.

**Done when:** the tests touching these spells pass, and your report lists every number changed and every number left with its reason.

## 3. The ledger counts copies

**File:** `scripts/core/ledger.gd`

1. `pages` stays a Dictionary, but its values become **copy counts (int)** instead of `true`. Its keys are unchanged, so every `ledger.pages.keys()`, `ledger.pages.size()` and `for page in ledger.pages` still works.
2. `learn(page)` adds 1: `pages[page] = int(pages.get(page, 0)) + 1`.
3. `Ledger.of(starters)` and `learn_all()` set each page to 1.
4. New `func copies(page: String) -> int`: returns `pages.get(page, 0)`, the real count, or 1 when `everything` is true. It never reads `test_levels`.
5. New `func level(page: String) -> int`: returns `maxi(1, copies(page))` for a known page and 0 for an unknown one. **Level = copies.**
6. New `var test_levels := {}` (page → level), used only by the F1 control (step 9). When it holds the page, `level()` returns that value (`copies()` doesn't). Setting it bumps `version` (item 7). It's for one machine only: in network play it would make machines disagree, so F1 level setting is off whenever `Net.online()` is true (`scripts/core/net.gd:222`: true only while hosting or in a network game; playing alone is offline). `test_levels` applies **only to pages the ledger knows**: `level()` stays 0 for an unknown page whatever `test_levels` holds, so F1 can never hand a wizard a spell it doesn't have.
7. **Change counter:** add `var version := 0`, which every `learn()` bumps. Three AI caches treat `ledger.pages.size()` as "the book changed": `brain/brain_goals.gd:652-653`, `brain/move_do.gd:277` and `move_do.gd:426`. A level-up doesn't change the size, so switch all three to `ledger.version`. Check `brain/wizard_brain.gd:433-436` (`pages.size() == _pages_noted`) the same way.
8. Search for every place that writes `ledger.pages[...] = true`, or reads the values as booleans: `grep -rn "pages\[" scripts tests`. Fix each one.
9. Chants: `learn` still counts them, but nothing reads a chant's level.

**Done when:** a new unit test, `tests/unit/ledger_copies_test.gd` (removed 2026-12-18), passes. It checks that learning a page 3 times gives `level() == 3`, that `of()` gives level 1, that an unknown page has level 0, that the waiting-room ledger gives 1, and that `test_levels` overrides. (the test chapter went 2026-12-18.)

## 4. Picking up and dropping copies

1. **`scripts/terrain/page_pickup.gd`:**
   - `gives(ledger)` is true when the pickup holds **any** page and `ledger.everything` is false. Known pages now give a level.
   - `take(ledger)` calls `ledger.learn(each)` for **every** page in the pickup (`spoils`, or `[page]` when `spoils` is empty), not just the new ones. Keep the `MatchRecorder.event(... "page" ...)` record for every page read. Call `Library.record_page` only for a page that was new to the ledger.
   - For each spell whose level rose (it was already known before the read), float one line over the reader: the spell's name and new level, for example "Stonefall 4". Use the existing `FloatText.spawn`, in the spell's school colour (`SpellData.SCHOOL_COLORS`), with one line per spell however many there are, each line stacked 18 px above the last so none overlap. A spell learned for the first time gets no line. Draft wording: show the owner.
   - **Mirage:** it already shows a page of any spell at random (`Mirage.conjure`). The owner wants that kept (2026-12-13), so a fake of a spell you already know now tempts too. Don't change it.
   - **A Mirage never gives a level.** `Mirage` extends `PagePickup` and already overrides `gives` (`mirage.gd:37`) and `take` (`mirage.gd:57`); touching it only reveals the trick. Leave both overrides as they are, and add a test that a Mirage of a known spell raises no level.
   - `new_pages()` and `new_in()` are what the AI remembers about a page (`SeenPage`, `Sighting`). Leave them meaning "pages new to this ledger", because the AI's own change is step 10.
2. **`scripts/arena/world_pages.gd` `drop(wizard)`:** a fallen wizard's spoils hold every copy. Build `held` by adding each page `wizard.ledger.copies(page)` times. Test levels set from F1 aren't dropped. `lay_spoils` and `Net.send` already pass the list along, and repeats are fine.
3. **Counting spoils:** reading a pile with 20 Stonefall pages raises Stonefall by 20.
4. **Network (must be done before step 5).** Read `11_network_play.md` and `29_authoritative_server.md`. The dedicated server predicts casts and rewinds them, so every machine must agree on every wizard's copy counts; if they don't, cost and effect will differ between client and server and casts will roll back.
   - Find every place a ledger is changed on one machine and told to another (page reads, spoils, starting ledgers, late joiners' catch-up snapshot).
   - Make sure each one carries the counts, not just page names.
   - Write a net test, following the existing ones in `tests/` (removed 2026-12-18) (`grep -rln Net tests`), that reads a stack on one machine and checks the other machine's ledger has the same counts.
5. The tooltip and seal in the spellbook come in step 7.
6. **`scripts/ui/match_recorder.gd`:** the `book` record (around line 480) gets a new field, `levels`, a Dictionary of page → copies. Update the record list in the file's top comment.

**Done when:** the net test passes, and a test, `tests/scene/levels_pickup_test.gd` (removed 2026-12-18), passes. It checks that:
- picking up a 3-copy fan of a known spell raises its level by 3;
- a fallen wizard's spoils hold every copy;
- a page known before reading no longer stops the pickup.

## 5. Levels change what spells do

**The rule:** `value = base + step × (level − 1)`. `base` is today's number in the script, and `step` comes from `32_charging_and_levels.md` section 9. Things counted in whole numbers (thorns, attacks stopped, bites) step by whole numbers.

1. **`scripts/core/spell.gd`:** add `@export var levels := {}`. Its keys are the names in the "key" column below, and its values are the steps.
   - **What a step value means:** a number is a flat step per level. A String ending in `%` (for example `"10%"`) is that share of the base per level, so `"10%"` on a base of 30 is +3 a level.
   - Add `func grown(key: String, base: float, level: int) -> float`, which returns `base + step × (level − 1)`, with `step` worked out as above (0 when the key is missing).
   - Add `func grown_int(key: String, base: int, level: int) -> int`, which returns `roundi(grown(key, float(base), level))`. Use it **only for counts** (Barbs' thorns, Crimson Veil's blows, Insect Plague's insects); their steps are whole numbers. Wild Shape's `STAMINA` is damage the bear can take, a float: use `grown`.
   - **Rounding rule for damage and healing** (`take_damage(amount: int, ...)` takes whole numbers):
     - An effect that hits **once** (Spark, Scythe, Eldritch Blast, Jolt, Ignite, Pebble, Supernova, Great Oak's crush, Stonefall) deals `roundi(grown value)`.
     - An effect that hits **again and again** (Fire Breath, Firewall, Bramble, Icicles, Stalagmite, Hailstorm stones, Hemorrhage, Flytrap bites, Vacuum, Raise Dead's skeleton) keeps a `var _owed := 0.0` per target. Each hit adds the grown value, deals `floori(_owed)`, and keeps the rest.
     - So Fire Breath at level 2 (3.3 a tick) deals 3, 3, 3, then 4: over time the full +10%.
     - Healing (`gives`) is already a float; pass it through unchanged.
2. **`scripts/spells/spell_cast.gd`:**
   - Add `var level := 1`.
   - In `SpellSpawner.spawn(spell: String, ..., caster_node)` (called only from `Arena.spawn_spell`, `arena.gd:475`), set `cast.level = maxi(1, caster_node.ledger.level(spell))`. Use 1 when `caster_node` is null or not valid, or has no `ledger`; likenesses, tests and the lab may cast without one.
   - Add `func grown(key: String, base: float) -> float` and `grown_int(key, base)`, which call the spell's versions with `level`.
3. **In each spell:** the number that grows is set from `c.grown(...)` when the spell is made.
   - Where a script uses a `const`, add a `var` with the same meaning (for example `var harm := HARM`). Use that var everywhere the const was used inside the script, and set the var in the recipe (`scripts/spells/*_spells.gd`) or in `setup()` from the cast.
   - Keep the `const` as the base. **Never change the base number itself.**
4. **Stamina cost:**
   - `scripts/arena/casting.gd` calls `spell_data.cost_for(info)` at lines ~90 and ~127. Multiply its result by `maxf(0.0, 1.0 - 0.02 * (level - 1))`, where `level` is the caster's level in that spell.
   - Add `func cost_at(info: Dictionary, level: int) -> float` to `Spell` and call it there.
   - The AI's own cost guesses (`brain/brain_hands.gd`, `move_plan.gd`, `move_world.gd`, `plan_spells.gd`) are covered in step 10.
5. **Numbers kept in `parts` (read once at load).** Many motion numbers aren't constants: they live in the spell's data (`Spell.parts`) and are read once into a `static var` through `Motion.of`, `Motion.number` or `Spell.among`. The AI reads the same `parts` (see the top of `scripts/spells/motion.gd`), so the game and the AI can't disagree. The ones a level grows:

| Static var | File | What grows |
|---|---|---|
| `shove` | `push_zone.gd` | `throw` `speed` (1120) |
| `wind` | `gust.gd` | `throw` `speed` |
| `fling` | `tornado.gd` | `throw` `speed` |
| `jet` | `geyser.gd` | `throw` `speed` |
| `lift` | `updraft.gd` | `lift` strength |
| `drive` | `rocket_jump.gd` | `drive` speed |
| `ridden`, `shoved` | `tide_surf.gd` | every part's `for` only (wave size is the `HEIGHT`/`LENGTH` consts) |
| `form` | `golem_form.gd` | `body` `for` (10 s) |
| `obsidian_seconds` | `wizard.gd` | `state` `for` (20 s) |
| `seconds` | `featherfall.gd` | `state` `for` |
| `seconds` | `lily_pads.gd` | `floor` `for` |
| `melt_seconds` | `scenery/ice_sheet.gd` | Frost Bridge `slick` thaw time |
| `pit` | `sinkhole.gd` | `pit` depth |

   **How:**
   - Add `func parts_at(level: int) -> Array` to `Spell`. It returns a deep copy of `parts` (`duplicate(true)`) with each number named in `levels` grown.
   - **How a parts key in `levels` is read:**
     - `"<do>.<key>"` (for example `"throw.speed"`) means: in every part with a `does` entry whose `do` is `<do>`, grow that entry's `<key>`. If the entry has no `<key>`, grow the part's own `<key>` instead; `"state.for"` grows the part's `for`.
     - A bare `"for"` grows every part's `for`.
     - Any other key (`harm`, `seconds`, `height` and so on) is not a parts key; it's read by `grown()` in the effect.
   - Add `Motion.of_level(spell_name, term, level)` and `Motion.number_level(...)`, which read from `parts_at(level)`.
   - Keep each `static var` as the level-1 value for anything that has no caster. Each effect sets an **instance** var from `Motion.of_level(..., c.level)` when it is made, and uses that var everywhere the static was used inside it.
   - For the wizard's own states (Golem, Obsidian Armor, Featherfall), the recipe passes the levelled number to the call (`raise_obsidian(c.caster, seconds)` and so on) instead of the static.
   - **Don't change the numbers in `parts` themselves.**

6. **The per-spell keys** (from section 9 of the design; "today" is the script constant):

| Spell | Where | Key: step |
|---|---|---|
| Barbs | `barbs.gd` `COUNT` (5) | `count`: 1 |
| Blizzard | `blizzard.gd` `CHILL_TO_FREEZE` (5.0) | `chill_to_freeze`: −0.25 (never under 0.25) |
| Bramble | `bramble.gd` `DAMAGE` (8) | `damage`: 1 |
| Earthquake | `earthquake.gd` `KNOCK` (160) | `knock`: 16 |
| Eldritch Blast | `eldritch_blast.gd` `HARM` (16) | `harm`: 2 |
| Fire Breath | `fire_breath.gd` `DAMAGE` (3 a tick) | `damage`: 0.3 |
| Firewall | `firewall.gd` `DAMAGE` (2 a tick) | `damage`: 0.25 |
| Flaming Sphere | `flaming_sphere.gd` `BURN` (10), `RADIUS` | `burn`: 1, `size`: 0.03 |
| Frostbolt | `ice_spear.gd` `SLOW_SECONDS` (2.0) | `slow_seconds`: 0.25, `size`: 0.03 |
| Geyser | `parts` throw: `speed` 1000, `creatures` 820 (see item 5 (`parts`)) | `throw.speed`: 60, `throw.creatures`: "6%" |
| Gust | `parts` throw: `speed` 434, `creatures` 217, `things` 248 (see item 5 (`parts`)) | `throw.speed`: 30, `throw.creatures`: "7%", `throw.things`: "7%" |
| Hailstorm | `hail_stone.gd` `HARM` (5) | `harm`: 0.5 |
| Icicles | `icicle.gd` `DAMAGE` (6) | `damage`: 0.5 |
| Ignite | `fireball.gd` `HARM` (5) | `harm`: 0.5, `size`: 0.03 |
| Insect Plague | `insect_plague.gd` `INSECTS` (16) | `insects`: 2 (+10%, rounded up) |
| Jolt | `jolt.gd` `HARM` (14) | `harm`: 1.5 |
| Pebble | `pebble.gd` `HARM` (5) | `harm`: 0.5, `size`: 0.03 |
| Push | `parts` throw: `speed` 1120 (see item 5 (`parts`)) | `throw.speed`: 60 |
| Rocket Jump | `parts` drive: `speed` 600 (see item 5 (`parts`)) | `drive.speed`: "5%" |
| Scythe | `scythe.gd` `HARM` (45) | `harm`: 4 |
| Spark | `spark_strike.gd` `DAMAGE` (30) | `damage`: 3 |
| Spore Puff | `spore_puff.gd` `MAX_SPREAD`, `MIN_SPREAD` (the cone's width) | `spread`: "10%" (both) |
| Stalagmite | `stalagmite.gd` `DAMAGE` (6) | `damage`: 0.5 |
| Stonefall | `boulder.gd`: damage from fall speed (about 30 on landing), `RADIUS` 18 | `harm`: "10%" (multiply the damage dealt by the grown factor), `size`: 0.03 |
| Thorn Whip | `thorn_whip.gd` `HARM` (8), `YANK` (950) | `harm`: 1, `yank`: 60 |
| Thunderclap | `thunderclap.gd` `KNOCK` (560), `DAZE` (4.0) | `knock`: 40, `daze`: 0.25 |
| Tide Surf | ride and wave time: every part's `for` (2.5, see item 5 (`parts`)); wave size: `tide_surf.gd` `HEIGHT` (44), `LENGTH` (150) consts | `for`: "10%", `height`: "10%", `length`: "10%" |
| Tornado | `parts` throw: `speed` 800, `aside` 560 (see item 5 (`parts`)) | `throw.speed`: 50, `throw.aside`: "6%" |
| Updraft | `parts` lift: `speed` 420, `pull` 2700 (see item 5 (`parts`)) | `lift.speed`: "5%", `lift.pull`: "5%" |
| Water Jet | `water_jet.gd` `PUSH` (760) | `push`: 50 |
| Adrenaline | `WizardStatus.grant_adrenaline(c.caster, 10.0)` in `caster_spells.gd` | `seconds`: 1 |
| Barrier | `CasterSpells.BARRIER_SECONDS` (6.0) | `seconds`: 0.5 |
| Bathe | none | none (only the cost drops) |
| Black Hole | `black_hole.gd` `PULL` (4500) | `pull`: 300 |
| Breathe | `SelfMending.breathe` (+3 a second) | `gives`: 0.3 |
| Cauterize | `SelfMending.cauterize` (+55) | `gives`: 5 |
| Crimson Veil | `Wizard.VEIL_BLOWS` (2), set in `_crimson_veil` | `blows`: 1 |
| Dancing Lights | data `helps.light` (25 s, read at `dancing_lights.gd:35`); each light's `LIGHT_RADIUS` (150, `dancing_lights.gd:63`, copied into `var light_radius`) | `seconds`: 2.5, `light`: "10%" (grows `light_radius`; the glow follows it) |
| Decoy | `decoy.gd` `SECONDS` (24) | `seconds`: 2 |
| Eclipse | `eclipse.gd` `LIFE` (6.0) | `seconds`: 0.5 |
| Faint | data `states.unconscious` (4.0), set in `aimed_spells.gd` `_faint` | `seconds`: 0.25 |
| Featherfall | `parts` state `for` (15 s, see item 5 (`parts`)) | `state.for`: "10%" |
| Fight or Flight | `fight_or_flight.gd` `SECONDS` (6.0) | `seconds`: 0.25 |
| Flare | `flare.gd` `LIGHT_RADIUS` (380) | `light`: 20 |
| Flytrap | `flytrap.gd` `BITE_DAMAGE` (8 a bite, `BITES` 3) | `bite`: 0.67 (3 bites ≈ +2 a level; see the rounding rule) |
| Frost Bridge | both parts' `for` (30 s on water, 25 s on ground; read by `ice_sheet.gd` and `terrain/pond.gd`; see item 5 (`parts`)) | `for`: "10%" |
| Glowcap | data `helps.light` (60 s), `helps.reach` (300) → `var light_radius` (`glowcap.gd:19`) | `seconds`: 5, `reach`: 15 (grows `light_radius`) |
| Golem | `parts` body `for` (10 s, see item 5 (`parts`)) | `body.for`: 1 |
| Great Oak | `great_oak.gd` `CRUSH_DAMAGE` (35) | `crush`: 3 |
| Headwind | `headwind.gd` `SHOT_PACE` (0.4: the share of speed shots keep) | `shot_pace`: −0.02 (never under 0.1) |
| Healing Spring | `healing_spring.gd` `GIVES` (2.0) | `gives`: 0.2 |
| Hemorrhage | `hemorrhage.gd` `HARM` (5) | `harm`: 0.5 |
| Hex | `hex.gd` `BONUS` (1.5) | `bonus`: 0.05 (no cap) |
| Hunter's Mark | `hunters_mark.gd` `SECONDS` (20) | `seconds`: 2 |
| Ice Prison | `ice_prison.gd` `FREEZE_SECONDS` (4.0) | `seconds`: 0.25 |
| Immortal Snail | none | none (only the cost drops) |
| Leech | `leech.gd` `SHARE` (0.5) | `share`: 0.05 (never over 1.0) |
| Liana | none | none (only the cost drops) |
| Lily Pads | `parts` floor `for` (8 s, see item 5 (`parts`)) | `floor.for`: "10%" |
| Mirage | `mirage.gd` `LIFE` (30) | `seconds`: 3 |
| Moonbeam | data `helps.light` (30 s); `var light_radius` = data `helps.reach` (`moonbeam.gd:19`) | `seconds`: 3, `light`: "10%" (grows `light_radius`) |
| Mud Mask | `SelfMending.mud_mask` (+2 a second) | `gives`: 0.2 |
| Mudslide | data `states.mired` (2.0) | `mired`: 0.2 |
| Obsidian Armor | `parts` state `for` (20 s, see item 5 (`parts`)) | `state.for`: 2 |
| Oil Slick | `oil_slick.gd` `LIFE` (60) | `seconds`: 5 |
| Raise Dead | `PlacedSpells.RAISED_HEALTH` (50); the skeleton's hit is `data.damage` from the shared `data/mobs/basic.tres` (8), read at `mob.gd:813-820` | `health`: 5, `harm`: 1. The data is shared by every basic skeleton, so **don't change it**: give `Mob` a `var hit_bonus := 0` added to `data.damage` at those three lines, and set it on the raised skeleton only |
| Shadow Step | the longest step (data `strikes.reach` 300; the stroke's `size_from` STEP_LENGTH) | `reach`: 30 |
| Silence | `silence.gd` `LIFE` (12) | `seconds`: 1 |
| Sinkhole | `parts` pit `deep_least` 56, `deep_most` 120 (see item 5 (`parts`)) | `pit.deep_least`: "10%", `pit.deep_most`: "10%" |
| Smoke Screen | `smoke_screen.gd` `LIFE` (12) | `seconds`: 1 |
| Sneak | none | none (only the cost drops) |
| Stone Wall | `stone_wall.gd:33` health `_length * 0.45` | `health`: "10%" |
| Supernova | `supernova.gd` `EXPLODE_DAMAGE` (45) | `damage`: 4 |
| Vacuum | `Lungs.DROWN_RATE` (3 a second; see the note below) | `harm`: 0.5 |
| Wild Shape | `WildShape.STAMINA` (1.0) | `stamina`: 2 |

   - **Notes on single rows:**
     - Frost Bridge: the water ice is thawed by `terrain/pond.gd` (~line 555), and the ground ice by `ice_sheet.gd` `melt_seconds`. Both must take the levelled `for` from the cast.
     - Stone Wall: multiply the health by `grown("health", 1.0)` (so `"10%"` gives 1.1 at level 2).
     - Stonefall: multiply the damage the rock deals by `grown("harm", 1.0)`.
     - Vacuum: the 3-a-second harm is `Lungs.DROWN_RATE` (`scripts/wizard/lungs.gd:12`). Drowning in water uses the same number, and that is a law of the world, so **don't change `DROWN_RATE`**. When Vacuum smothers someone (`vacuum.gd:37`, `target.lungs.smother(true)`), it hands `Lungs` its own rate (`3 + 0.5 × (level − 1)`) for as long as the smothering lasts. Water drowning stays at 3.
   - **Limits:** apply them in the effect code, right after `grown()`: Blizzard's `chill_to_freeze` never under 0.25, Headwind's `shot_pace` never under 0.1, Leech's `share` never over 1.0. No other number has a limit.
   - **Insect Plague** steps by 2 insects (the design says +10% of 16 = 1.6; insects are whole).
   - **Size:** a level grows these spells' picture and hit area by `1 + 0.03 × (level − 1)`: Flaming Sphere, Frostbolt, Ignite, Pebble and Stonefall. Set the node's `scale` and their `RADIUS`/`half` by the same factor.
   - **Art (owner, 2026-12-13): redraw at 2x now.** Enlarged pixels are the look the owner dislikes, so this build redraws these spells' art at **twice** today's size, and each sprite is shown scaled down. At level 1 it shows at today's size: `scale = 0.5 × size factor`.
     - **Ignite:** `fire_bolt` and `fire_bolt_hit`, from `tools/make_spell_art.py`.
     - **Frostbolt:** `ice_shard` and `ice_shard_hit`, from `tools/make_spell_art.py`.
     - **Pebble:** `pebble.png`, from `tools/make_shot_art.py`.
     - **Flaming Sphere:** `sun.png`, from `tools/make_sun_art.py`.
     - Add a size parameter to each tool script. Keep today's output, and write the 2x versions beside it with an `_x2` suffix. Redraw at 2x as fresh pixel art: **no upscaling of the 1x picture.**
     - Load the `_x2` files in the effect, set `texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS`, and turn on mipmaps in each PNG's import settings (`mipmaps/generate=true` in its `.import`). Then run the import.
     - Update `art/CREDITS.md`.
     - **Stonefall's rock** is built in code from the tile art (`RockArt.boulder(earth, RADIUS, ...)`, `boulder.gd:96`). Build it at the grown radius directly; it needs no scaling.
     - `PixelFx.square_frames(name, 16.0, ...)` picks the strip by size. Read `scripts/fx/pixel_fx.gd` and follow its own way of loading a bigger strip.
     - **Screenshots:** take Ignite, Frostbolt, Pebble, Flaming Sphere and Stonefall at levels 1, 10 and 20 with a window, and put them in the report. Level 1 must look the same as today.
7. **The AI's facts:** add `func strikes_at(level: int) -> Dictionary` to `Spell`. It returns a deep copy of `strikes` with grown values.
   - Add `@export var levels_strikes := {}` to `Spell`: keys are `strikes` keys (`harm`, `throw`, `pull`, `lasts`, `half`, or `states.<name>`), and values are steps written like `levels` values.
   - Fill it for **every** spell whose level changes anything in its `strikes`, `helps` or `heal` (add `helps_at` and `heal_at` the same way). For example, Thunderclap is `{"throw": 24, "states.dazed": 0.25}` (`thunderclap.tres` has `states` `{"dazed": 4.0}`), and Frostbolt is `{"states.slowed": 0.25}` (`frostbolt.tres`: `{"slowed": 2.0}`).
   - Check each one against the `levels` row, so the AI expects what the game does.
   - Step 10 uses these.

**Done when:**
- A unit test, `tests/unit/spell_levels_test.gd` (removed 2026-12-18), passes. It checks `grown` (flat and `%` steps) and `grown_int`, `parts_at` (`throw.speed`, bare `for`, `state.for`), the `_owed` carry (Fire Breath at level 2 deals 3, 3, 3, 4 across four ticks), `cost_at`, that the cost reaches 0 only at level 51, and that every spell named in the table has a non-empty `levels` (except Bathe, Immortal Snail, Liana and Sneak).
- For 5 spells chosen from different schools (Spark, Crimson Veil, Wild Shape, Blizzard, Barbs), a scene test casts at level 1 and level 5 and checks the number that should grow did, and nothing else. It also checks that, at level 5, `strikes_at(5)` matches what the game was measured doing, so the AI's facts and the game can't drift apart.

## 6. Duplicates and stacks in the world

**Files:** `scripts/core/pages.gd` (`allotment`, `plan`, `_pages_to_lay`) and `scripts/arena/world_pages.gd` (`lay`, `_lay_sky`).

1. **How many:** a world lays its unique pages as today (`count_for`), **plus the same number again in copies**. Add `const COPY_SHARE := 1.0` in `Pages` for the extra share, so the owner can tune it later.
2. **Stacks:** of the copies, `maxi(1, floori(total / 10.0))` are stacks of 3, where `total` is unique pages plus copies. A stack uses 3 of the copies. The rest of the copies lie singly.
3. **Which spells:** each copy is drawn uniformly from every **drawn spell** (`SpellData.spells` keys), with repeats allowed, minus `Pages.unusable_in(biome)`. **Never a chant.** Spells some wizard started with are allowed (owner, 2026-12-13). Use a new `RandomNumberGenerator` seeded `match_seed + 12289` in `allotment`, drawn after the existing draws so today's unique pages don't change.
4. **Carrying it:** `allotment` returns each world's list as today. Then copies are added as strings: `"copy:" + spell name` for a single, `"stack:" + spell name` for a stack. The prefixes let `plan` tell copies apart from unique pages, so it can lay them last (item 6).
   - `plan` and `_pages_to_lay` pass them through.
   - A `"copy:"` entry becomes a plain `PagePickup` of that spell.
   - In `world_pages.gd` `lay`, an entry whose page starts with `"stack:"` becomes a `PagePickup` with `page = name`, `spoils = [name, name, name]` and `fan = true`, so it lies fanned like the starting clusters.
   - Do the same in `_lay_sky` with `FallingPage`.
5. **Look out for:** `with_openers` and any code that assumes a page appears once (`pool.erase`, `knows`). Read them and make sure copies don't remove the unique pages or break the gate openers. `Pages.plan`'s lockable logic may put a copy behind a gate; that's fine.
6. **When copies don't fit (owner, 2026-12-13): drop the extras.**
   - Lay the unique pages first, exactly as today.
   - Then lay copies (stacks first, then singles) only on spots `Pages.plan` can still give under its usual rules (`MIN_APART`, `CASTLE_SPOTS`, rooms).
   - A copy with no spot left isn't laid. Don't crowd pages closer or merge copies into stacks.
   - Record the number laid in the world's `head` record, or a new `copies` field, so the measurement tool can see it.
7. **Waiting room and lab:** no copies there.

**Done when:** a unit test, `tests/unit/page_copies_test.gd` (removed 2026-12-18), passes. It checks that:
- the same seed gives the same lists;
- each world's total is at most twice its unique count, and exactly twice where there is room (check one roomy world: the jungle);
- the stack count follows the rule;
- no chant is copied;
- nothing is placed that `unusable_in` forbids;
- today's unique pages for a seed are unchanged.

## 7. The spellbook: seal, tooltip, levelled lines

> **Changed by the owner 2026-12-13:** the wax seal was rejected ("doesn't look real", then "nothing is gonna make it look good" at that size). The level mark is now a small light green up arrow (13 x 19 pixels, the mouse icon's height) with the level written in its head in dark green (16 px; two digits fit). It is drawn by `tools/wizard_parts/level_arrow.py` into `art/ui/level_arrow.png` and credited in `art/CREDITS.md`. The owner chose the shape from 15 numbered options and approved the final size on 2026-12-13. The places and words below are as built; the seal references are history.

**Files:** `scripts/screens/spellbook.gd` (the page foot is at ~line 466) and `scripts/core/spell.gd` (`damage_line`, `cost_line`, `heal_line`).

1. Give `damage_line`, `heal_line` and `cost_line` a `level := 1` parameter. They print the levelled numbers: damage from `strikes_at(level)`, healing from `heal_at(level)`, cost from `cost_at`. These are the same facts the AI reads (step 5 item 7). `spellbook.gd` passes the reader's `ledger.level(spell)`.
2. **Seal art:** write `tools/wizard_parts/wax_seal.py`, which draws an original dark red wax seal as pixel art at the size it's shown on the page.
   - Pick the size so a two-digit number fits; look at the page's art scale in `spellbook.gd` first.
   - Write it to `art/ui/wax_seal.png`, run the import, and credit it in `art/CREDITS.md` as drawn for the game by `tools/wizard_parts/wax_seal.py`.
   - The number is **not** in the picture: a `Label` with the book's own font sits on top.
3. **The seal on a page:** a `TextureRect` with a `Label` child showing the level, **only when the level is 2 or more**. Its `tooltip_text` lists the bonuses at this level, one per line, as short fragments with no full stops.
   - Example for Frostbolt at level 4: "Level 4", "+0.75 s slow", "+9% size", "−6% stamina".
   - Each spell's lines come from its `levels` keys. Write a small table in `Spell` from key to words ("seconds" → "+N s", "harm"/"damage" → "+N damage", and so on).
   - Show the owner the full list of tooltip words before calling it done.
4. **Where the seal sits: checkpoint.**
   - Render the spellbook page with the seal in each of three places: (a) top right, beside the spell's name; (b) at the bottom, beside the damage and cost lines; (c) pressed into the corner of the gesture picture.
   - Take three screenshots with a window: `--audio-driver Dummy`, not `--headless`.
   - Send them to the owner and **stop** until the owner picks. Then remove the other two.

**Done when:** the owner has picked the place, and a scene test checks that the seal shows at level 2, not at level 1, and that the foot lines change with the level.

## 8. The tutorial: Crimson Veil past turrets

**File:** `scripts/arena/tutorial.gd`. Read its whole top comment, and the memory rule that the tutorial teaches only through the world: no popups and no instruction text.

The owner chose (2026-12-13) **two turret rows**:

1. **Row A (short):** a new place after the existing turret stretch (the `PAGE_SPOTS` entry at column 52). Before it lies **one** Crimson Veil page: `[column, ["Crimson Veil"]]`. Row A's turrets fire **exactly 2 bolts** at a wizard walking through at normal speed. At level 1 the veil stops 2 (`Wizard.VEIL_BLOWS`), so the wizard gets through.
2. **Row B (long):** further on, a fanned pickup of **3 Crimson Veil pages**: `[column, ["Crimson Veil", "Crimson Veil", "Crimson Veil"]]`, laid as one fan like the starting clusters. With the first page that makes level 4, which stops 5. Row B's turrets fire **exactly 4 bolts**, so it can't be passed at level 1 but can at level 4.
3. **How to build them:**
   - Build both rows the way the existing turrets are (`ArenaSpawns.add_mob(self, "turret", ...)`, ~line 291).
   - Put them on stretches where a real hit kills; the tutorial's guarded stretches already work like that (~line 490).
   - Add each place's start column to `STARTS`.
4. **Trap:** the veil has a 0.5 s cooldown (`veil_cool` in `Wizard.take_damage`), and bolts landing inside it are absorbed without using up a blow. Space every row's bolts **more than 0.5 s apart**, or the counts above won't hold.
5. **No words:** add no text beyond what the tutorial already shows.

**Done when:** a scripted tutorial test, run deterministically, checks four cases. With one page: Row A is passed and Row B kills. With the stack: Row B is passed. Without any page: Row A kills.

## 9. The F1 control for levels

**File:** `scripts/ui/debug_panel.gd`.

Add a row with a spell picker (all drawn spells), a number box (1–60), and two buttons: "Set mine" (the person's `ledger.test_levels[spell] = n`) and "Set AI" (every AI wizard's ledger). It works in the waiting room, the lab and single-player matches. It's hidden while `Net.online()`. A spell the wizard doesn't know is unaffected; for the person's own ledger, show "Not known" with `FloatText`.

**Done when:** you set Blizzard to 30 from F1, cast it in the lab, see it freeze almost at once, and include a screenshot in your report.

## 10. The AI reads levels (follow standing order 1)

Read the required brain documents first, and name which plan step this is.

1. **Its own moves:** the brain's move planner reads the same `parts` the game moves bodies by. Every read of `spell.parts` or `Motion.*` with a spell's numbers in `scripts/brain/` (`grep -rn "\.parts\|Motion\." scripts/brain`: today `move_queries.gd:80-95`, `plan_spells.gd:25` and `:79`, `move_body.gd`'s drive, lift and throw, `drag_reads.gd:49`) must read `spell.parts_at(wizard.ledger.level(name))` for the wizard's own spells. Otherwise a level-10 Rocket Jump goes further than the planner expects. Chants (`move_world.gd:191`) stay level 1.
2. **Its own spells:** wherever the brain reads `spell.strikes` for a spell it would cast (`brain/brain_attack.gd` and others: `grep -rn "\.strikes" scripts/brain`), read `spell.strikes_at(wizard.ledger.level(name))` instead. Where it guesses a cost (`brain_hands.gd`, `move_plan.gd`, `move_world.gd`, `plan_spells.gd`), use `cost_at(..., level)`.
3. **Pages are worth more than "new":** the brain values a page it has seen by whether it's new (`PagePickup.new_in`, `SeenPage`, `Sighting`). With levels, a known spell's page is worth the gain of one more level. Score it through the same shared picture: the value of the spell at level + n against its current level. **No new hand-set weight.** If the plan has no place for this, stop and tell the owner.
4. **Rivals' levels:** in this build the brain **doesn't model rivals' levels** at all. It judges a rival's spells at level 1, as today, and **never reads a rival's ledger**. Learning rivals' levels from what it sees is later work; add it to `16_open_work.md`.

**Done when:** `python tools/ai_trial.py` runs (read its header), and the report compares how often the AI picks up copies and how often the wizard with the most total levels wins (there is no target; just report it). The full suite passes.

## 11. Finish

1. Run the full the test suite (removed 2026-12-18) and report what's red and why.
2. Run `tools/loop_measures.py` on any new matches the owner plays, and add the numbers to section 15 of `32_charging_and_levels.md` under "After levels".
3. Update `AGENTS.md`'s chapter table if anything moved, and `02_codebase_map.md` for new files (`ledger` counts, `Spell.levels`, `wax_seal.py`).
4. Report briefly to the owner:
   - what was built;
   - the three seal screenshots, if not already picked;
   - the tooltip and pickup words to confirm;
   - what you couldn't verify.

   **Don't commit** unless asked.

## Owner decisions after the build (2026-12-13)
- Pickup text: the floating "Spell name level" line ("Stonefall 4") on a page pickup is kept as drafted (owner: "Keep").
- Movement replay slope finding: reproduces on HEAD (same tick 91, 0.001465 px), so it predates the level work.
- Pond red on seed 3: owner chose to log and leave red.

## Deviations and decisions, with who decided (2026-12-13)
Checked against the plan text. Items the plan already says are not deviations and are not listed as such.

- **Spore Puff at 10% per level** (plan section 9 says "+7 px"). Decided by the advisor; the owner said "whatever the advisor says" (Spore Puff and Stonefall).
- **Stonefall at 10% damage and 3% size per level** (plan section 9 says "+3 damage, +3% size"). Decided by the advisor; the owner delegated it.
- **Mudslide's `mired` step and Tide Surf's `height` step removed.** Owner: "Remove both steps".
- **Copies that do not fit are dropped** (the 40-column rule kept). Owner: "Drop the copies that do not fit".
- **Pickup text "Stonefall 4" kept.** Owner: "Keep".
- **Veil rows: 0.6 s before the first bolt; bolts after you have passed miss.** Owner: "Keep as built". Bolt counts are as planned.
- **Eclipse duration grows by its level row** (`seconds` +0.5). Done in its script with `Spell.grown_for`. Eclipse's light radius is not in the plan and is not changed.
- **Thunderstorm** has no row in section 9 and is not changed.

Not deviations (the plan already says them): known pages (copies of spells known) are valued by their level gain (step 10.3); rivals' levels are not modelled and a rival is read at level 1 (step 10.4); reading a known page with Tab takes its copy (plan line 16: "every page picked up matters, including copies of spells already known"); `SeenPage.gives` follows the game's `PagePickup.gives` (step 10.3, pages are worth more than "new").

Units check: heals enter `_pages` as raw net heal, and strikers in worth units, as `school_value` does. `_level_gain` and `school_value` use the same two rules, so the single score is in one unit.

Owner confirmed 2026-12-13 (asked directly): Spore Puff keeps 10% per level (not +7 px); Stonefall keeps 10% damage per level (not +3); Eclipse's light radius stays at Flare's base (duration only, as the plan says). Thunderstorm has no section 9 row and is out of scope.
Thunderstorm (owner, 2026-12-13, asked again): it is weather, not a spell. No wizard casts it and no page raises it, so it keeps no level. Its bolts are Sparks, which have their own levels.
