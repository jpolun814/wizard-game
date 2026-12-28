# 32. Charging and spell levels (proposal, 2026-12-13)

**Status:** the design was agreed with the owner in conversation on 2026-12-13. The design and the per-spell table (section 9) are approved, and the numbers are starting values to tune. The tooltip words (section 6) are still drafts. **Levels are built (2026-12-13) and complete (owner, 2026-12-18); charging is not built.** The charging rules were revised by the owner on 2026-12-18: the current plan is `32c_charging_build.md`, which overrides section 4 of this file, and its step time (1 s, not the 0.8 s of section 3). Build charging from `32c` once the owner says so.

## 1. Why

The owner felt matches were less fun than playing Fortnite alone against bots. Their real matches were measured in `user://match_logs` (the `match_*` files with keys pressed and AI present: 98 worlds and 45 matches, 2026-11-24 to 12-10). The scripts used are described in section 10.
- **Nobody can react.** An AI shot hits a median 0.32 s after it is cast, and 61% land within 0.5 s. Noticing anything takes about 0.27 s, and drawing an answer takes another 0.45–1.0 s. Within 1.5 s of an AI cast nearby, the owner answered with a defense 3% of the time.
- **Quick spells win on every lever.** Damage to wizards per second spent drawing: Frostbolt ~40, Barbs ~36, Spark ~25, Stonefall ~23, Insect Plague ~18, Eldritch Blast ~10. Stamina comes back at 20 a second after a 1 s pause (`Wizard.STAMINA_REGEN`, `REGEN_DELAY`), so a 12-stamina Barbs is paid back in 0.6 s. The time it takes to draw is the real price, and quick spells are cheapest there too.
- **One spell carries.** Each world, the owner cast about 5–6 of the 15–23 spells in their book, and one spell made up about half of all casts.
- **Loot doesn't matter.** A kill gives a median of 6 new pages, but only 12% of the 346 pages taken from kills were ever cast in that world.
- **No danger.** Over 43 worlds with all 7 AI (mostly at level 9), the owner never fell.

Other games (Smash, fighting-game spacing, TowerFall, Brawl Stars, Battlerite, The Unspoken, Spellbreak) let a player commit to power, but in a way the opponent can see and punish. Spellbreak and roguelites like Hades make repeated loot raise power. This proposal does both:
- **Charging:** power comes from committing to a spell, not from picking the quickest one.
- **Levels:** every page picked up matters, including copies of spells already known.

Related ideas raised but **not decided** here: a dodge on one key, a short vulnerable recovery after casting, slower stamina regeneration, and reflecting shots by force.

## 2. Decisions the owner made

**Charging**
- Only spells where "more" is real can charge (rule 1: spells reflect something real). Section 9 proposes the list.
- A quick release of a chargeable spell is **weaker than today**.
- The cost of charging is time, no stamina regeneration while holding, and a blow of 6 or more breaking the charge, as it breaks a stroke today (`Wizard.INTERRUPT_DAMAGE`).
- The stamina cost is **the same however long you charge**.
- Charging is **3 steps**, and each step is a fixed time.
- A wizard can **hold a full charge as long as they like**; stamina still doesn't come back while holding.
- While holding, the wizard's body gets an **outline in the school's colour**: one ring per step, with a thin dark border between rings so rivals can count them.

**Levels**
- Each copy of a page picked up raises that spell one level. There is **no level cap**.
- **Each spell has its own step** (owner, 2026-12-13), in its own units: +1 attack stopped for Crimson Veil, +2 for Wild Shape's bear, +3 damage for Spark, and so on (section 9). This replaced an earlier flat +5% for every spell. Stamina cost drops by 4% of base per level (2% until 2026-12-18, doubled by the owner's request that levels feel bigger), with **no floor**: zero comes at level 26.
- Charging speed does **not** change with level. A level makes each step worth more, so a full charge takes the same time at every level.
- **Every drawn spell levels:** damage, healing, crowd control, movement and so on. **Chants (typed rituals) don't level.**
- For a spell that does no damage, a level improves **its main effect**. Section 9 proposes what that is for each spell.
- Where a spell's power is its size, a higher level makes it **somewhat bigger**.
- When a wizard falls, **all their copies drop** in the spoils pile. A level-20 Stonefall wizard drops 20 Stonefall pages.

**Pages**
- Each world deals **about 2x the pages** of today, with duplicates among them. Tune with AI matches and human matches.
- There are **rare stacks** of exactly 3 copies of one spell lying together.
- A stack **looks like a thicker pile**. A single page looks the same whether you already have the spell or not. Picking up a known spell shows its new level briefly.

**The spellbook page**
- A **level mark (a small light green up arrow, changed from a wax seal by the owner 2026-12-13) with the level as a number** sits beside the foot lines, shown from level 2 up. Hovering over it shows a tooltip listing the level's bonuses.
- The damage and cost lines at the foot of the page show the **levelled numbers**.

