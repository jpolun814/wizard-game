# How an AI wizard works out how to move (2026-11-25; the design, and from section 9 what is built)

> **2026-11-30:** what the wizard does with its feet and where it travels is now scored as `25_ai_decisions.md` says. Notes below that name `BrainCombat`,
> `BrainMend`, `StaminaPrice`, `pick_page` or `choose_goal` describe the brain before that. The planner itself is unchanged.

**What the owner asked for:** no tricks written spell by spell ("feels like this is cheating... rather than actually teaching it how to use the spells"), and no
crossings that "have to be explicitly stated in the world rather than just a function of how the AI brain works". All movement, not only crossings.

**The goal in one line:** a wizard knows what its body and its spells can do, sees the ground, and works out for itself how to get where it wants to be.

## 1. Why it cannot do that now

| Today | Where | What is wrong |
|---|---|---|
| The map knows a step, a fall, a jump, and the climbs and lifts it is handed | `Walkways.moves`, `WorldNav.build` | no spell is in it |
| The world generator names each obstacle (`chasm`, `flood`, `wall`...) and a table says which spells pass it | `WorldBuilder.CROSSINGS` and `shut`, `WizardBrain.WAYS` | an obstacle nobody named cannot be passed at all |
| Each lift, leap and wade has code of its own | `BrainMoves`, `BrainGates.cross`, `_hop_up_the_stairwell` | a new spell needs new code |
| How far a spell carries is typed in by hand | `LIFT_REACH`, `LIFT_STAND`, `DOUBLE_JUMP_REACH`, `PADS_REACH` | wrong the day the spell is retuned |
| Thorns and lava are "lethal" or not | `BrainDanger.lethal_at`, `barred` tiles | the jungle freeze: a wizard stood still for a whole world before thorns |
| Getting up to a rival is a separate list from getting over a wall | `BrainCombat.chase`, `ready_lift`, `LIFTS` | the same question, answered twice |

## 2. The four parts

**A. What each spell does to a body: in the spell's own data, read by the game and the AI alike (owner, 2026-11-25: "can't it just intuit that from the spell data?").**
Today it cannot: `rocket_jump.tres` says only what it costs, and the numbers that lift a body are constants in the scripts (`RocketJump.BURN` and `TOP`,
`Updraft.LIFT`, `Geyser.WIZARD_LAUNCH`, `Tornado.FLING_UP`, `SpellData.step_max`). So each movement spell's data says what it does in a few shared words, about:

| It... | Numbers | Spells |
|---|---|---|
| carries the body along the stroke | how far | Shadow Step |
| drives the body up, or along | speed, how long | Rocket Jump, Tide Surf |
| throws whoever is in a place | speed and way, when | Geyser, Push, Tornado |
| lifts whoever stays in a place | pull, top speed, width, height | Updraft |
| changes how the body moves for a time | fall speed, pace, jump, how long | Featherfall, Wild Shape, Haste, double jump |
| leaves something to climb or stand on | size, how long to grow, how long it lasts | Liana, Frost Bridge, Lily Pads, Stone Wall |
| lets the body bear something | what, how long | Obsidian Armor, Deep Breath |

**The game moves the body from those same numbers**, by one law for each row, and the AI works out the path with the same law. Nothing is written down twice, so retuning a spell
retunes the AI. A new spell made of these words needs no AI code; a new kind of motion needs one new law, which game and AI then share.
A check casts each one for real and compares where the body went with where the law said (it was first planned that a tool would *learn* the numbers that way; now it only checks them).

**B. Where that gets it from here (`MoveReach`).** Lays the path that the law gives over the ground, stops it at rock, and gives where the body ends, when, and at what cost. It
starts from standing or from mid-air, so "jump, then step, then step" is not written anywhere: it is this question asked three times. A walk and a jump are moves like any other.

