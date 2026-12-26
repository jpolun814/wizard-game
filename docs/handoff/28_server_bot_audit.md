# 28. Server-bot audit (2026-12-05)

**Since 2026-12-23 (#94)** `brain_gates.gd` and `room_scan.gd` are gone, so every row and finding below about gates, crossings or the lab's room scan no longer applies.

**Audit only.** No game code, check or data was changed. The only file written is this one. Method: Grep over `scripts/brain/` and the brain's calls into `scripts/wizard/`, then reading each hit in context. Nothing was run: no probe scene, no headless match. Every class below comes from reading the code, and each UNSURE row says what to run to settle it.

Goal (owner, the server plan): the AI wizards run on a dedicated server and play as a connected person would. They read only what a player at that wizard could know, and act only by sending the inputs a person would send, one command per tick (the Valve Source server-side bot model, https://developer.valvesoftware.com/wiki/Server-Side_Bots).

Chapters read for this audit: `AGENTS.md`, `11_network_play.md`, `06_enemies_and_ai.md`, `18_human_limits.md`, and the last section of `17_redesign_plan.md` ("Done in one rewrite"). Not read: `23_movement_planning.md` sections 27 and 27a, and `25_ai_decisions.md`. See "Not checked" at the end.

---

## Summary

**Reads: 104 rows classified.** 52 limited (a person could know them), 29 UNLIMITED, 23 UNSURE. (The count moved after the full read of the planner files on 2026-12-05: five UNSURE rows became UNLIMITED, and four rows were added.)

**Writes: 69 sites classified.** 27 THROUGH a person's channel (the pad, the pen, walk, claw, slam, smash), 40 DIRECT, 1 UNSURE, 1 RULE (the game's own rule that breaks a stroke when a wizard is hit, which a person gets too).

"Site" means one read or write line, or a group of adjacent lines doing one thing. These are not token counts.

**Verdict:** the brain cannot run on a server as it is. It needs changes in three areas, below.

### The three most serious findings, in plain words

1. **The brain knows things its wizard could not see.** It knows the collapse clock (`brain_goals.gd:148`). It knows a rival's exact place and speed while hunting them with Hunter's Mark, when a person sees only an arrow at the screen edge (`brain_sight.gd:38-39`, `brain_picture.gd:60`, `wizard_brain.gd:341-355`). It reads the hit points of creatures (`brain_picture.gd:153`) and how long a rival's stroke has left (`brain_picture.gd:201`). Its route planner plans over the world's own map, with gates and dug ground as they are now, not as it has seen them (`world.gd:501-507`, `world_nav.gd:80-83`). Worst of all, it reads pages, portals, gates, snails and water it saw earlier as they are now, not as they were when it last looked. A page that someone else took off-screen is known to be gone the moment the node is freed (`brain_notice.gd:275-285`, `brain_goals.gd:236-237`, `brain_travel.gd:552-566`, `brain_gates.gd:344`, `brain_places.gd:265-269`).

2. **The brain acts through shortcuts a person never has.** Its chants are said with full power and no typing (`brain_chant.gd:85` calls `wizard.chant`, which reaches `Rituals.said_by` with `power := 1.0`, `rituals.gd:73-84`). Its page reads call the arena directly (`brain_travel.gd:566`). It sets facing (`brain_hands.gd:258,262,266`, `wizard_brain.gd:293,296`, `sky_brain.gd:38,41`), jumps (15 sites, via `Wizard.request_jump`) and drops (4 sites, via `Wizard.drop_through`) on the body directly, rather than through the pad. Its strokes are a list of points computed in advance and fed to a brain-only `Pen` (`brain_hand.gd:213-214`), not a stream of mouse positions like a person's. A server could not accept these as "the same inputs a person would send".

3. **The brain depends on the live world in one process, and its results depend on order.** Brains run inside each wizard's own `_physics_process` (`wizard.gd:1338-1347`) and read other wizards' live state. Two brains on the same frame see each other's changes from earlier in that frame; a person's machine sees them a network tick later. So two brains on a server do not see the same world as one machine would. The screen clamp (`eyes.gd:84-99`) comes from a `game_camera` node that may not exist on a server (UNSURE). Several static variables hold one match's state per process (`MatchState`, `Dice`, `Eyes._lights`, `DragReads`).

---

## A. Reads

Class key: **limited** = a person at that wizard could know it (through `Eyes`, `BrainSight`, `BrainBelief`, `BrainNotice`, or the wizard's own body). **UNLIMITED** = the brain knows something a person at that wizard could not. **UNSURE** = cannot tell without a test, and the test is named in the problem table (section A2).

Line numbers are as read at the time of writing. The other session is editing `scripts/brain/` and `scripts/wizard/wizard.gd` in the working tree, so some numbers have already moved. A spot-check of the key citations (chant, page read, facing, jump, drop, collapse clock, Hunter's Mark, creature hp, pen time) was run at the end, and the moved ones were corrected. The rest of the citations were not re-checked after that and should be before any of them is acted on.

| # | File:line | What it reads | Class | Via |
|---|---|---|---|---|
| R1 | eyes.gd:84-99 | view centre, clamped to the `game_camera` node's limits; unclamped when there is no camera | UNSURE | none (camera) |
| R2 | eyes.gd:108-119 | on-screen test, `Sight.blocked` (smoke, eclipse, pictures drawn over things), light level | limited | Eyes |
| R3 | eyes.gd:139-163 | every `PointLight2D` in the whole tree, cached in a `static var` | UNSURE | Eyes (lit check) |
| R4 | eyes.gd:146-155 | world light at its own centre | limited | own |
| R5 | eyes.gd:166-173 | another wizard: `is_seen_by`, dead flag, on screen | limited | Eyes |
| R6 | eyes.gd:176-180 | a node: on screen and not blocked | limited | Eyes |
| R7 | brain_sight.gd:33-45 | known rivals: seen now, or remembered for `REMEMBER` seconds | limited | Eyes |
| R8 | brain_sight.gd:38-39 | any rival's exact live position while `scent > 0` (Hunter's Mark) | UNLIMITED | none |
| R9 | brain_sight.gd:49-69 | where a rival is believed to stand (`seen_feet`) | limited | Sight |
| R10 | brain_sight.gd:76-106 | decoys: whether seen; shadow or caster | limited | Eyes |
| R11 | brain_sight.gd:113-122 | nearest known rival (memory entries) | limited | Sight |
| R12 | brain_sight.gd:127-140 | attention: shot seen, and its node's position after the sight test | limited | Eyes |
| R13 | brain_belief.gd:48-64 | rival stamina regen and "seen for" time (rule constants) | limited | Belief |
| R14 | brain_belief.gd:68-76 | which way a rival stepped away from a shot, only when the rival is seen | limited | Belief |
| R15 | brain_belief.gd:86-96 | a rival took a page (signal), only if seen | limited | Belief |
| R16 | brain_belief.gd:95-117 | a rival cast (signal), only if seen; the cost is from spell data | limited | Belief |
| R17 | brain_belief.gd:119-131 | whom a rival's blow was meant for, from the cast's aim | limited | Belief |
| R18 | brain_belief.gd:221-236 | `chanting` / `chant_of`: a rival's `shown_words`, **no sight test** (callers are gated) | UNSURE | Belief (callers) |
| R19 | brain_belief.gd:134-143 | a hurt seen on a rival, only if seen | limited | Belief |
| R20 | brain_picture.gd:47-64 | body record: own body in full; a rival's stamina and max only as believed | limited | Belief |
| R21 | brain_picture.gd:60 | a seen rival's exact `velocity` and `stands()` | UNLIMITED | none |
| R22 | brain_picture.gd:68-78 | a seen rival's status times (`slow_time`, `wet_time`...); exact seconds show on hover (status_bubbles.gd:233-235) | limited | Eyes |
| R23 | brain_picture.gd:128-141 | rivals to weigh: known, seen flag from sight and line test | limited | Eyes |
| R24 | brain_picture.gd:153 | a creature's exact `hp` (no hit points show on screen) | UNLIMITED | none |
| R25 | brain_picture.gd:149-153 | a creature kind's damage, speed, shot table (`Mob.kinds`) | UNSURE | none |
| R26 | brain_picture.gd:146-188 | creatures, shots, fires, rocks: all gated by `sees_node` and `taken_in` | limited | Eyes |
| R27 | brain_picture.gd:189-200 | a rival's stroke: points so far, colour, number, drawn share (only if seen) | limited | Eyes |
| R28 | brain_picture.gd:201 | a rival's stroke: `pen.time_left()` (how long until it is drawn) | UNLIMITED | none |
| R29 | brain_notice.gd:99-112 | gates and crossings of the world list, kept only when seen | limited | Eyes |
| R30 | brain_notice.gd:119-140 | harm sources in view, and in the tree for memory | limited | Eyes |
| R31 | brain_notice.gd:161-205 | cache and `_gathered` (whole-tree list), used only through sight tests | limited | Eyes |
| R32 | brain_notice.gd:172-184 | `_near_any`: boxes of **every** harm source in the tree, seen or not (changes cost, not answers) | UNLIMITED | none |
| R33 | brain_notice.gd:236-244 | `bearing_on`: when the point is on screen, returns **all** nodes of a group, off-screen ones too | UNSURE | Eyes (point) |
| R34 | brain_notice.gd:275-285 | `known()`: every node ever seen in a group, live, **including nodes now off screen**, and a freed node simply drops out | UNLIMITED | none |
| R35 | brain_notice.gd:248-260 | gates still standing: list kept, erased only when seen | limited | Eyes |
| R36 | brain_notice.gd:304-320 | portals: `known()` feeds live `is_closing()`, `lift`, `global_position` for portals seen earlier | UNLIMITED | none |
| R37 | brain_notice.gd:338-350 | crossing in view (statue or brink) | limited | Eyes |
| R38 | brain_danger.gd:16-46 | awake volcano / molten pond within reach, via `bearing_on` | UNSURE | via R33 |
| R39 | brain_danger.gd:50-82 | known harm rate, in danger, in shoal, bitten, hurts-at, via `bearing_on` | UNSURE | via R33 |
| R40 | brain_danger.gd:32-38 | standing in lava (its own body) | limited | own |
| R41 | brain_danger.gd:85-88 | clear line of sight (ray to the point asked) | limited | ray |
| R42 | brain_explore.gd:141 | wreck under a point, via `known(&"wrecks")`; static geometry | UNSURE | via R34 |
| R43 | brain_explore.gd:182-185 | pages: glow counted up to `PAGE_GLOW` (120 px) past the screen edge | UNSURE | Eyes + const |
| R44 | brain_explore.gd:146 | `walks_back`: a flood fill over the **whole world map** | UNLIMITED | none |
| R45 | brain_explore.gd:151 | `known_path`: search over the squares it has seen (`known_mask`) | limited | Explore |
| R46 | brain_goals.gd:148 | `MatchState.stage` and the collapse's `seconds_left()` | UNLIMITED | none |
| R47 | brain_goals.gd:236-237 | pages via `known()`; `pickup.gives(ledger)` read live | UNLIMITED | none |
| R48 | brain_goals.gd:327-340 | gates to clear, gate open, entry data | limited | via notice |
| R49 | brain_goals.gd:345 | exit point, via `known(&"exit_points")` (static position) | UNSURE | via R34 |
| R50 | brain_ground.gd:17-50 | ground and ceiling rays: `over_ground` (reach 420 px), `covered_at`, `ceiling_over`, `drop_below` | UNSURE | ray |
| R51 | brain_ground.gd:62-67 | lava or burning ground up to `far` px past a rival (thrown distance) | UNSURE | ray (lethal_at) |
| R52 | brain_ground.gd:71-80 | a rival stands on a bridge: seen-gated | limited | Eyes |
| R53 | brain_ground.gd:84-88 | thorns under a point, via `bearing_on` | UNSURE | via R33 |
| R54 | brain_ground.gd:92-106 | `walkable`: ground rays along a stretch (up to a stroke's reach) | UNSURE | ray |
| R55 | brain_travel.gd:63-65 | `nav.nearest` over the whole map, to find if the floor is off the map | UNSURE | none (map) |
| R56 | brain_travel.gd:92 | a gate's `gone` count, live, for a gate it may not see | UNLIMITED | none |
| R57 | brain_travel.gd:115-121 | a page on screen when it reaches its foot | limited | Eyes |
| R58 | brain_travel.gd:552-554 | `goal_lost`: a page's `gives` read live, and the freed-page check | UNLIMITED | none |
| R59 | brain_travel.gd:430-436 | air pockets, via `known()`; position live | UNSURE | via R34 |
| R60 | brain_travel.gd:564-566 | page under its feet: `known()` plus `pickup.gives` (live) plus `is_under` | UNLIMITED | none |
| R61 | brain_travel.gd:515-531 | crossings the brain has seen (`notice.crossings`) | limited | Eyes |
| R62 | brain_hand.gd:37-54 | stroke for an attack, and whether it lies on screen | limited | Eyes |
| R63 | brain_hand.gd:224-229 | drag by the view: own velocity and the eyes' slide | limited | own |
| R64 | brain_hand.gd:281-283 | shake on its own screen (from world events) | limited | Eyes |
| R65 | brain_hands.gd:126-131 | `target.dead` of a rival, not checked against sight (the sight rule is at brain_sight.gd:44) | UNLIMITED | none |
| R66 | brain_hands.gd:144-164 | creature share of a blow: uses R24's `hp` | UNLIMITED | via R24 |
| R67 | brain_hands.gd:225-231 | punch: rival seen | limited | Eyes |
| R68 | brain_self.gd:154 | `HealingSpring.of(tree, wizard)`: a spring near it | UNSURE | none |
| R69 | brain_self.gd:175-183 | its own curses and bleeding | limited | own |
| R70 | brain_self.gd:180-182 | snails on its heels, via `known()` (R34) | UNLIMITED | via R34 |
| R71 | brain_self.gd:194 | lit check on its own places | limited | Eyes |
| R72 | brain_places.gd:59 | world's left and right edge (`ArenaGen.left_edge()`, `right_edge()`) | UNLIMITED | none |
| R73 | brain_places.gd:265-269 | waters via `known(&"waters")`; `wets()` live | UNLIMITED | none |
| R74 | brain_places.gd:262 | page on screen | limited | Eyes |
| R75 | brain_gates.gd:143-159 | `look_from`: `can_stand` over the whole map, kept when `knows` | UNSURE | map (gated) |
| R76 | brain_gates.gd:344 | a gate's `gone` count, live, in `clear_gate` | UNLIMITED | none |
| R77 | brain_gates.gd:352 | nodes of the gate it works on, live | UNSURE | none |
| R78 | brain_gates.gd:311-318 | gate open: live state passed, used only when seen | limited | Eyes |
| R79 | brain_gates.gd:278 | `world.gate_target(entry)` for a gate it knows | limited | via notice |
| R80 | brain_chant.gd:76 | its own time since the chant was opened | limited | own |
| R81 | brain_stamina.gd:40-91 | its own stamina, max, infinite time, and its own past offers | limited | own |
| R82 | brain_belief.gd:40-45 | the world's casting and page signals (connected at watch time) | limited | Belief |
| R83 | brain_strokes.gd, brain_moves.gd, brain_priors.gd | static data files (`res://data/ai/...`) | limited | data |
| R84 | move_do.gd:224-228, 293, 818; move_plan.gd:660-661, 1035-1036 | silence rings via `known()`, read live: a cast is refused by a ring the brain knows of, even one off screen | UNLIMITED | via R34 |
| R85 | move_do.gd (1,125 lines, read in full 2026-12-05) | plans over the world's map (R101); silence rings (R84); the rest is own body, pad, `Remembered` perils, and `knows` (view or seen) | UNLIMITED | via R101, R84 |
| R86 | move_plan.gd (1,141 lines, read in full 2026-12-05) | perils come from `Remembered` (memory unless on screen: limited, brain_notice.gd:56-63); the search walks the world's map (`map.steps`, `turns`, `ledges`: R101); `_come` checks only the landing tile against sight (move_plan.gd:1037-1040) | UNLIMITED | via R101 |
| R87 | move_map.gd, move_body.gd (read in full 2026-12-05) | `with_more` copies the true solid tiles of the whole margin box (move_map.gd:107-119); `ledges` reads lips up to 8 columns off (186-193); `move_body` simulates flights over the map it is given (R101) | UNLIMITED | via R101 |
| R88 | room_scan.gd:43-282 (read in full 2026-12-05; callers: lab.gd:115-129 only) | scans every live danger, cloud, breakable, sentinel, mob, shoal and pond in the room, not the seen ones, gives the whole room to the planner (`build_nav`, room_scan.gd:262-282), and re-scans every 0.5 s (lab.gd:119-130) | UNLIMITED | whole room (lab only) |
| R89 | sky_places.gd:24 | `wizard.fly_box`: the world's flight box, before it is touched | UNLIMITED | none |
| R90 | sky_places.gd:47-49 | thunderclouds via `known()`; live `region()` | UNSURE | via R34 |
| R91 | sky_goals.gd:27-28 | pages via `known()`; `gives` live | UNLIMITED | none |
| R92 | wizard_brain.gd:341-355 | `predict`: a rival's live `velocity`, `stands()`, `gravity`, also when the rival is remembered | UNLIMITED | none |
| R93 | brain_hand.gd (`ground_under`, moved from wizard_brain.gd) | `ground_under`: ray at a predicted point, which may be off screen | UNSURE | ray |
| R94 | brain_picture.gd (`in_dark`, moved from wizard_brain.gd) | `in_dark`: whole-world darkness flag, not its screen | UNSURE | none |
| R95 | wizard_brain.gd:305-310 | `the_world()`: the world by group name | limited | tree coupling |
| R96 | wizard_brain.gd:78-79 | Dice seed (`Dice.of`) and the owner's skill setting | limited | Dice |
| R97 | drag_reads.gd:82-113 | read cache: `static var` shared by every wizard, written to `user://` | UNSURE | static cache |
| R98 | wizard_brain.gd:421-429 | `ready_to_cast`: own page, silence, stamina | limited | own |
| R99 | brain_belief.gd:179-180 | its own book (`ledger.everything`, `knows_spell`) | limited | own |
| R100 | brain_belief.gd:50-61 | each rival: seen-gated memory updates | limited | Belief |
| R101 | world.gd:501-531; world_nav.gd:80-89 | the planner's map (`wizard.nav.ground()`, read by every planning file): built from the world **as it is now**, gates shut or cleared and ground dug (`WorldBuilder.shut`, `_dug_tiles`), and the true solid tiles, not what the wizard has seen. Flights and walks over unseen ground are judged on it; only a landing tile is checked against sight (move_plan.gd:1037-1040). The shared edge cache `MoveMap.edges` (move_plan.gd:636-648) is filled from it | UNLIMITED | none |
| R102 | sky_goals.gd:19; brain_travel.gd:96, 114-118, 393 | a remembered goal page's **live** `global_position` (pages fall, so it moves), used as the target | UNLIMITED | none |
| R103 | brain_priors.gd:9-17 | `BrainPriors._data`: the fitted figures from `res://data/ai/priors.json`, read once and cached in a `static var` | limited | data |
| R104 | brain_level.gd:22, 26-27 | `BrainLevel.match_level`: the level the waiting room set, one static per process | limited | config (C8) |

**Counted (per row, R1-R100):** 50 limited, 22 UNLIMITED (R8, R21, R24, R28, R32, R34, R36, R44, R46, R47, R56, R58, R60, R65, R66, R70, R72, R73, R76, R89, R91, R92), 28 UNSURE (R1, R3, R18, R25, R33, R38, R39, R42, R43, R49, R50, R51, R53, R54, R55, R59, R68, R75, R77, R84, R85-R88, R90, R93, R94, R97). R66 and R70 are rows that reuse R24 and R34 and are counted on their own.

### A2. Every UNLIMITED and UNSURE read, with the smallest fix

Fixes follow the project's rules: no new hand-set weight, wait, threshold or veto; no `_underscore` reach-in across scripts; a figure is worked out from what the brain has seen, or from data.

| Row | File:line | What it does wrong | Smallest fix |
|---|---|---|---|
| R46 | brain_goals.gd:148 | Reads the collapse clock and the match stage. The code's own comment says a brain learns of the shaking only through an earlier world. | Start a clock when the brain first sees the collapse warning (banner or shaking on its screen). Remaining time comes from that clock and from durations it has seen in earlier worlds. Remove `MatchState.stage` and `world.stages` from the brain. |
| R34 | brain_notice.gd:275-285 | `known()` returns live nodes, including those off screen, and a freed page or snail drops out of the list. So removal is learned without sight. | `known()` returns only nodes it can see now. For memory it returns a record stored at the last sight: position, and the state it had then. Callers use the record. |
| R47, R91, R60, R58 | brain_goals.gd:236-237; sky_goals.gd:27-28; brain_travel.gd:552-566 | `pickup.gives(ledger)` and `is_under` are read live for pages not on screen. | Store `gives` at the last sight (as `seen_pages` already does). Re-read the node only when `sees_node` is true. In `goal_lost`, check `sees_node(goal_page)` before `gives`. |
| R36 | brain_notice.gd:304-320 | Portal `is_closing()`, `lift`, position read live for a portal seen earlier. | Update `_portals` only from portals on screen. `portal_there` already holds a sight test. |
| R56, R76 | brain_travel.gd:92; brain_gates.gd:344 | A gate's `gone` count is read live, for gates off screen. | Store the count at the last sight (as `_open` does for open gates), refresh it only when the gate is seen. |
| R65 | brain_hands.gd:126 | `target.dead` read for a remembered rival. | Use the sight rule (brain_sight.gd:44): death is learned only by seeing it. |
| R44 | brain_explore.gd:146; brain_gates.gd:163-175 | `walks_back` floods the whole world map, including ground never seen. | Flood only over `brain.explore.seen` squares (as `known_mask` does), so the walk back is over ground the brain has seen. |
| R32 | brain_notice.gd:172-184 | `_near_any` builds boxes from every harm source in the tree. | Build boxes only from `_perils` (memory) and from sources on screen. |
| R21, R92 | brain_picture.gd:60; wizard_brain.gd:341-355 | A rival's exact live velocity and `stands()`. | For a seen rival, estimate velocity from its last two seen positions (what a person sees move). For a remembered rival, use the last estimate. |
| R24, R66 | brain_picture.gd:153; brain_hands.gd:160 | A creature's exact hit points. | Count the brain's own blows that landed on that creature, as `BrainBelief` counts hits. No hand-set figure. |
| R28 | brain_picture.gd:201 | A rival's stroke time left, read from its pen. | Estimate from how long the trail has been on screen and the usual stroke time (`BrainStrokes.usual_stroke`, from data). |
| R8 | brain_sight.gd:38-39 | Hunter's Mark gives the exact live position of a faded rival. A person gets only an arrow at the screen edge (`hunters_mark.gd` header; EdgeArrows). | Take the mark as a direction: the brain's estimate of the rival lies along the arrow's ray from its own position. It does not get a position. |
| R89 | sky_places.gd:24 | `wizard.fly_box` read before it is touched. | Keep to the box only by feeling its edge (the sky has no walls to see). Use `brain.ground` style ray or the edge hit. |
| R72 | brain_places.gd:59 | World's left and right edges, before they are on screen. | Drop the constant. The ground rays already check for a drop or a wall (`walkable`). |
| R73 | brain_places.gd:265-269 | Water: `wets()` read live for water seen earlier. | Use the water's surface as the brain stored it at sight (`BrainNotice.Remembered.surface_at`). |
| R18 | brain_belief.gd:221-236 | `chanting` and `chant_of` have no sight test; callers are gated by `seen`. | Make `chanting()` return false unless `brain.eyes_see(other)`. One line. |
| R33 | brain_notice.gd:236-244 | `bearing_on` returns every node of a group when the point is on screen, including off-screen ones. | Return only nodes the brain has seen (`pair[1]`). R38, R39, R53 follow from this. |
| R38, R39, R53 | brain_danger.gd; brain_ground.gd:84-88 | Harm and thorns answered from `bearing_on`. | Follows from R33. |
| R42, R49, R59 | brain_explore.gd:141; brain_goals.gd:345; brain_travel.gd:430 | Static wrecks, exits, air pockets read via `known()`. | Follows from R34: positions stored at sight. |
| R50, R51, R54, R93 | brain_ground.gd:17-50, 62-67, 92-106; wizard_brain.gd:329-333 | Ground rays reach beyond the screen (up to 420 px, and a thrown distance). | Test first (probe below). If rays reach past the screen, clamp queries to the screen rect. |
| R1 | eyes.gd:84-99 | The view clamp comes from the `game_camera` node. With no camera the view is unclamped, so it differs from a person's near the world edge. | Give the world's limits to `Eyes` from the World node (the arena sets them, arena.gd:70-78), not from the camera node. |
| R3 | eyes.gd:139-163 | Every PointLight2D in the tree, cached in a `static var`. | Ask only the lights on screen (`rect().grow(...)`). Remove the static cache. |
| R43 | brain_explore.gd:182-185 | Page glow counted up to 120 px past the screen edge. | Test (probe below): if the glow is visible past the edge, keep and cite it; if not, use the screen rect. |
| R55, R75, R88 | brain_travel.gd:63-65; brain_gates.gd:143-159; room_scan.gd | The whole map is used where the brain should use the seen squares. | Use `known_mask` for every search the brain's decision reads. |
| R68 | brain_self.gd:154 | `HealingSpring.of` may search the whole tree. | Check the function. If it searches the tree, use springs on screen or in memory. |
| R77, R90 | brain_gates.gd:352; sky_places.gd:47-49 | Gate nodes and clouds read live. | Use the state stored at the last sight. |
| R84 | move_do.gd:224-228, 293, 818; move_plan.gd:660-661, 1035-1036 | Silence rings from `known()`, read live, so a ring off screen (or gone) refuses a cast and changes the retry count. | Keep each ring's last-seen state in the notice, as `Remembered` does for perils, and read live only when on screen. |
| R94 | brain_picture.gd (`in_dark`, moved from wizard_brain.gd) | `in_dark`: the whole world's darkness, not the screen's. | Use the light on its own screen (`Eyes.light_level()`), which is what a person sees. |
| R97 | drag_reads.gd:82-113 | A read cache shared by every wizard and written to `user://`. | Deterministic, so it is safe. Make it per match on a server. See C8. |
| R25 | brain_picture.gd:149-153 | A creature kind's damage, speed and shot range from `Mob.kinds`, before it has hit anyone. | Owner's decision: a person learns these by play. Until decided, read them only after the brain has seen the creature strike. |
| R85-R88 | move_do.gd, move_plan.gd, move_map.gd, move_body.gd, room_scan.gd | Plan over the world's current map (R101), and the lab's whole-room scan (R88). | Fixed by R101 and by scanning the lab room only through what is seen. |
| R101 | world.gd:501-531; world_nav.gd:80-89 | The planner's map is the world as it is now: gates and dug ground, and the true solid tiles. | Build the planner's map from tiles the wizard has seen, as `MoveMap.supposing` already does for jumps into the unknown, with unseen tiles supposed rather than copied. Gates and dug ground: use the state last seen. Build `MoveMap.edges` from that map. This changes plans: run `python tools/ai_trial.py` before and after (header in 25), and read 23 section 27a first. |
| R102 | sky_goals.gd:19; brain_travel.gd:96, 114-118, 393 | A remembered page's live position is the target. | Store the position at last sight. Read it live only when `on_screen`. |

**Probes to settle the UNSURE rows** (none run):
- Put a rival just off the right edge of the screen, then just behind a wall, then faded: print what `BrainPicture.foes` and `BrainNotice.perils_at` hold. Covers R8, R33, R38, R53.
- Put a page 40, 100 and 140 px past the screen edge with no wall: is its glow on screen? Covers R43.
- Put a PointLight2D 300 px off screen: does `Eyes.lit` change? Covers R3.
- Take a page with one wizard after the brain has seen it, then have another wizard read it off screen: does the brain's `gives` change on the next frame? Covers R47, R58.
- Shut a gate (or dig a sinkhole) in a corner the wizard has never looked at, then ask it for a way to a tile past that corner: does the way take the gate's cleared state, or wait for the wizard to see it? Covers R101, and the leak of unseen geometry into flights.
- Run a dedicated server (`godot --headless -- --server`) and print whether `get_first_node_in_group("game_camera")` exists. Covers R1.

---

## B. Writes

Class key: **THROUGH** = a person could do the same with keys, mouse, typing or P, and it goes through the same channel (the pad, the pen, a mouse-driven method). **DIRECT** = sets a wizard field, or changes another node, or calls a method no key calls. **RULE** = a game rule the body applies to whoever is hit. **UNSURE** = not checked.

| # | File:line | What it writes | Class | What a person sends |
|---|---|---|---|---|
| W1 | brain_chant.gd:85 (the planner's chant reaches it through `type_then_say` and `open`: see W4) | `wizard.chant(id)` → `arena.chant_by` → `rituals.said_by(speaker, id)`: the chant is said at once, with `power := 1.0` (rituals.gd:73-84, 88-89). | DIRECT | Typed letters into the box; `ritual.finished` (arena.gd:94) grades them by accuracy. |
| W2 | brain_chant.gd:75 | `wizard.walk(0.0)`: sets `pad.walk`. | THROUGH | Walk key. |
| W3 | wizard_brain.gd:245 | `wizard.shown_words = chant.words_shown()`: sets the words over the head. | DIRECT | Typed letters (arena.gd:391 sets the person's field from the box). |
| W4 | brain_chant.gd:56-70; callers: brain_chant.gd:102 (`type_then_say`) and move_plan.gd:322 (the planner's chant) | `open(id)` / `close()`: the chant box is simulated (a timer in `brain.settle`), with no letters typed. | DIRECT | Enter opens the box; typed letters; Esc closes it. |
| W5 | brain_hand.gd:213-214; callers of `begin_cast`: brain_hand.gd:252, brain_hands.gd:294, brain_gates.gd:249, 251, 253, 347, move_do.gd:856 | `wizard.pen.begin(points, colour, ...)`, then `caster.cast_stroke(mask, points)`. The stroke is a precomputed list drawn over `draw_time`, in the brain-only `Pen` (wizard/pen.gd header: "A person's own strokes are the caster's"). | THROUGH (form differs) | Mouse positions each frame, with button mask; `Caster` reads them. |
| W6 | brain_hand.gd:200-201 | `brain.chant.close()` before a stroke. | DIRECT | Esc or Enter closes the box. |
| W7 | brain_hands.gd:255 | `wizard.punch.swing()`. The person's P-key handler was not found in `scripts/wizard/`. | UNSURE | P key. |
| W8 | brain_hands.gd:259 | `wizard.bear.claw()`: the same method the person's mouse calls (wild_shape.gd:83-95). | THROUGH | Left mouse. |
| W9 | brain_hands.gd:263, 267 | `wizard.golem.slam()` and `smash()`: the same methods the person's mouse calls (golem_form.gd:163-190; the call sites were not read in full). | THROUGH (to confirm) | Left or right mouse. |
| W10 | brain_hands.gd:258, 262, 266; wizard_brain.gd:293, 296; sky_brain.gd:38, 41 | `wizard.facing = ...`: set directly, seven sites. A person's facing follows the walk key. | DIRECT | Walk key (turns it). |
| W11 | brain_places.gd:292, 296; brain_travel.gd:191, 198, 227, 382, 574; move_do.gd:668, 674, 676, 700, 702, 778, 826, 984 | `wizard.request_jump(...)`: writes the jump buffer directly. | DIRECT | Jump key: `pad.jump_pressed()` (pad.gd:55-56). |
| W12 | brain_travel.gd:67, 225, 386; move_do.gd:776 | `wizard.drop_through()`: sets `_drop_time` directly. | DIRECT | S key: `pad.drops()` (pad.gd:63-65). |
| W13 | wizard_brain.gd:175; sky_brain.gd:18; wizard_brain.gd:275; sky_brain.gd:34 | `pad.walk = 0` and `wizard.walk(speed)`: through the pad. | THROUGH | Walk key. |
| W14 | brain_travel.gd:228-229, 359, 384; move_do.gd:591-592, 779-780, 986, 992, 1088; sky_brain.gd:36 | `pad.climb`, `pad.let_go`, `pad.dive`, `pad.fly`: through the pad. | THROUGH | Up key on a vine; hold-to-let-go; S to dive; up or down in the air. |
| W15 | wizard_brain.gd:176; sky_brain.gd:19 | `wizard.pen.drop()`: the brain-only pen. | DIRECT | None (a person has no pen). |
| W16 | wizard_brain.gd:139 | `wizard.interrupt_cast()`: breaks the stroke when hit for 6 or more. | RULE | Being hit breaks a person's cast too. |
| W17 | brain_travel.gd:566 | `wizard.get_parent().read_page(pickup, wizard)`: the arena reads the page. The person's walk-over call was not found; `read_page` has callers only in the arena (152, 167) and the spellbook (spellbook.gd:212). | DIRECT (person's path UNSURE) | Walk onto the page. |
| W18 | brain_goals.gd:187, 193; brain_hands.gd:32; move_do.gd:630, 1117 | `MatchRecorder.event` / `decision`: logs only. | DIRECT (log, benign) | None. |
| W19 | drag_reads.gd:100 | Writes `user://drag_reads_asked.bin`: a read cache. | DIRECT (cache) | None. |
| W20 | every `brain.*` assignment (goal, route, records, explored, uses) | The brain's own state. | internal, not counted | None. |

**Counted:** 27 THROUGH sites (W2 1, W5 7, W8 1, W9 2, W13 4, W14 12), 40 DIRECT sites (W1 1, W3 1, W4 2, W6 1, W10 7, W11 15, W12 4, W15 2, W17 1, W18 5, W19 1), 1 UNSURE (W7), 1 RULE (W16). Total 69.

### B2. Every DIRECT and UNSURE write, with the smallest fix

| Row | What to change | Smallest fix following the rules |
|---|---|---|
| W1 | Chant | Type the letters into the same chant box a person uses (`RitualInput`), one per tick. Let `finished` grade it. Remove the call to `said_by` with power 1. A brain that types badly says a chant badly, as a person does. |
| W3 | Words over the head | Set `shown_words` from the typed letters, as `arena.gd:391` does for a person. |
| W4, W6 | Chant box and close | Same as W1: a box the brain types into, closed by a key press. |
| W5 | Stroke | Replace `Pen` with a per-tick cursor feed into `Caster`: the brain sends one mouse position and a button mask each tick. `BrainHand` then works in cursor positions. The stroke's shape and drag are then the same as a person's. |
| W7 | Punch | Send a P-key press through the pad (`pad.punch`). Confirm the person's handler first. |
| W10 | Facing | Derive facing from the walk key's sign, as a person's is. To turn to a rival, the brain holds a walk key for a tick. Owner question: should a brain turn to its rival with a step, or should facing be free? |
| W11 | Jumps | Set a jump-pressed flag on the pad, the same flag `jump_pressed()` reads for a person. The jump strength goes on the pad too. |
| W12 | Drop | Set `pad.drops` for the same time a person's S is held. |
| W15 | Pen drop | Goes with W5. |
| W17 | Page read | Walk onto the page and let the page's own walk-over path read it. Find that path first (grep for the person's read call). |
| W18, W19 | Logs and cache | Keep. They are observers, not inputs. On a server each is per process. |

---

## C. Server readiness

**Question: does the brain depend on being in the same process or scene tree as the wizard?** Yes.

- **C1. Same tree, same process.** The brain is a `RefCounted` owned by its wizard (`wizard.brain`), and runs from `Wizard._think` inside `_physics_process` (wizard.gd:1338-1347). It reads `get_parent() as World` (brain_goals.gd:148; belief.gd:40-45), the world's `stages`, `closed_gates()`, `crossings()`, `light_level_at()`, `gate_target()`, and the arena's `read_page` and `chant_by`. It also connects to the world's `casting.cast_made` and `page_taken` signals. A dedicated server has all of these (`WorldSeats.give_player_to_a_brain` is the existing path). Splitting the brain out needs a narrow interface to the World (a read-only snapshot per frame, and a command list out).

- **C2. Camera.** `Eyes` takes its view limits from the `game_camera` node (eyes.gd:84-99, 189-192). With no camera the view is unclamped, so near the world's edge the brain's screen differs from a person's. Whether a server keeps the camera is UNSURE (arena.gd:70-78 sets its limits in `_ready`). Probe: run the dedicated server and check the group.

- **C3. Window and mouse.** `Eyes` uses constants (`WINDOW` 1280x720, `ZOOM` 1.5, eyes.gd:17-21), not the real window. The brain reads no mouse. `Pad._by_brain()` (pad.gd:19-20) keeps the person's keys out of a brain's wizard, and `GolemForm` and `WildShape` read the mouse only when `is_person()` (golem_form.gd:163, wild_shape.gd:83). `Caster` reads `Input` at caster.gd:112-116; whether the brain's stroke path reaches it was not checked (UNSURE; the brain passes `mask` in, so it may not).

- **C4. Sound and effects.** The brain's path calls `Sfx.cue` (punch.gd:49) and `Fx` through `show_interrupt` (wizard.gd:1383-1387) and `show_chant` (rituals.gd:124-125). Harmless on a headless server (the Dummy driver), but a server should skip them.

- **C5. Dice.** Every brain's random draws come from its own `RandomNumberGenerator`, seeded by `Dice.of(["brain", name, position])` (wizard_brain.gd:78), which includes the world's seed (dice.gd:32-35). This passes the rule. `Dice.looks` (closing_walls.gd:88) is visual and not used by the brain.

- **C6. Frame order (the largest risk).** Each brain thinks in its wizard's `_physics_process`, in tree order, and reads other wizards' live state (page `gives`, `stands()`, positions, `_hurt_age` through the damage signal). A brain that runs earlier in a frame changes what a later brain sees in that same frame. A person's machine sees the change a network tick later. So two brains on the same frame do not see the same world as one machine would. Fix: a per-frame snapshot of the world, taken before any brain thinks, and brains read only that snapshot. Probe: swap the order of two brains' nodes in a match with the same seed and compare outcomes.

- **C7. Time.** Brains use `Engine.get_physics_frames()` (wizard_brain.gd:162; brain_belief/picture/eyes/threat use it too) and `Engine.physics_ticks_per_second`. Both are the physics clock. A dedicated server must run at the same tick rate as the game (it is capped at 60; `net` header).

- **C8. Statics shared by every wizard in one process.** These hold one match's state, so a server must run one match per process, or move them into a per-match object:
  - `MatchState`: `stage`, `forced_biome`, `pending`, `ledgers`, `vitals`, `snails` (match_state.gd:27-36)
  - `Dice`: `seed_value`, `begun`, `looks`, `_cast`, `_fresh` (dice.gd:15-20)
  - `Eyes`: `_lights` and `_lights_frame` (eyes.gd:26-27)
  - `ArenaGen`: `world_size`, `right_wall`, `chunk_count` (lab.gd:84-98; arena.gd:70)
  - `DragReads`: `_read`, `_tables`, `_asked`, `_reader`, `_bindings`, `_warm` (drag_reads.gd:19-27)
  - `MoveMap.edges` (move_map.gd:17): a per-world cache of the planner's edges, shared by every wizard in the world and filled from the world's map (R101). Not per match-safe until R101 is fixed.
  - `BrainLevel.match_level` (brain_level.gd:22): the level the waiting room set. One per process.
  - `BrainStrokes` (`_human`, `_drift`), `BrainMoves` (`_data`), `BrainPriors` (`_data`): read-only data caches. Safe.

- **C9. Files.** `res://data/ai/*.json` and `res://data/drag_reads.bin` must be in the server's export. `user://drag_reads_asked.bin` is per machine.

- **C10. Network calls from the brain's path.** `Net.send` from `_interrupt_cast` (wizard.gd:1380), `said_by` (rituals.gd:78), and the arena's `read_page` (arena.gd:153-157). On a dedicated server `Net.is_host()` is true, so these send to clients directly. This works.

**Do two brains on a server see the same world as one machine would?** No. C6 (order), R1 and C2 (view clamp, if the camera is missing), and the live reads in section A2 each break it.

**What would have to change to run the brains in a headless server process** (following docs/handoff/11_network_play.md: the host is the referee, and it decides the shared things):
1. Give each brain a read-only frame snapshot of the world (C6), built once per physics frame before any brain thinks.
2. Replace every live read in section A2 with the state stored at the brain's last sight (R34, R36, R47, R56, R58, R73, R76, and the rest).
3. Move the view limits from the camera node to the world (R1, C2).
4. Replace the chant, page, facing, jump, drop and stroke writes (section B2) with the same per-tick input record a person's machine would send.
5. Move the statics in C8 into a per-match object, or run one match per process.
6. Skip the sound and effects (C4) when headless.

---

## D. The player's side

Where a person's input enters the same wizard:

| Input | Person's path | Brain's path | Same? |
|---|---|---|---|
| Walk, climb, let go, fly, dive | `Pad` reads `Input` (pad.gd:25-51) | `Pad` fields set by the brain (pad.gd:8-12) | **Yes**, the same pad fields. |
| Jump | `pad.jump_pressed()` (pad.gd:55) | `Wizard.request_jump()` writes the jump buffer (wizard.gd:1370-1373) | **No.** Brain bypasses the pad. |
| Drop through (S) | `pad.drops()` (pad.gd:63-65) | `Wizard.drop_through()` sets `_drop_time` (wizard.gd:1359-1362) | **No.** |
| Facing | set by walking (not located) | `wizard.facing = ...` (seven sites) | **No.** |
| Strokes | mouse → `Caster` (caster.gd, `cast_stroke`) | precomputed points → `Pen` → `caster.cast_stroke` (brain_hand.gd:213-214) | **Partly.** The end is the same; the input is not. |
| Chant | typed letters → `ritual.finished` → `rituals.finished` (arena.gd:94) | `said_by(speaker, id)` with power 1 (rituals.gd:73-84) | **No.** Brain skips typing and accuracy. |
| Page read | walk onto the page (path not found) | `arena.read_page` (brain_travel.gd:566) | **No** (person's path UNSURE). |
| Punch | P key (handler not found) | `punch.swing()` | UNSURE. |
| Bear claw, golem slam and smash | mouse → `claw()`, `slam()`, `smash()` (wild_shape.gd:83-95; golem_form.gd:163-190) | same methods | **Yes** (call sites to confirm for golem). |

### Can the brain's output be one per-tick input record?

**Yes, with the blockers below removed.** Proposed record, one per physics tick, matching what a person's machine can send:

```
{
  "tick":   int,                         # physics frame the record is for
  "walk":   float,                       # -1..1, the pad's walk (pad.walk / Input.get_axis)
  "fly":    float,                       # -1..1, the pad's fly
  "jump":   bool,                        # jump pressed this tick (an edge), as jump_pressed()
  "drop":   bool,                        # S held, as pad.drops()
  "climb":  bool, "let_go": bool, "dive": bool,
  "punch":  bool,                        # P pressed this tick (an edge)
  "mouse":  {"buttons": int,             # school bits held (left, right, middle), as Caster reads them
             "at": Vector2} | null,      # cursor in world coordinates this tick
  "typed":  String,                      # letters typed this tick into the chant box ("" if none)
  "enter":  bool,                        # Enter pressed this tick (opens or says the chant)
  "claw": bool, "slam": bool, "smash": bool   # left and right mouse, when the body has that shape
}
```

Each field has a counterpart the person's machine already sends: the pad flags, the mouse buttons and position, the chant box's letters and Enter, P, and the mouse in bear or golem form. A stroke is a run of `mouse` records (one per tick, while the buttons are held), so the view drag applies to it exactly as to a person's stroke. A chant is a run of `typed` records and one `enter`.

**What is in the way** (each is a section B2 fix):
1. `jump` and `drop` are not on the pad; `request_jump` and `drop_through` bypass it (W11, W12).
2. `facing` is set directly (W10). A person's facing comes from walking; the brain needs a rule for turning to a rival.
3. Strokes are precomputed lists fed to a brain-only `Pen`. The brain must emit cursor positions each tick (W5).
4. Chants are said by `said_by` with full power, never typed (W1, W3, W4).
5. Page reads call the arena directly, and the person's walk-over path is not found (W17).
6. Punch's key path is not found (W7).
7. The brain's decisions are made in `_physics_process` on the wizard, so the record must be built from the snapshot (C6), and sent through the server's input queue like a person's.

---

## Not checked

- **No probe was run.** Every class is from reading the code. The UNSURE rows name the probe to run.
- **Read in full on 2026-12-05 (the first pass left these out):** `move_do.gd`, `move_plan.gd`, `move_map.gd`, `move_body.gd`, `room_scan.gd`, `sky_goals.gd`, `brain_priors.gd`, `brain_level.gd`; and `23_movement_planning.md` sections 27 and 27a. Those sections are binding for the fixes: 27 says the stamina decision must not use "how many are left" (ch. 18, limit 8), and 27a says a collapse or closing walls are read only once the wizard can see or feel them, "NOT the clock". `brain_goals.gd:148` reads the clock, so finding 1 stands.
- **Not read:** `25_ai_decisions.md` (only its header is needed, for `tools/ai_trial.py`); `brain_hands.gd` lines 210-220 (chant listing); `caster.gd` lines 100-120 (the `Input` reads); `golem_form.gd` lines 163-190 (the slam and smash call sites); `status_bubbles.gd` hover logic beyond lines 52-181; `decoy.gd` (the brain cannot steer its own decoy: `mine` gates `Input` at decoy.gd:117-126, a behaviour gap, not an audit row).
- **Working tree.** The other session has uncommitted edits to `scripts/brain/` and `scripts/wizard/wizard.gd` (visible in `git status` at the start). This audit reflects the files as they were when read; the key cited lines were spot-checked (see Line numbers, section A). Lines in `wizard_brain.gd`, `brain_goals.gd` and `brain_travel.gd` may still have moved; re-grep before use.
- **Not verified:** whether a dedicated server keeps a `game_camera` node (C2); the person's page-read and punch paths (W7, W17); the Hunter's Mark arrow (R8 relies on the header of `hunters_mark.gd` and the EdgeArrows description, not the EdgeArrows code).
- **No commit, no push, no deletion.** Nothing was staged.