The owner's reason for no cap (quoted): "snowballing is very fun and i can see a story being told among friends of like 'i had a level 30 blizzard so anyone who touched it froze like instantaneously and with my level 20 stone fall i was like one-shotting them!' ... it shouldnt be expected that people typically get to anywhere near those levels."

## 3. Starting values (mine, to tune)

The owner asked me to choose these myself, then tune them with AI-only matches and their own matches.

| What | Starting value | Why |
|---|---|---|
| Steps | 3 | The owner's choice. Few enough to count at a glance |
| Time per step | 0.8 s (full charge 2.4 s) | Charges can be prepared before a fight because holding is free, so the step time mostly sets how fast a fight escalates. Fights last a median 10 s, so this allows 2–3 full charges in one |
| Strength by step | Quick release 50%, then 100%, 150%, full 200% of today's spell | A quick release is a poke. Today's strength needs one step, and full is double |
| Per level | Each spell's own step (section 9) | The owner's choice, drafted spell by spell |
| Cost per level | −4% of base (was −2%, doubled 2026-12-18) | The owner's choice |
| Outline ring | 2 px of school colour, then a 1 px dark border, per step | Countable at camera zoom 1.5 |

## 4. Rules for charging

> **Superseded in part, 2026-12-18.** The owner changed the charge model: the clock starts when the buttons go down, the cursor may move, the spell is read at release (as today), and the cost is paid at release. The rules below were written before that. **The current rules are in `32c_charging_build.md` (sections 2 and 4), and they win over this section.** Where the text below says otherwise (the still cursor, the settle time, the cost paid at the start, a frozen stroke, the rings only showing a charge, the rivals seeing only the school and rings, the cursor steering a held spell), it is history.

1. A wizard draws a spell's shape and keeps the button(s) down with the cursor still. After a settle time (start at 0.25 s, to tell a held end from a pause at a corner), the stroke so far is read as it would be on release.
   - **If it reads as a chargeable spell, charging begins.** The spell's stamina cost is paid now (owner, 2026-12-13: "pay at start"), so a wizard can't start a charge they can't afford, and nothing can fail at release. If they can't afford it, nothing happens: no charge, nothing paid, and the stroke goes on as if they had only paused.
   - **If it reads as anything else** (a spell that can't charge, or no match), nothing happens and the stroke goes on as today.
   - **Aiming while holding** (owner, 2026-12-13):
     - An aimed spell (`directional`, `pointed`, `cone`) points from the wizard toward the cursor while held, so the stroke chooses the spell and the cursor aims the release.
     - A placed spell (one whose stroke picks a spot) keeps the spot the stroke chose; holding only adds power.
2. Each step takes the step time. The outline gains a ring at each step, and a sound marks each step, with a clearer one at full.
3. On release the charged spell casts, scaled by the step reached. **There is no cancel** (owner, 2026-12-13): once charging has begun, it ends only by release or by a blow that breaks it, and a broken charge loses the cost already paid.
4. **What rivals see:** The outline shows only the school (known from the buttons) and the number of rings. Rivals know "Pyromancy, 2 rings", not "Ignite". The game knows the spell from the moment charging begins, but it doesn't show it.
   - **Darkness and invisibility** (owner, 2026-12-13): the outline glows, so it gives a charging wizard away in darkness and smoke. Sneak's invisibility hides it along with the body.
5. While charging, the wizard counts as casting: stamina doesn't come back (`REGEN_DELAY` restarts on release), and a blow of 6 or more breaks the charge (`_interrupt_cast`).
6. The wizard moves normally while charging. The owner did not choose slower movement.
7. A full charge holds without limit until release or until it is broken.
8. **Strength formula:** `value = (base + step × (L − 1)) × step_factor`, for each thing that grows.
   - `step_factor` is 0.5, 1.0, 1.5 or 2.0 for steps 0–3.
   - `step` is the spell's own step from section 9, and L is the spell's level (1 for a single copy).
   - Size grows by its listed step per level. With charge it grows by `sqrt(step_factor)`, so a charge's area follows its strength.
   - A spell that can't charge has `step_factor` 1.

## 5. Rules for levels and pages

1. **Copies:** each wizard's `Ledger` counts copies per spell, not just which spells it knows. Level = copies. The first copy is level 1, starting pages included.
2. **Formulas:** `cost(L) = max(0, base × (1 − 0.04 × (L − 1)))` (0.04 is `Spell.COST_OFF_PER_LEVEL`, doubled from 0.02 on 2026-12-18). Every level step is also multiplied by `Spell.LEVEL_STEP_SCALE` (2.0). The strength formula is in section 4, and section 9 gives each spell's step.
3. **Size:** a spell whose "what grows" includes size grows **smoothly**: its node's scale follows the formula below, with no size tiers (owner, 2026-12-13). This is an exception to AGENTS.md rule 5, which otherwise allows whole-number scales only.
   - **Size** = `(1 + 0.06 × (L − 1)) × sqrt(step_factor)` against today's size. A level adds 6% size since 2026-12-18 (section 9's 3%, doubled by `LEVEL_STEP_SCALE`; the example numbers below are the old 3% ones), and a charge adds the square root of its strength factor, so a charge's area follows its strength.
   - That gives 0.71x for a quick release at level 1, 1.41x for a level-1 full charge, 1.84x for a level-11 full charge, and 2.64x for a level-30 full charge.
   - **Art is drawn big and scaled down** (owner, 2026-12-13). Each growing spell's art is drawn at **2x today's shown size**, its largest reasonable size, and displayed scaled down. This covers full charges up to about level 15. Past that it scales up slightly and may look a little blocky, which is accepted.
   - **Filtering:** these spells use `CanvasItem.texture_filter = NEAREST_WITH_MIPMAPS`, and their textures are imported with mipmaps. Plain nearest filtering at an in-between scale drops pixels and makes detail flicker as the spell grows; mipmaps are the engine's standard fix. The rest of the game keeps plain nearest filtering.
   - **Why the old rule existed** (`draw-at-shown-size`, 2026-11-29): a small picture enlarged several times shows big blocks next to the wizards. The owner disliked that on Fire Breath, which was a 48 px frame shown at 3–6x. Drawing big and scaling down avoids it.