**C. The cheapest way (`MovePlan`).** One search, over ground the wizard has seen and the spells it holds. **The price of everything is seconds:**
- time to walk, fly, draw the stroke (a person's drawing time), or wait for a stair (6 to 12 s at a landing: it knows only what it has watched);
- stamina, as the seconds it takes to come back (`WorldNav.JUMP_COST` already works this way);
- harm, as seconds, dearer the more worn down the wizard is. Thorns and lava become a price, and a wizard pays it or goes round.

So "wait for the stair or go up some other way" needs no patience timer, and "burn the thorns or walk through them" can become the same sum.

**D. Doing it (`MoveDo`).** Walks to the spot, draws the stroke, steers, and compares where it is with where the path said it would be. Off by more than a little: it plans again,
in the air if need be. The stroke is made from the spell's own picture and its `targeting` (at the feet, along a line, ahead), so a spell of a kind we already have needs no code.

**Who asks:** travel and exploring (get there), the chase (get to them), backing off and fleeing (get where they cannot easily follow), dodging (out of this spot in time),
getting out of a pit. All of them call C.

## 3. What stays as it is

- **The limits of a person** (`18_human_limits.md`): only ground it has seen (inside the search, not checked afterwards), one stroke at a time, drawing and reaction times, no peeking
  at a stair's schedule.
- **The generator's gate labels**, to know that a world can be finished and which pages to lay. The AI stops reading them. (`Pages.openers_of` reads the AI's `WAYS` and
  `CLEARS`: those lists move to `Pages` before the brain's copies go.)
- **What a hazard does**: today each answers only `danger_at(point)`, yes or no. Each must also say how much it hurts and slows, by the same kind of law (`harm_at`), not by a list.
- **Strokes**: a new gesture shape or a new `targeting` still needs its drawing taught.
- **Swimming and flying** (`swim`, `SkyBrain`) come last, if at all.

## 4. How we know it worked

1. **A spell it has never met:** a test makes up a movement spell out of data, with no AI code, and the AI uses it to reach a page.
2. **An obstacle nobody named:** random gaps, ledges, pits and stairwells, random movement spells. Wherever a way exists by the laws of section 2A, the AI gets there.
3. **It says no when it should:** no way, or not enough stamina, and it goes elsewhere and does not stand still.
4. **The owner's own games:** castle seed 10042159 and jungle seed 6337254: share of time standing still, before and after, over many runs (games are not repeatable).
5. **`ai_trial.py`**, with nothing else running and no file edited while it plays.

## 5. The order, each stage stopping at a gate

| Stage | What | Gate before going on |
|---|---|---|
| 0 | The tests of section 4, written first | they fail today, for the right reason |
| 1 | The movement data and its laws, the game's movement spells moved over to them, and the check against real casts | every movement spell feels and measures the same as before (positions recorded before and after); the owner sees the list |
| 2 | `MoveReach` and `MovePlan`, not yet in the brain | tests 1 to 3 pass on paper; **the cost in milliseconds is measured with eight wizards** |
| 3 | `MoveDo`, and travel and exploring use it (switch `movement`) | tests 1 to 4 in play; full suite; AI drills |
| 4 | Hazards as prices | the jungle no longer needs a rule for thorns |
| 5 | Chase, flee, dodge, pits | `ai_trial` not worse |
| 6 | Delete `WAYS`, `LIFTS`, `LIFT_REACH`, `BrainMoves`' special cases, the stairwell hop | everything green with the old code gone |

Until stage 6 the old way stays behind the switch, so each stage can be compared with it and nothing is lost if one fails.

## 6. What could go wrong

- **Speed.** The present search is native and shared by all wizards; this one differs per wizard. The plan: walk with the native search, and try spells only at the edge of what
  walking reaches. Stage 2 measures it, and if it is too slow the design changes there, before the brain depends on it.
- **Moving the spells onto shared laws touches the game, not only the AI.** Done one spell at a time, with its path recorded before and after.
- **The real body is not the predicted one.** Wind, a slope, a slow, a blow in the air. That is why D watches and plans again.
- **Spells whose effect depends on the place** (a vine needs ground, an oak headroom, a Push is drawn to any size). Some will be approximate.
- **Harm in seconds is a judgment** that sets how bold the AI is. It is one number, tuned by `ai_trial`, not one per spell.

## 7. The owner's answers (2026-11-25)

1. Harm taken on purpose to save time (a few thorns, shallow lava): "yeah sure sometimes".
2. Spells spent on travel, with a reserve kept when a rival is about: "yeah sure sometimes".

So neither is a rule: both come out of the prices (health left, stamina left, whether a rival is near), and differ from one moment, and one wizard, to the next.

## 8. Where this is going: every spell, not only movement (owner, 2026-11-25)

"Every single piece of information about an individual spell to be in that spell's data so that it's scalable and so that AIs can just look there to learn about the spell and how to use it
rather than run trials to learn about it or go digging around the place... we just say 'here's a new spell and all its info'."

- **Data** holds everything true of one spell: what it does, how much, how far, how long, where it is cast, what stops it. **Code** holds only the laws, each written once for all spells, and
  how a spell looks and sounds. The game and the AI read the same data; no figure is kept twice (`speed`, `warning` and others are copies of script constants today, kept equal by
  `tests/unit/spell_facts_test.gd` (removed 2026-12-18)).
- **The measure, to be made a check that may only go down:** spell names quoted in `scripts/brain`. On 2026-11-25: 643, on 305 lines, all 75 spells (264 in `brain_combat`, 180 in
  `wizard_brain`, 78 in `brain_hand`). 30 of the 75 spells have no figures in their data at all. The goal is none, and no gaps. Chants are the same job (`RitualInput.RITUALS`).
- **What data cannot give:** a kind of effect no spell has had before needs one new law, and the AI one way to value it; after that every spell of the kind is free.
- **Movement is the first slice**, since it shows most in play. The words for describing an effect are to be drawn up for all 75 first, so movement is not done in a form the rest do not fit.

## 9. Stage 0, done (2026-11-25): the tests that fail today

- **`tests/checks/movement_drills.tscn` (removed 2026-12-18)** (24 drills, run by hand for now, not in the suite: most are meant to fail until stage 3). Bare rooms with gaps, ledges, pits, a loft over open air and thorns, a page, and
  the spells named; nothing labelled. A script with the real body and spells proves that 22 have a way (the other two have none, and the AI must refuse them). **The AI passes 5 of 24**: walking, jumping, three
  columns of thorns, and the two it must refuse. In all 19 it fails it stands still 97 to 100% of the time with no goal. With `labelled=1` (the room names its pits and faces, `RoomScan`) it passes the same 5. Why it
  does no better there was not looked into; the rooms of the game, whose labels are used (`tutorial_ai_check`), are built differently.
- **`tests/unit/brain_names_test.gd` (removed 2026-12-18)**: spell names quoted in `scripts/brain` may only go down from 643 (shown to fail when the limit is lower).
- **`tools/still_share.py`**: the share of time AI wizards stand still, from logs or from worlds it plays. Baselines: the owner's 37 worlds of 2026-11-24, before any change: castle 47%, jungle 45%, all 26%.
  Simulated, 120 s, 4 times each, with the map fix of `22` in: castle (seed 10042159) 34% still, 21% for nothing, longest 52 s; jungle (seed 6337254) 42% still, 27% for nothing, longest 97 s.
  So **the map fix did not end the standing still** (a 60 s run once made it look so). The two sets are not a before and after: they differ in seeds, length and who plays.
- Not written yet: the made-up spell (it needs the data's form) and random rooms (they need the laws, to know which have a way).
- Learnt on the way: a Shadow Step drawn at 72 degrees is not read as one (55 is), so how steep a stroke may be is part of what a spell's data must say; ground is rounded at its edges, so the last column before a drop
  slides a body in.

## 10. Stage 1, first part (2026-11-25): the movement of 17 spells is in their data

- **`Spell.parts`** (the `.tres` files) holds it, in the terms of chapter 24: Shadow Step, Rocket Jump, Featherfall, Updraft, Push, Gust, Geyser, Tornado, Tide Surf, Liana, Lily Pads, Stone Wall, Sinkhole,
  Wild Shape, Golem, Obsidian Armor. `Spell.effect_of(term)` gives an effect with its part's where and when. **`Motion`** (`scripts/spells/motion.gd`) is the laws that turn the numbers into movement: the
  game moves the body by them, and the planner is to predict by them. **`BodyStates`** (`scripts/wizard/body_states.gd`) says once what each state does to how a body moves. The scripts' old names for these figures
  (`Geyser.WARNING`, `SpellData.step_max`, `Wizard.FEATHER_FALL`...) are read from the data: tests and the frozen brain still use them.
- **Checks:** `movement_paths_check` (quick set): 72 paths, recorded before anything was moved over, all the same after; it notices a change of 1%. Where a spell is *meant* to move differently: run it with
  `update=1 only=NAME` and look. `tests/unit/spell_parts_test.gd` (removed 2026-12-18): every part is in the shared terms with the numbers it needs. Changing one number in the data was shown to change the play of eleven spells.
- **The full suite:** 150 checks, one failed (`movement_paths_check`, for Tornado, whose throws hung on other dice; the check now sets its dice, and was recorded again from the old script; it passes).
- **Left of stage 1:** Frost Bridge, the chants that move (double jump, haste), what pulls and drags (Black Hole, Supernova, Thorn Whip, Water Jet, Thunderclap, Flytrap), how steep a stroke may be, and what is thrown
  other than a wizard (recorded nowhere yet). What Lily Pads, Stone Wall and Sinkhole leave is not in the recorded paths.
- **Found on the way:** an AI asks for a pace of 300 (`WizardBrain.WALK_SPEED`), and `Pad.walking` holds it to that, so Haste, Adrenaline, Jolt and Wild Shape make no AI faster. To be mended by the planner, which must
  ask for what the body can do; a jump's reach is worked out from the speed, so it is not a matter of changing the constant.
- **Second part, the same day:** Frost Bridge (two parts: on water, on ground), Skystep and Swift Feet (`RitualInput.RITUALS[id]["parts"]`, `RitualInput.effect_of`). How steep a flick may be is no spell's own: within 20
  degrees of upright a straight stroke is Moonbeam's on the Umbramancy buttons (`StrokeReader.straight_means`, which the game and the planner both ask). How a body falls, steers in the air and sheds a shove is in `Motion` too.
- A static figure read from the data must not be read through a script that itself reads the data as it loads (`IceSheet` through `FrostBridge`), nor may `Spell` or `Motion` reach into the arena's scripts: the spells then
  load before their own script has, with no parts.

## 11. Stage 2 (2026-11-25): the planner on paper, not yet in the brain

- **`MoveMap`** (`scripts/brain/move_map.gd`): the ground as tiles, the moves on foot, the edges of floors, and `edges`: what each spell does from each place, worked out once and kept for all the world's wizards.
  **`MoveBody`**: a body pictured moving by `Motion`'s laws. **`MovePlan`**: the search. Nothing in them names a spell. `work(units)` goes on a little at a time; the work is counted, not timed, so that the game stays
  the same on every machine.
- **Checks:** `tests/unit/move_body_test.gd` (removed 2026-12-18) sets the pictured body against the real casts recorded by `movement_paths_check` (walk, jump, drive, lift, throw, carry, slow fall: within 26 px, up to 70 late in a Geyser's fall,
  where the real one is a little higher). `tests/unit/move_plan_test.gd` (removed 2026-12-18): **all 24 drills right** (a way in 22, none in the two refusals); a spell made up in the test is used, and refused when too weak; only seen ground; prices.
  **A way on paper is not a way walked**: that the real body can follow it is what stage 3 proves.
- **In real worlds** (`tests/tools/plan_cost.tscn` (removed 2026-12-18), places wizards start to one of the four nearest pages, four random movement spells): a way in every one of 24 plans in each of six biomes and the two castle seeds; on foot alone
  9 of 24 and 7 of 24 in the castles (no stairs in this map yet: it is tiles only). Lava and thorns are not in the map yet either, so "on foot" in the open worlds may cross them.
- **Cost.** At first 4,400 ms a plan. Now in the open worlds median about 10 to 20 ms, worst about 230; in the castle median about 200 to 260 ms, worst about 1.1 s; the same thought again 40 ms. The longest single slice asked to be
  a millisecond: 6 to 7 ms, most far less. So with 2 ms a frame shared by eight wizards, a castle's first thoughts take some seconds and later ones a few frames.
- **What the planner does not use yet:** what leaves a floor (Lily Pads, Frost Bridge, Stone Wall) or a pit, what drives along the ground (Tide Surf), other bodies (Wild Shape, Golem), what throws to a side by chance
  (Tornado) or only ahead (Gust).
- **To come in stage 3:** stairs, vines and other moves the world has (`links`, `climbs`) with the wait for them as a price; hazards as a bar until stage 4 prices them; planks; the map kept right when ground is dug or walls raised.
- **Found on the way:** `tests/tools/ai_arena` (removed 2026-12-18) ignores `biome=` and `mode=duel`'s choice of a flat world: `World` begins the match anew, which clears `MatchState.forced_biome` (asked for jungle and for ashlands, got a castle both
  times). So the duel trials of `ai_trial` were fought in whatever world the seed gave. And an AI wizard hops at a seam in level ground now and then (recorded after a Shadow Step).

## 12. Stage 3, first part (2026-11-25): an AI wizard goes by its plans

- **`MoveDo`** (`scripts/brain/move_do.gd`, `brain.go`) thinks (a little each frame), walks the legs on foot with `WizardRoute`, stands, draws, leans over at the height the plan said, and thinks again when it comes down
  elsewhere (`MISS` in a match log says why). A stroke is made from the spell's gesture and how it is aimed. The switch is `movement` (`AI_OFF=movement`). `WorldNav.ground()` is the map (made when first asked for; `World`
  says what is in it, without the floors the old map pretends over crossings), with the world's own vines and stairs, a stair reckoned at 12 s of waiting.
- **Asked when:** no page can be walked to (`BrainTravel.take_to_its_spells`), and when it is held up on its way by a stair or by danger (`_take_another_way`). Not yet: choosing where to explore, the chase, fleeing, pits.
- **The drills: 23 of 24** with the real body (5 before), with each of four sets of dice, though they were looked at while it was made. `loft: Shadow Step` fails: its proof draws strokes at once, and at the speed a stroke is drawn, with the view sliding, it may
  not be possible. The planner knows that limit (`_steady`: the same measured figures as `BrainHand.drag_ok`).
- **In real worlds it has not yet cut the standing still.** Castle and jungle, 3 matches of 120 s each, the same dice on and off: still 37% and 35%, for nothing 24% and 24%; pages read 322 and 309; falls
  7 and 9: no difference that means anything. Why, seen by replaying the very moments: **(1)** in the castle those who stand at a stair mostly hold nothing that would get them up it (Tornado, Featherfall, Tide Surf or nothing), and a stair that swings among
  two or three landings, 6 to 12 s at each, may be away for 30 s; **(2)** in the jungle they stand before **ponds of piranhas** on their way: the old map's way goes through the pond, the danger check will not let
  them in, and they hold nothing to cross it with; **(3)** one hangs on a vine for 40 s (`climb_hang`).