4. **Spoils:** when a wizard falls, every copy they hold drops in the spoils pile (`WorldPages.drop`, `lay_spoils`). Picking it up adds all the copies.
5. **Starting pages** (owner, 2026-12-13): a wizard's starting cluster never holds duplicates, so every wizard starts with different level-1 spells.
6. **Dealing pages:** each world deals about 2x today's pages. The extra are copies of spells already in the world's pool, plus a few stacks of 3. Copies are placed anywhere, by the same placement rules as pages today (owner, 2026-12-13). Chants don't level, so a world never deals a duplicate chant page. Every roll comes from the world's seed through `Dice` (rule 8).
7. **Across worlds:** levels carry from world to world within a match, as the ledger already does, and end with the match. There is no progression between matches.

## 6. What players see (wording drafts, not final)

Player-facing words need the owner's confirmation (AGENTS.md "Player-facing words"; read `01_feedback_log.md` first). These are drafts:
- **Level mark:** shows the number only, for example "4".
- **Seal tooltip:** names what actually grows (owner, 2026-12-13): "Level 4", "+0.75 s slow", "+9% size", "−6% stamina" for Frostbolt; "Freezes 0.75 s sooner" for Blizzard. Each spell's words come from its "level grows" entry in section 9. These are short fragments with no full stops, as the status tooltip rule requires. The exact words for each spell are drafts until the owner confirms them.
- **Foot lines:** the existing `damage_line` and `cost_line` show the levelled numbers.
- **On pickup of a known spell:** a brief floating spell name and level, for example "Stonefall 4", over the wizard, styled like the existing `FloatText` (owner, 2026-12-13). It names the spell because a spoils pile can raise many spells at once, and then one line shows for each spell raised.
- **Charge outline:** a shader on the wizard's sprite (the standard Godot way to outline a CanvasItem), not a code-drawn picture.
  - Rule 7 already uses outline and tint to show a creature's school. Wizards never carry a school outline otherwise, so the meaning shouldn't clash, but the owner should confirm.

## 7. The AI

Standing order 1 applies. Before touching `scripts/brain/`, read the last section of `17_redesign_plan.md` and sections 27 and 27a of `23_movement_planning.md`, and say which step of the plan the work is.
- **Facts go in spell data, not the brain:** whether a spell charges, its steps, and the level scaling go in `Spell` data, and levels in the ledger. The brain reads them through what it already reads (`Spell.strikes` and the rest), scaled by level and charge.
- **No hand-set rules:** the brain gets no "charge when..." rule and no new weight or threshold. Charging is one more candidate action (cast now at step k, or keep holding), scored in the same picture as everything else. Seeing a rival's rings becomes information in the picture: a threat with a school and a strength.
- **Every difficulty is the same** (owner, 2026-12-13): every AI level scores charging and duplicate pages the same way. Weaker levels differ only by their existing human-like limits.
- **The AI's hand must charge the same way a person's does.** `Pen` draws a stroke in `DRAW_TIME` and lets go at the end. It needs a "hold for k steps" before letting go. This is an input-level change and gives the AI no extra power.

## 8. Network

- Ledger copy counts go wherever pages go today (`Net.send` in `WorldPages`; the `book` record).
- The charge state goes wherever a stroke being drawn goes today (the trail a rival sees, `Pen._drawn`), plus the step count for the outline.
- Read `11_network_play.md` and `29_authoritative_server.md` first. With the dedicated server, the server decides the step reached at release.

## 9. Per-spell table (approved 2026-12-13; steps are starting values)

**What grows** is what a level grows. For a spell that charges, holding the charge grows the same thing. **Per level** is that spell's own step (owner, 2026-12-13: "each spell should get level increases that make sense for that spell in particular"), in the spell's own units. Steps are set so a stack of 3 can be felt and a level in the 20s or 30s makes a story. Every level also lowers the stamina cost by 4% of base (`Spell.COST_OFF_PER_LEVEL`). **Level steps are doubled in the game** (`Spell.LEVEL_STEP_SCALE` = 2, owner request 2026-12-18): the step values below are the original numbers, and each one is multiplied by 2 in `Spell._step`, so the data files were not edited. "Today" values come from the spell's `.tres` (`strikes`, `helps`, `heal`, `blows`, `lasts`, `cover_lasts`). A step given as a percentage is for a value kept in the spell's script; read the base there when building.