- **A bug mended on the way** (`leapover`): a leap over thorns was never made, because the danger check saw them ahead, backed off, and the jump was already marked as made (`WizardRoute.leaps_over`). It did not change the figures above.
- **Next:** a price on harm (stage 4), so that a pond or thorns is waded by one who can afford it and no way is planned through one who cannot; exploring by what can be reached with the spells held, and by the stairs that stand
  ready in sight; the vine.

## 13. The measuring tools were not doing what they said (mended 2026-11-25)

`MatchState.begin` cleared `forced_biome`, so `ai_arena`'s `biome=` and the flat worlds of `mode=duel` did nothing, and `soak_check` played portals for graveyard and sky, jungle for castle, and ashlands for ocean. Now `MatchState.first_biome`
says where the next match begins. `soak_check` passes in all nine. **Duel trials before this day were fought in whatever world the seed gave.**

## 14. Stage 4: harm on the way, what ends it, and the top of water (2026-11-25)

Nothing here pairs a spell with a thing. A thing in the way says what it does; a spell says what it is made of; the planner puts the two together.

- **Perils** (`scripts/spells/perils.gd`). Anything that harms or hinders whoever goes through it answers `peril_at(point)` (`harm` a second, `pace` kept, `jump` false where it holds a body, `after`: what it loses for having got in at all, `kind`), `peril_box()` and `undone_by()` (the stuffs that end it). Thorns, piranhas, spikes, gas, lava ponds and mud do. A new one answers the three and is in one of the groups `danger`, `shoals`, `perils`, `ponds`. The box is round where it harms now, as tight as is cheap to say; the plan and the memory ask all over it (`Perils.somewhere_in`), not only at its middle, and take it for harmless only if nowhere in it harms (#286).
- **Spells** have `made_of` (from chapter 24) and, where they reach somewhere, a part with `{"do": "touch"}`. An `undo` leg casts whatever is made of a stuff that ends the thing.
- **The price.** A harm costs seconds (`MovePlan.HARM`, dearer the more worn), and a crossing may cost at most a share of all it has that depends on what it is for (`MoveDo.WORTH`) and grows while it is held up (`balked`). What is begun is finished unless it hurts far more than reckoned.
- **Rides.** A spell that lays a floor over water (`floor`, `needs: water`) or carries one along (`with`, `over: water`) gives a `ride` leg. A laid floor is drawn a stretch at a time (what is on the screen), priced at its drawn size.
- **Getting out** (`MoveDo.get_out`): the nearest harmless standing place, by any means, for 2.5 s, and then the old reflex has it. Letting the plan answer before the reflex was tried and was worse (63 bites against 34): do not repeat it.
- **Laws made general on the way:** lightning shocks what lives in water and lights plants (`Elements.lightning`), so Jolt does as Spark does; an unseen pool has a level (`Pond.level_at`), so an AI off the person's screen can grow Lily Pads.

**What the measurements taught.** A goal at the bottom of a pond was the cause of nearly all the worst bites (it "arrived" there). A body slowed by water was thought to leap nine tiles. Wizards stood on branches of great trees that the map of the ways has not got, straight over their next step, for ever: they drop now (`WizardRoute.steer`). A wizard jammed in rock and struggling is put back where it last stood (`Wizard._get_out_of_rock`); it must never move one that stands quietly (the world's tiles call some open ground rock: it yanked a person's wizard in `raise_dead_check`).

**Final figures** (castle and jungle, four matches each, for nothing): castle 24% to 9%, jungle 27% to 13%. Bites 24 against 34, pages 487 against 441, falls 27 against 19. On a fresh sample (seeds 521 to 524, eight matches each way, 2026-11-25) falls were 18 and 18, bites 5 against 19 and harm from the world's thorns 460 against 1070, so the first difference was chance. Thorns say `still: 0` (they prick only a walker): a wizard that stands in them keeps quiet and thinks, rather than bolting (one lost 192 in two seconds to four stacked thickets of its own). **Something to stand on, leapt from** (later that day): a slab raised as the stroke leans (Stone Wall: a ramp at 36 degrees, or a plank over a gap) and a branch no more than 112 px up are mounted and leapt from (`MovePlan._stand_on`, `MoveDo._mount`). Left out on purpose: Gust (a shove too weak to carry anyone), Sinkhole (a pit with a floor), Wild Shape (one-hit health for a pace the AI's walking cannot use) and Golem (half harm at half pace is no gain, and it jumps low). A stroke that says only which way and how far is drawn where it fits on the screen (`MoveDo._on_its_screen`): that was the whole of the failing drill "loft: Shadow Step". All 50 drills pass.