**Rules used (owner, 2026-12-13):**
- **Never what the stroke sets:** a spell never grows what its stroke already decides. That covers width, span, reach, radius, length, area, step length and number of pieces (`Spell.size_from`), and anything drawn as its own picture (a tree, a vine, a pit, a tornado).
- **Plain words:** what grows is named as the physical thing that changes, and "damage" is used only where damage is the point.
- **No charge for answers:** defenses and escapes never charge, because they must stay quick answers.
- **Whole-number steps:** things counted in whole numbers (thorns, attacks stopped) step by whole numbers, so nothing needs rounding. A charge factor that leaves a fraction of a count rounds down, with at least 1.

### Spells that charge (34)

| Spell | School | What grows | Per level |
|---|---|---|---|
| Barbs | Druidry | number of thorns | +1 thorn (5 today) |
| Blizzard | Aquamagy | how fast it freezes | freezes 0.25 s sooner (5 s today; never under 0.25 s) |
| Berry Bush | Druidry | max stamina a berry mends | +1 (10 today) |
| Bramble | Druidry | damage | +1 a step (8 today) |
| Earthquake | Terramancy | how hard it throws people | +16 throw (160 today) |
| Eldritch Blast | Umbramancy | damage | +2 (16 today) |
| Fire Breath | Pyromancy | damage | +0.3 a tick (3 every 0.2 s today) |
| Firewall | Pyromancy | damage | +0.25 a tick (2 every 0.5 s today) |
| Flaming Sphere | Pyromancy | size and damage | +1 damage (10 today), +3% size |
| Frostbolt | Aquamagy | size and how long it slows | +0.25 s slow (2 s today), +3% size |
| Geyser | Aquamagy | height (damage stays the same) | +60 throw (1000 today) |
| Gust | Aerokinesis | how hard it pushes | +30 throw (434 today) |
| Hailstorm | Aquamagy | damage | +0.5 a stone (5 today) |
| Icicles | Aquamagy | damage | +0.5 an icicle (6 today) |
| Ignite | Pyromancy | size and damage | +0.5 damage (5 today), +3% size |
| Insect Plague | Druidry | number of insects, each doing 1 damage a second to whoever it touches (owner, 2026-12-26, #410) | +0.5 an insect (4 today) |
| Jolt | Pyromancy | damage | +1.5 (14 today) |
| Pebble | Terramancy | size and damage | +0.5 damage (5 today), +3% size |
| Push | Aerokinesis | how hard it pushes | +60 throw (1120 today) |
| Rocket Jump | Pyromancy | how high it launches | +5% height |
| Scythe | Necromancy | damage | +4 (45 today) |
| Spark | Pyromancy | damage | +3 (30 today) |
| Spore Puff | Druidry | cloud width: aim matters less, and anyone caught inside has more cloud to get through (the stroke sets its reach) | +7 px width (70 today) |
| Stalagmite | Terramancy | damage (the stroke sets its height) | +0.5 a tick (6 today) |
| Stonefall | Terramancy | size and damage | +3 damage (30 today), +3% size |
| Thorn Whip | Druidry | damage and how hard it pulls | +1 damage (8 today), +60 pull (950 today) |
| Thunderclap | Aerokinesis | how far it throws people and how long they're dazed | +24 throw (336 today), +0.25 s daze (4 s today) |
| Tide Surf | Aquamagy | wave size and how long it lasts | +10% wave, +10% ride |
| Tornado | Aerokinesis | how far it flings people | +50 throw (800 today) |
| Updraft | Aerokinesis | how high it lifts | +5% lift |
| Water Jet | Aquamagy | how hard it pushes | +50 throw (760 today) |
| Bat Swarm | Umbramancy | damage | +1 a second (8 today) |
| Fireworks | Pyromancy | how wide the shower is | +10% (130 px today) |
| Lodestone | Terramancy | damage | +1 (12 today) |
| Octopus | Aquamagy | number of arms | +0.5 arm (8 today) |

### Spells that don't charge: levels only (46)

| Spell | School | What grows | Per level |
|---|---|---|---|
| Adrenaline | Necromancy | how long it lasts | +1 s (10 s today) |
| Barrier | Aerokinesis | how long it lasts | +0.5 s (5 s today) |
| Bathe | Aquamagy | nothing (only the cost drops) |  |
| Black Hole | Umbramancy | how hard it pulls | +300 pull (4500 today) |
| Breathe | Aerokinesis | max stamina regained each tick | +0.3 a second (3 today) |
| Cauterize | Pyromancy | max stamina regained | +5 (55 today) |
| Crimson Veil | Necromancy | how many attacks it stops | +1 attack (2 today) |
| Dancing Lights | Aerokinesis | how bright they are and how long they last | +10% light, +2.5 s (25 s today) |
| Decoy | Umbramancy | how long it lasts | +2 s (24 s today) |
| Eclipse | Umbramancy | how long it lasts | +0.5 s (5 s today) |
| Faint | Necromancy | how long they stay down | +0.25 s (4 s today) |
| Featherfall | Aerokinesis | how long it lasts | +10% |
| Bloodhound | Necromancy | its health | +5 (10 today) |
| Eagle | Druidry | how far it carries | +10% (430 px today) |
| Fight or Flight | Necromancy | how long it lasts | +0.25 s (3 s today) |
| Flare | Pyromancy | how bright it is (it already burns until its caster falls) | +20 px light (380 today) |
| Flytrap | Druidry | damage | +2 (24 today) |
| Frost Bridge | Aquamagy | how long the ice lasts | +10% |
| Glowcap | Druidry | how bright it is and how long it lasts | +15 px light (300 today), +5 s (60 s today) |
| Golem | Terramancy | how long it lasts | +1 s (10 s today) |
| Headwind | Aerokinesis | how much it slows | +5% slower |
| Healing Spring | Aquamagy | max stamina regained each tick | +0.2 a second (2 today) |
| Hemorrhage | Necromancy | damage | +0.5 a tick (5 today) |
| Hex | Umbramancy | extra damage taken from the caster | +5 points (+50% today; no cap) |
| Hunter's Mark | Necromancy | how long it lasts | +2 s (20 s today) |
| Ice Prison | Aquamagy | how long it holds | +0.25 s (4 s today) |
| Immortal Snail | Necromancy | nothing (only the cost drops) |  |
| Leech | Necromancy | share of cost they pay | +5 points (half today), up to all of it |
| Liana | Druidry | nothing (only the cost drops; it already stays) |  |
| Lily Pads | Druidry | how long they last | +10% |
| Mirage | Umbramancy | how long it lasts | +3 s (30 s today) |
| Moonbeam | Umbramancy | how bright it is and how long it lasts | +10% light, +3 s (30 s today) |
| Mud Mask | Terramancy | max stamina regained each tick | +0.2 a second (2 today) |
| Mudslide | Terramancy | how sticky it is | ~~+0.2 s stuck (2 s today)~~ removed by the owner 2026-12-13: no level step |
| Obsidian Armor | Terramancy | how long it lasts | +2 s (20 s today) |
| Oil Slick | Terramancy | how long it lasts | +5 s (60 s today) |
| Raise Dead | Necromancy | the skeleton's health and damage | +1 damage (8 today), +10% health |
| Shadow Step | Umbramancy | the longest step it can take (the stroke still picks the step) | +30 px (300 today) |
| Silence | Umbramancy | how long it lasts | +1 s (12 s today) |
| Sinkhole | Terramancy | depth | +10% |
| Smoke Screen | Pyromancy | how long it lasts | +1 s (11 s today) |
| Sneak | Umbramancy | nothing (only the cost drops) |  |
| Stone Wall | Terramancy | how much it takes to wear down | +10% health |
| Supernova | Pyromancy | damage | +4 (45 today) |
| Vacuum | Aerokinesis | damage | +0.5 a tick (3 today) |
| Wild Shape | Druidry | how much the bear can take before the wizard turns back | +2 (1 today: one blow ends it) |
| Voodoo Doll | Necromancy | nothing (only the cost drops) |  |

**Decided in drafting:**
- **No charge for the big commitments:** Supernova doesn't charge; it is already a big, dear commitment.
- **Immortal Snail and Sneak** only get cheaper: a faster instant-kill snail would break the game, and nothing about Sneak grows naturally.
- **Earthquake** grows how hard it throws, not how far it reaches: it already shakes the whole world (`half` 2000).
- **Frostbolt's slow** grows in length: today it is a fixed-strength slow for 2 s.
- **School:** spells with no `school` line in their `.tres` use the default (`Spell.school` = Fire), so Fire Breath, Firewall, Flare, Ignite, Jolt, Smoke Screen and Spark are all Pyromancy.

## 10. How to measure it (before and after)

The measurements in section 1 came from three throwaway scripts, which are not in the repo. Port them into `tools/` as one standard script before building, so the "before" numbers can be repeated. The script reads the `match_*.jsonl.zst` logs and keeps the worlds of type `World` that have a `person` wizard, 20 or more key records, 30 s or more of play and at least one `brain` wizard. It measures:
- The share of time the nearest living rival is within 700 / 1600 px.
- Wizard-on-wizard fights: hits grouped with gaps under 8 s, with their length, damage each way, and the gap between them.
- The share of casts going to the most-used spell, and the number of different spells cast against the book size.
- Pages taken within 30 s of a kill that were later cast.
- How long after an AI cast its hit landed on the person.
- How long the person took from button down to cast, for each spell.
- What the person did within 1.5 s of a nearby AI cast: nothing, attack, or defense.
- Hit rate and damage per cast in distance bands.

Measures that would show it working:
- Defenses within 1.5 s rise from 3%.
- The top spell's share of casts falls from about 50%.
- Pages from kills that get cast rise from 12%.
- At least one fully charged cast per fight on average.
- The owner falls more than 0 times in 43 worlds with all 7 AI.
- **Snowballing:** in AI-only matches (`tools/ai_trial.py`), report how often the wizard with the most total levels wins. There is **no target** (owner, 2026-12-13): report the number with the owner's own matches, and the owner judges it by feel.

## 11. Open questions (ask the owner before building)

1. The exact tooltip words for each spell (section 6), drafted when the level mark is built.
2. Charge sounds: one free sound per step, and a clearer one at full. Search for free sounds (CC0 first) **when charging is built** (owner, 2026-12-13), never make them, and propose them to the owner.

Settled on 2026-12-13:
- **The per-spell table in section 9 is approved as is.** Its steps are starting values, to tune after play.
- The tooltip names the effect.
- Size grows smoothly.
- Copies are placed anywhere, by the seed.
- **Kept for later, not part of this build:** the other fight ideas from section 1 (a dodge on one key, a short recovery after casting during which the caster is open, slower stamina regeneration, shots reflected by force). The owner may explore them after charging and levels have been measured.

## 12. Build order (once approved)

**Levels first** (owner, 2026-12-13): build levels, duplicates and the level mark (steps 1–3), and let the owner play and measure them. Only then build charging (steps 4–6), so it's clear which change does what.

Refactor one thing at a time and run the parse check after each step (AGENTS.md, Run and look).
1. Port the measurements to `tools/` and record the "before" numbers.
2. The ledger counts copies, and levels change cost and power in spell data. Update the page's foot lines, and add the level mark (a small up arrow, changed from a wax seal by the owner 2026-12-13) with its tooltip. The art is drawn by a script in `tools/` at the size shown, or a free credited one.
3. Deal 2x the pages with stacks, and make spoils drop every copy.
4. Charging for people: hold detection in `Caster`, steps, the outline shader, sounds, step factors in spell effects, and breaking the charge.
5. Charging for the AI: `Pen` holds for k steps. The brain gets the charge actions and reads rivals' rings, following the redesign plan.
6. Smooth size growth for the spells whose "charge grows" is a size.
7. Measure again, then tune step time, strengths, power per level and page count with AI-only matches and the owner's matches.

## 13. The tutorial (to plan; not built)

The tutorial must show that spells can charge and level (owner, 2026-12-13). It follows the tutorial's own law (`Tutorial` in `scripts/arena/tutorial.gd`; memory `tutorial-teaches-through-the-world`): it teaches through obstacles in the world and the pages lying at their foot. There are no popups, no fake gates and no stated rules, and the only words on screen are the keys to walk and jump. Each lesson below is a new place in the row of obstacles.

- **Charging:** an obstacle that a quick release can't clear but a full charge can. For example, a boulder or ice wall too tough for one quick Ignite or Pebble, with that page lying at its foot. At that place a single short prompt reads "Keep holding to charge" (draft, owner's pick; wording to confirm), like the walk and jump keys at the start (owner, 2026-12-13). This is the only exception to "no words".
- **Levels:** a stack of 3 copies of one spell, at an obstacle that the spell at level 1 can't clear but at level 4 can. It is taught with a spell that **doesn't charge**, so a charge can't solve the obstacle instead, and **not Shadow Step** (owner, 2026-12-13). The lesson is **Crimson Veil past two turret rows** (owner, 2026-12-13). One page lies before a short row (2 bolts), which level 1 passes. A stack of 3 lies before a long row (4 bolts), which needs level 4. The build steps are in `32b_levels_build.md` step 8. Picking up the stack shows the brief "Level 4" over the wizard (section 6).
- These places go into `PAGE_SPOTS` and `STARTS` like the others, and their obstacles are built like the existing ones.