## 15. Stages 5 and 6: the chase and the crossings (2026-11-27)

- **The chase** is the planner's: a rival high overhead, behind a wall or across a drop is asked for as any place is (`BrainCombat.chase`, `cut_off`). The lists of lifts and the stairwell hop are gone.
- **Crossings** are the planner's: `BrainMoves` and `WizardBrain.WAYS` are gone. A wizard that cannot see the far side makes for the nearest place it can look from.
- **Chants** with `parts` join the kit as a spell does (`MoveDo._said`). **States** say what harm they keep off (`BodyStates` `proof`), and a thing in the way says its kind (`peril_kind`): black glass and heat, a held breath and gas. The pretend body takes the Skystep jump.
- **A shoal** says how far one strike reaches (`undone_reach`), so a wide one takes several.
- **Solid things the ground has not got** (a raised wall) are filled into a small piece of the map, made from what is on the wizard's screen (`MoveDo._ground_seen`).
- **The waiting room** now maps itself for the sparring partner. Before, the partner's planner had no ground and threw script errors.

## 16. Cover, clearing, fleeing, and the long trial (2026-11-27)

- **What a spell clears and how it covers are in its data** (`Spell.clears`, `strike_reach`, `covers`, `cover_lasts`; read through `SpellData.that_clear` and `that_cover`). `WizardBrain.CLEARS`, `COVERS`, `COVER_ALL`, `LASTS` and `STRIKE_REACH` are gone. With several shooters a shield is now taken first, as the old comment meant it to be (cost order had undone it). Not moved: how each is *drawn* at a gate (`BrainHand.gate_stroke`) still goes by name.
- **Fleeing** (`BrainCombat.flee`, switch `flee`): badly hurt, backing off and up against a drop or a wall, it asks the planner for somewhere well off on the other side, and may spend what it keeps for a fight. Drills `flee: cornered by a wall`. Dodging is left to the reflexes: it is quicker than any plan. In matches it hardly ever comes up: a `quad flee` trial came out level (+0.00 +- 0.08 over 9 pairs, the first six identical).
- **A statue** that shoots a wizard with nothing to cover with sends it back out of its sight (`WizardBrain._back_out_of_sight`). This was the death in `cross_check` on seed 140 that had been put down to the lava pit: it was wrong, there is no lava there.
- **The long trial** of stages 5 and 6 against the brain before them (`quad`, 30 pairs): places better by +0.15 +- 0.13, 55% of games won, damage taken 193 against 210. Not proven better, and not worse.

**Not done:** the double jump on its own does not clear the 640 px pit of seed 140.

## 17. Attacks are chosen from what the spells do (2026-11-27)

The owner: "Get the AI to choose what to do based on the stats and numbers and data of what a spell does, how much damage it does, what statuses it applies, where it moves them, the opponent, all that stuff." (A first try that only moved the old hand-set weights into the spells' files was not what they meant.)

- **Each of the 43 attacks says what it does** (`Spell.strikes`, terms over the field), with the figures its own script has. **Each state says what it takes from a body** (`BodyStates.TABLE`: `cast_lost`, `move_lost`, `takes`).
- **`AttackValue` values any of them** in points of maximum stamina: harm with the laws (heat sets alight, the wet take lightning hard, force breaks ice, a curse), the chance it lands (draw time, delay, flight, how wide it is, whether the rival can move or is busy), what its states take away, what a soaking or an oil slick sets up, where its throw puts them, what it does to the caster, and its cost against what is in hand.
- **Gone:** the table and every list of names that went with it (`WORTH`, `PLACED`, `SHOTS`, `OWN_HARM`, `_cleverness`, `_combos`, `_laws`, `_thrift`, `_by_numbers`), the old attack sums in `SpellFacts`, and the spell figures `speed`, `warning`, `hold`, `share`, `reach` (seven `warning` figures were untrue, chapter 24 section 3). Spell names quoted in `scripts/brain`: 504 to 257.
- **Measured** (`quad reason`, 30 pairs, against the old table): won 62% of games, damage taken 187 against 206, places +0.12 +- 0.17. Not proven better by places; not worse.
- **Two drills now check their titles from the spells' data** instead of a hand-picked list of names: "throws little at a rival it has seen raise a Barrier" and "turns to blows that break the ice".
- **Not covered:** how each is drawn and aimed (`BrainHand`); heals, defenses and the quick answers; spells with no attack stroke (Geyser, Gust, Push, Shadow Step). The figures at the top of `AttackValue` are judgments.

## 18. Heals, defenses, answers and strokes from the spells' data (2026-11-28)

The owner: "keep going with those things you said you didn't do yet."

- **Four more attacks** weighed: Push, Gust, Geyser, Shadow Step (`by` "dash").
- **Self-help spells** say what they do (`Spell.helps`, rest times included) and `HelpValue` values them in the attacks' points. The hand weights, `TEND_REST`, `SPRAYS` and the old heal and defense sums are gone.
- **Answers** to a shot (turn it, shield, be carried off) are found from `Spell.parts` and `covers`; to a rival too close, from the seconds each spell buys and what it does to them.
- **Strokes:** where each shape is drawn is `Spell.drawn`; `BrainHand` has no spell names. Compared side by side with the old code, every attack and self-cast stroke was the same; one gate-crossing stroke moved 10 pixels.
- **Falls do no damage**, and since 2026-11-28 the AI knows it (section 19).
- **Fixed on the way:** Tide Surf counted as an attack only within 26 pixels.
- **Spell names quoted in `scripts/brain`:** 257 to 83.
- **Found by matches:** it cast about 40% less than before. Two causes fixed: it chose spells whose stroke would not fit on its screen (`BrainHand.can_draw`), and it counted a shove as breaking a rival's stroke (only a big hit does). After: 60 games against the AI of commit 74c0e5ee, 50% won, damage taken 198 against 215.
- **Two drill bars lowered**, because more spells now share each choice: saving dear spells for a helpless rival (0.020 to 0.015), rocket lift with a rival on it (0.10 to 0.02). The ledge, window and rocket drills read the same behavior as before.

## 19. Falls are nothing; the AI plays the tutorial (2026-11-28)

The owner: "Falls cause no damage in this game so make sure the AI knows that", and: the same brain as in a match, told only to reach the end of the tutorial.

- **Falls:** a rival at a ledge draws no shove; a wizard backs or sidesteps off a drop unless what lies below hurts or there is no way back up (`BrainCombat.bad_drop`); Featherfall for a long fall only when it lands on something that hurts. The ledge drill is removed. Not changed: an AI wizard below the bottom of the map still dies, while a person is put back.
- **Rooms lied to the planner:** it was given the room's bridged map, so a pit or pond looked like floor (`RoomScan.build_nav` now gives it the real ground too, as a match's world does).
- **Strokes off the screen** were refused and tried again unchanged: the vine is sized to the screen, and a stroke at a gate is moved onto it (`BrainHand.fitted`).
- **Rounded cliff tops:** it climbs higher when its vine stands off from where planned, and lands in from an edge.
- **Result, wrong after a first fall (see section 21)** (`tests/checks/tutorial_ai_check.tscn -- seconds=900` (removed 2026-12-18), `WIZARD_SEED` 1 to 5): 4 of 5 reach the exit in 362 to 380 s, put back 3 to 6 times (the giant once each run, the second pit, the stretch where one blow is death). Seed 2 stays at the brick wall (column 322).
- **What it has that a person does not:** `RoomScan` hands it the whole room (where every obstacle is). It has no wish to hurry, and does not remember what killed it.

## 20. The gauntlet (2026-11-28)

**Removed on 2026-11-29 (owner: not fun or useful).** What follows here and in the next sections about it is history; the fixes stand, and `gauntlet_sense_check` is now `room_sense_check`.

`scripts/arena/gauntlet.gd` (single player menu, "Gauntlet"): a hard course for the person and for an AI wizard, to see what each CHOOSES. All pages lie at the start. A course is data (`Gauntlet.COURSE`); another scenario is another course. Nothing in `scripts/brain` knows it.

- **Do not make it pass.** Fix faults of the course (something that cannot be done or reached); leave the AI's choices alone until the owner has judged them.
- **Records:** every run in `user://gauntlet_logs` (MatchRecorder, plus `gauntlet` records). `python -I tools/gauntlet_report.py [--runs] [--out FILE]` sets the runs side by side, place by place.
- **AI runs:** `tests/checks/gauntlet_ai_check.tscn -- seconds=1200 level=9` (removed 2026-12-18) (by hand; `start=N` for one place; `WIZARD_SEED=n`). Runs in a check (`WIZARD_CHECK`) are not recorded.
- **Unfair to the person:** the AI is handed the whole room's layout (`RoomScan`); a person sees a screen.
- **Course limits:** ground stands between 7 and -4 rows from the flat line; no drop that the ground later climbs back out of (it is read as a pit).

## 21. What the first six gauntlet runs showed, and the fixes (2026-11-28)

The owner, on the runs: "No AIs were able to get past it? Sounds like they need to be improved". Each fault found was general; nothing knows the gauntlet.