## 14. More decisions (owner, 2026-12-13, for the levels build)

- **Copies can be of any drawn spell**, including spells some wizard started with. The old rule that a starter is "theirs alone, with no page of it on the map" (`Pages.deal`, `Pages.allotment`) ends for copies. Chants never get copies.
- **Stacks:** each world lays 1 stack of 3 for every 10 pages it lays, rounded down, with at least 1. A stack lies **fanned like cards**, like the pages that already lie together (`PagePickup`). No new art is needed for it; it is 3 copies of the same spell in one pickup.
- **Level mark art (changed 2026-12-13 from a wax seal):** original pixel art drawn by a Python script in `tools/wizard_parts/`, at the size it's shown (rule 4). It's a light green up arrow, 13 x 19 pixels, with the level number in its head, credited in `art/CREDITS.md` as drawn for the game.
- **Where the level mark sits: show the owner first.** (Decided 2026-12-13: beside the foot lines, the owner's "Place 1".) The builder renders a spellbook page with the seal in each of three places: (a) the top right corner beside the spell's name, (b) at the bottom beside the damage and cost lines, (c) pressed into the corner of the gesture picture. They screenshot all three (a window, `--audio-driver Dummy`) and send them to the owner, and **stop until the owner picks one**.
- **Pickup text:** one floating line per spell raised, for example "Stonefall 4", **however many** a pile raises. The lines stack upward so they don't overlap.
- **Testing:** in the waiting room and the spell lab every spell is level 1. The F1 debug panel gets a control to set any spell's level, for the person and for the AI wizards, so a level-30 Blizzard can be tried.
- **The AI sees rival levels only as a player would:** the size and effects of spells it watches land, and the pickup text when it's in view. The brain never reads a rival's ledger (doc 28's rule).

### Decided while writing the levels handoff (2026-12-13)

- **Spell data follows the game.** Where a spell's `.tres` and its script disagree (Barrier, Eclipse, Smoke Screen; check Fight or Flight and Thunderclap first), fix the data.
- **Levels come first, then charging.** `32b_levels_build.md` covers levels only; charging gets its own handoff after the owner has played levels.
- **Size growth with levels now.** Ignite, Frostbolt, Pebble and Flaming Sphere art is redrawn at 2x and shown scaled down with mipmaps. Stonefall's rock is built at its grown radius.
- **Copies that don't fit a world are dropped.** No crowding and no merging.
- **Mirage keeps showing a page of any spell,** so it now tempts wizards who already know it. It never gives a level.
- **Tutorial: two turret rows.** One Crimson Veil page before a 2-bolt row, and a stack of 3 before a 4-bolt row.

## 15. Measurements

### Before levels

Run on 2026-12-13 with `uv run --isolated --with zstandard python -I tools/loop_measures.py` (340 match logs read, 98 worlds kept; 43 of them with 7 AI). Against section 1, the world count (98) and the falls (3) match. About 87% of pages taken within 30 s of a kill were never cast (section 1 says 88%). Pages taken from kills come to 328 here against 346 in section 1, and 13% cast here against 12%. The 346 could not be reproduced: the rule used here is pages read within 30 s after a kill. The sum of pages new to the person over all 71 kills is 631, a different measure. So these agree in size but are not the same count.

```
Match files read: 340; kept as worlds: 98 (World, a person, 20+ keys, 30 s+, at least one AI)

=== All worlds: 98 worlds, 217 minutes of play ===
  fell (the person): 3 of 98 worlds
  nearest living rival: on_screen 47%, near 18%, far 34%, none 1%
  wizard fights (20+ damage): 217, per world-minute 1.00
  fight length s (q1/median/q3): 4.3 / 9.4 / 16.5
  damage dealt per fight: 24.0 / 45.0 / 80.0, taken: 0.0 / 9.0 / 30.0
  one-sided fights (taken under 10% of dealt): 101 of 217
  first fight s: 20.0 / 39.4 / 63.2, gap between fights s: 20.3 / 32.6 / 45.0
  kills by the person: 71
  pages in a victim's book at the person's kills: median 7.0, new to the person median 6.0, kills with none new 1 of 71
  pages taken within 30 s of a kill: 328, later cast: 42 (13%)
  casts by the person: 2500, per world-minute 11.5
  top spell: Barbs 13% of casts; distinct spells cast 69
  per world (distinct cast / top share / book size, q1/median/q3): 4.0 / 6.0 / 8.0 / 0.4 / 0.5 / 0.6 / 13.0 / 23.0 / 33.0
  level-ups (page reads of a page the person already had): 0, per world 0.0
  pages read by the person: 1076
  AI cast to hit on the person (q1/median/q3 s): 0.1 / 0.3 / 1.0, under 0.5 s: 61% (n=613)
  button down to cast s (q1/median/q3), most cast first:
    Barbs              0.2 / 0.2 / 0.2 (n=326)
    Frostbolt          0.1 / 0.1 / 0.2 (n=270)
    Pebble             0.2 / 0.2 / 0.2 (n=227)
    Fire Breath        0.3 / 0.4 / 0.5 (n=191)
    Spark              0.4 / 0.5 / 0.5 (n=160)
    Eldritch Blast     0.7 / 0.8 / 0.8 (n=159)
    Spore Puff         0.4 / 0.4 / 0.5 (n=108)
    Ignite             0.1 / 0.2 / 0.2 (n=99)
    Stonefall          0.6 / 0.6 / 0.7 (n=83)
    Gust               0.1 / 0.2 / 0.2 (n=77)  (defense)
    Breathe            1.5 / 1.7 / 1.9 (n=70)
    Insect Plague      0.8 / 0.9 / 1.0 (n=59)
    Ice Prison         0.4 / 0.5 / 0.5 (n=53)  (defense)
    Shadow Step        0.7 / 0.8 / 1.4 (n=46)  (defense)
    Cauterize          0.7 / 0.8 / 1.2 (n=45)
    Scythe             0.3 / 0.3 / 0.4 (n=34)
    Sneak              0.9 / 1.0 / 1.7 (n=32)  (defense)
    Hemorrhage         0.5 / 0.6 / 0.7 (n=27)
    Flytrap            0.8 / 0.8 / 0.9 (n=27)
    Healing Spring     0.7 / 0.8 / 0.9 (n=27)
    Push               0.8 / 0.8 / 0.9 (n=26)
    Tide Surf          0.4 / 0.4 / 0.5 (n=23)
  reply within 1.5 s of an AI cast near the person: {'nothing': 1583, 'attack or other': 751, 'defense': 69} of 2403
  defensive casts by the person: 255
  casts by the person: band px, casts, share that hit, damage per cast
    0-150       482    29%    3.7
    150-300     917    35%    4.7
    300-500     516    36%    4.4
    500-800     203    16%    1.6
    800-+       382     3%    0.2
  casts by AI at the person: band px, casts, share that hit, damage per cast
    0-150       449    23%    2.0
    150-300     717    17%    1.8
    300-500     665    14%    1.3
    500-800     481     4%    0.2
    800-+      5872     0%    0.0

=== Worlds with 7 AI: 43 worlds, 112 minutes of play ===
  fell (the person): 0 of 43 worlds
  nearest living rival: on_screen 46%, near 19%, far 35%, none 0%
  wizard fights (20+ damage): 110, per world-minute 0.98
  fight length s (q1/median/q3): 3.2 / 9.4 / 17.1
  damage dealt per fight: 20.0 / 45.0 / 85.0, taken: 0.0 / 16.0 / 37.0
  one-sided fights (taken under 10% of dealt): 40 of 110
  first fight s: 20.0 / 43.3 / 54.9, gap between fights s: 20.8 / 34.6 / 53.3
  kills by the person: 38
  pages in a victim's book at the person's kills: median 6.0, new to the person median 5.0, kills with none new 1 of 38
  pages taken within 30 s of a kill: 185, later cast: 26 (14%)
  casts by the person: 1192, per world-minute 10.6
  top spell: Barbs 14% of casts; distinct spells cast 56
  per world (distinct cast / top share / book size, q1/median/q3): 4.0 / 5.0 / 8.0 / 0.4 / 0.5 / 0.7 / 7.0 / 15.5 / 23.0
  level-ups (page reads of a page the person already had): 0, per world 0.0
  pages read by the person: 600
  AI cast to hit on the person (q1/median/q3 s): 0.1 / 0.3 / 1.0, under 0.5 s: 60% (n=379)
  button down to cast s (q1/median/q3), most cast first:
    Barbs              0.2 / 0.2 / 0.2 (n=166)
    Fire Breath        0.3 / 0.4 / 0.5 (n=140)
    Pebble             0.2 / 0.2 / 0.2 (n=128)
    Frostbolt          0.1 / 0.1 / 0.2 (n=109)
    Spark              0.4 / 0.5 / 0.5 (n=59)
    Eldritch Blast     0.7 / 0.8 / 0.9 (n=50)
    Breathe            1.6 / 1.7 / 2.0 (n=47)
    Spore Puff         0.4 / 0.4 / 0.5 (n=43)
    Shadow Step        0.7 / 0.8 / 1.2 (n=37)  (defense)
    Insect Plague      0.8 / 0.9 / 1.0 (n=36)
    Stonefall          0.6 / 0.7 / 0.8 (n=26)
    Ignite             0.1 / 0.2 / 0.4 (n=25)
    Gust               0.1 / 0.2 / 0.2 (n=24)  (defense)
    Cauterize          0.7 / 0.8 / 1.2 (n=23)
    Ice Prison         0.4 / 0.5 / 0.5 (n=22)  (defense)
    Sneak              1.1 / 1.6 / 2.0 (n=20)  (defense)
    Flare              0.4 / 0.4 / 0.5 (n=18)
    Tide Surf          0.4 / 0.4 / 0.5 (n=16)
    Rocket Jump        0.6 / 0.7 / 0.8 (n=16)
    Hemorrhage         0.6 / 0.7 / 0.7 (n=14)
    Mud Mask           0.7 / 0.7 / 0.7 (n=14)
    Scythe             0.3 / 0.3 / 0.4 (n=12)
  reply within 1.5 s of an AI cast near the person: {'nothing': 923, 'attack or other': 350, 'defense': 46} of 1319
  defensive casts by the person: 129
  casts by the person: band px, casts, share that hit, damage per cast
    0-150       228    32%    3.1
    150-300     440    38%    5.5
    300-500     246    38%    4.2
    500-800     100    12%    0.9
    800-+       178     4%    0.3
  casts by AI at the person: band px, casts, share that hit, damage per cast
    0-150       235    29%    2.5
    150-300     356    19%    2.2
    300-500     359    13%    1.6
    500-800     301     3%    0.2
    800-+      4678     0%    0.0
```

### After levels

Not measured yet: the owner has not played a new match since the levels landed. The match logs from 12 and 13 December hold only test runs (under 1 KB each); no real match log from those days is kept. Run `tools/loop_measures.py` on the first real match after the levels, and fill in this section then. (Step 2 of `32b_levels_build.md`.)