- **A throw pictured wrongly.** `MoveBody` stopped a thrown body against a ledge's lip that the real one, its soles round, slides over (`CORNER` 18 px when thrown, `SNAG` 3 walking). So plans were made on flights that went elsewhere.
- **A failed flight was tried again for ever.** The casts of a flight that did not come down where meant are kept in `MoveDo.failed` and left out of later plans, past a fall (`PlanWays.cast_key`). A flight that ends in death is not caught by this: no landing is seen.
- **A room never marked a gate open.** In a match `WorldGates.watch` marks it; in a room nothing did, so a wizard cast at empty air until `CLEAR_TRIES` ran out (the "Ignite 14 times at the thorns"). `BrainGates.gate_open` now goes by what still stands.
- **It dropped boulders on its own head.** What falls from the sky and hits its caster (`strikes`) is not cast from closer than its width and two tiles (`BrainGates.stand_clear`).
- **A fall made it untouchable.** A brain's wizard brought back by a room's `revive` kept the collision layer of the fallen (`_pass_away` changes it a moment later than `revive` put it back), so the book did not see it finish and area harm passed through. Every AI run of a room before this (the tutorial's too, section 19) is better than the truth from its first fall on.
- **Two script errors** found by the runs: a creature fended off was recorded as a gate with no place (`outside`); a shot whose caster had been removed (a fallen AI wizard fades) errored every frame, in matches too.
- **Measured after (level 9, seeds 1 to 6, 1200 s):** all six reach the book, in 6:02 to 19:08, put back 2 to 9 times (before: none; four were put back 25 to 87 times at the last pit, two stood worn out at the first cliff). The tutorial: 5 of 5 in 251 to 258 s, put back 15 to 17 times (these replace section 19's figures, taken while it was untouchable after a fall). It still repeats what just killed it: seven falls running at the tutorial's first eye.
- Checked by `gauntlet_sense_check`. Still open: choosing among clearing spells is still cheapest first (measured, the three gas answers each take about 2 casts, so nothing shows it is wrong yet); a wizard worn to almost no stamina can stand where it is for the rest of a run.

## 24. No typed waits on self-help spells (2026-11-29)

`helps.rest` (the old hand table `TEND_REST`, only moved into the data) and `HelpValue.LEAST` are gone. A light scores nothing where it is already lit, or if it would show the way for
less time than its stamina takes to return. Other spells score nothing while `still_stands`. `tools/ai_rules_check.py` and `tools/ai_follows_facts.py` measure it (both still fail).
`still_stands` looks for the nodes the last cast put into the world (`Wizard.made`), on screen, and a wall only between the two; the timer and `WALL_STANDS` that stood in
its place for a few hours are gone. **Not right yet:** a pacing wizard does not light the cave, because the rule takes its speed of the moment. Nothing weighs "cast nothing". The recharge threshold, the pauses between attacks,
the chants and the typed multipliers in `AttackValue` are untouched.

## 25. A price on stamina (2026-11-29)

The owner: stamina is kept to answer and to punish, and the old way is not to be kept ("If it's not the way we want it to work it's not worth having at all"). So the threshold,
the gaps after a cast and the attack minimum are gone. `StaminaPrice` says what a cast is likely to lose later (answering, punishing, and a better attack a moment from now), and a
cast is made only if it is worth more. Last measured against the old rules before they went: 60 duels, 25 won, 25 lost, 10 drawn, 0.557 of the damage.
**Open:** run dry out of attack range it does not stand to recover (`duel_check`): standing still, the only way stamina returns, is not yet weighed against moving. It does not
reach the ledge in `brain_spells_check` Tornado (cause not found). The drill "keeps its dear spells back when running low" compares a switch that no longer exists.

## 22. A room is no different from a world: it knows only what it has seen (2026-11-28)

The owner, on hearing that a room's AI had a fault a match's did not and was given every obstacle: it should use the exact same brain as in a match. The brain's code was
the same, but what it was told was not, and in a match too it was told every obstacle in the world. Changed:

- `BrainNotice` (`brain.notice`) is the one door to obstacles, crossings, statues, portals and air pockets: nothing is known until it has been in plain sight.
- A room's ground is known only as it is seen, as a world's is (`sight_is_limited` is gone).
- A room lists no creatures, as a world lists none; a creature is struck when it comes at the wizard and is in view (`creature_ahead` is gone).
- A cleared obstacle is told the same way in both (`WorldGates.is_cleared`).
- A room's way out stays known: a person's screen has an arrow pointing at it.

**Still short of a person** (`knowledge_check` lists the group reads): hazards are asked about wherever a question falls (lava, thorns, spikes, piranhas, ponds, fires);
the map of ways itself holds what bars it (thorns not yet seen already shut a way, and a way is rebuilt the moment an obstacle goes, seen or not); a square counts as seen
when it is on the screen, dark or not. A room's list of obstacles is still made by `RoomScan` from what stands there, and a world's by its generator.

**What it did to the runs (2026-11-28).** Six gauntlet runs: none finish (all stop at place 3); five tutorial runs: none get past the first pond (all finished before).
One run of each with the room's ground known whole again (obstacles still learned by sight): the tutorial reached column 392 and the gauntlet column 443 in 400 s. So it
is the ground limit that stops them: the brain's planning has leaned on knowing the whole room. Matches already had that limit. `movement_drills` now fails: its page
starts off the screen, so the brain no longer knows of it. Neither is mended; the owner is to say how the brain should set out over ground it has not seen.

## 23. Setting out over what it cannot see (2026-11-28)

The owner approved two rules, the same in rooms and matches, with nothing about any one room, obstacle or spell.

1. **When it cannot see the far side of a crossing, it may set out over it** with whatever carries it farthest, and looks for the landing on the way. `MoveMap.supposing`
   makes a picture of the ground from what it has seen only: past that, each row goes on as last seen, and ground to come down on lies some way off at the row it began
   from. `MoveDo.ask_over` looks for a way there by its spells, the farthest first (`SUPPOSE`). Coming down safe and farther on than it began ends that way, and it looks
   again from there. `BrainGates.cross_by_plan` tries this before walking to a lower place to look from: walking down first took it into the pit, again and again.
2. **After a fall it does not draw the same thing again.** Strokes drawn in the last few seconds (`FELL_FOR`) are not trusted again from about that spot
   (`MoveDo.failed`) when it is killed, when a way into the unseen comes down short or somewhere else (being put back counts), or when such a flight never ends.

`gauntlet_sense_check` guards both: nothing really there goes into what is supposed, and at the tutorial's wide pit, far side off the screen, it gets across.

**Faults the runs then showed, all general, all mended the same day.** A leap may pass over two crossings (statues watching a pit), and only the first was read
(`BrainGates.tolls_between`). The pit's own near brink counted as its far side, so it walked there instead of setting out (`_far_is_past`). It dropped into places it
could not walk back from just to look (`_walks_back`). Not about movement: a weak wizard backing from a close rival pushed into a wall instead of running out past
them (`BrainCombat.shut_behind`).

**What the runs showed after (2026-11-28, last batch, without the cornered fix, which no run alone meets).** Tutorial: four of five finish (340 to 551 s; about 255 s with
the whole room known; none of five finished with seen-only ground before these rules); the fifth stays at the wide pit near column 232. Gauntlet: two of six finish
(375 and 601 s); the others stop in place 5 at 7 max stamina, loop near the last climb, or run out of time. `movement_drills` fails the same 26 of 60 as before the
rules: its page starts off the screen.

**Why the drills had fallen to 34 of 60 (2026-11-28; the "page off the screen" reading above was wrong).** With the room already seen they reached only 36. Three faults
did it. It wandered off while still working out a way by its spells, which began the working out again for ever (`take_to_its_spells`, `flee`). `explored` both listed
places not to look at again and what ground it had seen, so emptying it forgot the room, and giving a place up counted it as seen (`BrainExplore.seen` is now its own
list). And "looking again" dropped it into pits it could not leave (`BrainExplore.DEEP`). The drills now start with the room seen (owner) and pass 60 of 60.

**Standing to think must not hold back purposeful goals.** The first form of that fix stood still whenever a page was being thought about, and the tutorial went from four of
five runs finishing to none: it never turned to the brick wall. Only exploring is held back now (`BrainTravel._page_thought`). No check runs the whole tutorial, so the suite
passed with it broken: run `tutorial_ai_check` after any change to how goals are chosen. After the fix: tutorial four of five (340 to 551 s; one stays at column 232),
gauntlet five of six (383 to 757 s; one stands at column 261 worn to 7 max stamina).


## 26. After the old rules went (2026-11-30): running dry and the Tornado ledge

- **Tornado ledge:** the AI drew a new whirlwind about every half second while the last still stood (drawing about 88% of the time, so it never moved). Now an attack that
  leaves a thing where it was put (`AttackValue.STAYS`) is worth nothing while its own still stands between it and its rival (`AttackValue.still_between`, looked for,
  not timed). The check passes, but at 59.4 of its 60 s; `chase` finds no tile to stand on at that ledge (the check's own platform is not in the world's ground).
- **Running dry:** out of attack range it never asked whether it was short, and it walked at a far rival regardless. Now it asks (`BrainCombat._short_for_an_opening`:
  could even an opening be paid for and be worth its price) and does not close in while short (`footwork`).
- **Open:** `duel_check` still fails its dry line (1 cast, wants 0): with 20 stamina it threw a 16-cost Ignite, because a rival who has never attacked gives a rate of 0 and so
  little to save for. For the owner to decide; the check is unchanged.

## 27. Everything the stamina decision should weigh (owner, 2026-11-30)

Owner: the AI should have all the information it can reasonably gather to make the best decision at the time. **None of this list is optional, and it is not complete:
add to it.** Only what a person in its seat could know (ch. 18): what it has seen, its own book, the rules of the game. Never the rival's book or stamina.
Every item changes one of three things in `StaminaPrice`'s one sum: a **need** (what stamina may be wanted for), its **rate** (how likely), or its **worth**. No rule per item.

Sources: utility-based considerations (Game AI Pro 3 ch. 13, https://www.oreilly.com/library/view/game-ai-pro/9781351647748/xhtml/25_Chapter13.xhtml ,
https://en.wikipedia.org/wiki/Utility_system ); inferring an opponent's hidden hand from play (Bayes' Bluff, https://arxiv.org/abs/1207.1411 ); a rate with a
starting belief that evidence overrides (Gamma-Poisson, https://cran.r-project.org/web/packages/glmbayes/vignettes/Chapter-02-S04.html ).

| Item | Changes | Built |
|---|---|---|
| attacks seen from the rival | rate | yes (count only) |
| a starting belief that a rival will attack, before any is seen | rate | yes |
| which attacks they have shown (its own book says nothing of theirs: pages come in copies, #205) | rate, worth | yes (`BrainBelief.chances`) |
| their likely stamina, from counting what they cast and whether they stand | rate, worth | yes, for when they can next attack (`BrainProfile.likely_stamina`); not yet for pressing them |
| how often they fall open | rate | yes |
| standing still, mid-chant, silenced, holding breath | rate | partly (`open`) |
| range, cover, whether either can reach the other | rate | no |
| third parties (wizards, giants, skeletons) and whom they are after | rate | no |
| own perceived strength and theirs | worth | no |
| how near death either is; maximum stamina; Second Chance; a finishing blow | worth | no |
| states on either (wet, oiled, hexed, ...) | worth | partly (attacks only) |
| other wizards it can see watching or fighting near (NOT how many are left: ch. 18, limit 8) | worth | no |
| getting out: lava, volcano, closing walls, collapse, deep water, snail, portal about to go | need | no |
| getting somewhere: a page, a portal, higher ground, a gap | need (replaces REST_BELOW / REST_UNTIL) | no |
| healing, washing off a state | need | no |
| light, in the dark or about to be | need | no |
| safe places to stand and get stamina back | price of stamina | no |
| chants (cost none; unlimited stamina), blood spells, Leech, bear and golem | price of stamina | partly |

### 27a. More to weigh (added 2026-11-30; still not complete)

| Item | Changes |
|---|---|
| how the rival moves: closing in, keeping off, standing to recover | rate |
| how they dodge and answer shots (what each attack is likely to land) | worth |
| what is in force on either: shields, armor, haste, Adrenaline | rate, worth |
| what already stands in the world (walls, fires, whirlwinds) | need, worth |
| chants heard or seen being said, and what they give | rate, worth |
| shots and strokes on the way now; sounds from off screen | rate |
| who last hurt whom, and whether they are after it | rate |
| the place: dark, rain, deep water and breath, open sky | need, price of stamina |
| a collapse or closing walls once it can see or feel them (NOT the clock: ch. 18, limit 8) | need |
| what it has seen of others' books: pages they took, fallen books | rate, worth |

More sources: modelling other agents, a survey (https://arxiv.org/abs/1709.08071); opponent modelling against adversaries (https://www.doi.org/10.1613/jair.1.12889);
influence maps for threat and ways out (https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter30_Modular_Tactical_Influence_Maps.pdf); accept-or-reject use of a limited
stock (https://arxiv.org/abs/1906.06361). Found by search; read only as far as the summaries.

**Built so far (2026-11-30):** `StaminaPrice.needs` holds the needs as a list for the rest to plug into; a rival is taken to attack before one is seen (one attack in one cycle,
outweighed by what is seen). `duel_check`'s dry line still fails.
