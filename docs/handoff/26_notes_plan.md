# 26. The plan from the owner's notes (2026-12-04)

Written so a smaller model can carry it out. Owner's answers are marked (owner). Do the items **one at a time, in this order**, run the item's proof, report in a few lines, and stop on any failure. Do **not commit** unless the owner asks. Read `CLAUDE.md` and `07_testing.md` first. Check-ins every 15 minutes.

Not a bug (do nothing): an AI chanting or breathing spores inside a wreck's air pocket (`AirPocket`): the wizard is not under water there. Only add the test in item 9.

## 1. Hex is private to its caster (owner)

Decided (owner): only the caster can see a faded (Sneak) hexed wizard, and only the caster's damage gets the +50%. The 50 px "bump" (`Wizard.UNSEEN_BUMP`) is removed: an invisible wizard is seen by nobody else, however close. If the caster dies, the Hex ends.

- `scripts/spells/hex.gd`: add `var caster: Wizard`. Set it where `Hex.new()` is made (`scripts/spells/aimed_spells.gd:90`). In `_physics_process`, free the Hex when the caster is gone or dead.
- `Hex.multiplier(tree, body)` becomes `Hex.multiplier(tree, body, source)`: `BONUS` only when the hex's `caster == source`. Update every caller (`wizard.gd:618` take_damage, `mob.gd:541`). The damage source must be known there: find how `take_damage` learns who dealt it (`MatchStats.strike`, `hit_source`). If it cannot be known, stop and ask the owner.
- `Wizard.is_seen_from(point)` becomes `is_seen_by(viewer)`: true if not faded, or a Hex on this wizard has `caster == viewer`. Delete `UNSEEN_BUMP`. Update callers: `scripts/brain/eyes.gd:171`, `scripts/creatures/mob.gd:376`, `scripts/spells/hunters_mark.gd:16`, `scripts/spells/insect_plague.gd:67`. Check `Hunter's Mark` and `Insect Plague` keep their meaning.
- `BrainPicture` (`brain_picture.gd:69-72`) reports `hexed` for every foe; it must report it only when this brain's wizard is the caster.
- Network (`11_network_play.md`): a likeness must carry who hexed whom. Follow what is there for other marks; trust the client as the project does.
- The Hexed bubble is shown only to the caster (owner). Other wizards' screens show no "hexed" sign. Check `StatusBubbles` and the network marks for the same leak. `edge_arrows.gd` points at whoever is hexed: it must point only for the caster (owner). A hexed creature gives the +50% only to the caster too (owner). The Hex gives the caster nothing else (owner). The tooltip already says "Cannot hide from whoever cast it".
- Proof: a new check (three wizards: A hexes B, B sneaks, C looks). C must not see B, A must; A's hit does 1.5x, C's does 1x; A dies, the Hex is gone. Then the test suite (removed 2026-12-18) for network checks.

## 2. The brain stops naming spells (owner: small changes allowed)

Say in your report which step of `17_redesign_plan.md` (last section) you are doing. Spell facts belong in spell data / `BodyStates.TABLE`, never in `scripts/brain/`.

- Today the brain names `Hex`, `Hemorrhage`, `InvincibleSnail`: `brain_self.gd:175-182` (`_wash`), `brain_attack.gd:101` and `:169`, `brain_hand.gd:283`, `brain_picture.gd:69`.
- Move each figure (bonus damage taken, bleed rate and duration, tremor, "a snail on its heels is death") into `BodyStates.TABLE` or the spell's `.tres`, and make the brain read them by state name (`hexed`, `bleeding`, `pursued`).
- Proof: add a test that fails if any file in `scripts/brain/` names a spell class; the test suite (removed 2026-12-18); the brain checks; `--twice` on them. Any change in choices must be explained in the report.

## 3. Thunderclap is a zigzag (owner)

- `data/spells/thunderclap.tres`: gesture `"thunderclap"` becomes `"zigzag"` (the same tall zigzag as Spark). The Air button has no other zigzag. Cost stays 35.
- Delete the old Thunderclap shape from `GestureTemplates` and the AI's drawing of it (owner: no second way to cast), add the zigzag preview for it, update `tests/checks/test_gestures.gd` (removed 2026-12-18), and the AI's drawing (`Spell.drawn`).
- Proof: `test_gestures`.

## 4. A page's gesture drawn on pickup (owner)

- `scripts/fx/page_flight.gd` `_launch`: beside the rising name, draw the finished shape from `GestureTemplates.preview_points` in the school's color, small, for `NAME_LIFE`. A chant shows only its name.
- No code-drawn world objects: this is an interface element, so a line drawing is allowed.
- Proof: a screenshot (needs a window; pass `--audio-driver Dummy`), including several pages arriving at once.

## 5. Difficulty crystals beside the start portal (owner)

- `scripts/arena/lab.gd`: move the `LevelWall` (`TOWER := Vector2i(-36, -34)`) beside the start portal, outside the sparring court. The partner stays in the court as it is now.
- Check what assumes the old position (the partner's spawn, AI scenarios, the lab check). Proof: the lab check and a screenshot.

## 6. Fire breath stops at walls

- `scripts/spells/fire_breath.gd` `_draw`: one flame texture is drawn the full length. Clip its drawn length to the nearest stopped puff (or a ray from the mouth). Keep the splash.
- Check Spore Puff and Water Jet for the same fault and report it; do not change them unasked.
- Proof: screenshots of a wall at three distances.

## 7. Jungle thunderstorms (owner: telegraphed, roof-safe, wet takes more)

Built from what exists: `Squall` (timed dark overlay), `ScreenFlash.strike`, `SparkStrike`.

- A storm in the jungle: darker, like the caves (the Eclipse's darkness, `ScreenFlash.lifting` lifts it during a flash). Strikes land at random places on the world, each marked by a brief warning, stopped by a roof as Spark is, and by the law (`Damage`) a wet body takes more.
- Every roll from `Dice`; storm times and strike places from the world's age and seed, so all machines see the same ones (`CLAUDE.md` rule 15).
- Timing (owner): storms of about 30 s, starting about 90 s apart (a squall's `period`/`length`/`delay`). Strike damage is Spark's (use its constant, do not copy the number).
- The AI must see strikes as danger (`danger_at`) and lightning lights the world for its sight.
- Proof: a determinism check, a check that a strike hurts one under open sky and not one under a roof, a screenshot via the `life` showcase (`WORLD_SEED=0`).

## 8. Portal and jungle jitter (owner: profile first)

Evidence so far: with the AI asleep, portals and jungle held 60 fps, but each had a worst frame near 19.4 ms every second against about 16.7 ms in the castle. With the AI awake, jungle physics peaked at 210 ms (the planner, `MovePlan.work`, `THOUGHT := 60`).

- Use `tests/tools/perf.tscn` (removed 2026-12-18) (`biome=NAME` needs adding; the scratch copy used `MatchState.first_biome`). Run windowed, with `--audio-driver Dummy`.
- Bisect by hiding portal fields, scenery, the HUD; use Godot's own profiler and monitors; compare to the castle. Report the frame-time spread, not just the worst frame.
- Find the cause before changing anything. Report it to the owner with the number it explains.
- Separately: spore puff NaN warnings (`spore_puff.gd:110`): add a diagnostic that reports the first puff whose position or velocity is not finite and where it came from. Do not guess a fix.
- Planner (owner: fix it): charge `MovePlan` work by simulated seconds, not wall time, so it is deterministic and cannot spike (`move_do.gd`, `THOUGHT := 60`; the edge cache misses because keys use exact body state, so do not rely on caching). AI decisions may shift slightly (owner agreed). Proof: the perf probe in jungle with the AI awake (physics worst frame under 33 ms), `--twice` on the brain checks, and `tools/ai_trial.py` before and after to show play did not get worse.

## 9. A wizard in an air pocket

- Add a test: a wizard standing in an `AirPocket` is not `submerged()`, may chant, and is poisoned by spores (it is not holding its breath).

## Questions still open for the owner

None yet. Add new ones here.

## More of the owner's answers (2026-12-04, second round)

- **Hex bubble:** the caster sees it, and so does the hexed wizard on their own screen; nobody else. Hunter's Mark is unchanged (it reveals to its caster). Insect Plague follows a faded wizard only for the Hex's caster.
- **Page drawing (item 4):** about 24 px, beside the name. Shown for your own pickups only, and rivals' pickups show **nothing at all, not even the name** (this hides what the page flights show today for rivals). A fallen wizard's book that you read gets names and drawings like any page you read.
- **Cones (item 6):** check Spore Puff and Water Jet too, and fix any that draw past a wall.
- **Crystals (item 5):** the sparring partner stays always in the court, as now (the owner reversed the earlier 'only when summoned').
- **Storms (item 7):**
  - Jungle only. A strike warns for about 0.6 s, and may light a fire on dry ground (by the law of heat; the squall's rain puts it out).
  - Strikes land anywhere in the world, uniformly. The gap between strikes averages about 1 s but is irregular, between 0.2 s and 5 s (draw each gap from `Dice`, seeded by the world, so all machines agree).
  - Every strike gives the full screen flash, whatever the distance. Use the game's existing thunder and rain sounds; make no new sounds.
- **Jitter (item 8):** the owner feels both regular small hitches and big freezes now and then, in portals and jungle. Target: 60 fps on vsync, worst frame under about 20 ms. A windowed run with `--audio-driver Dummy` is allowed. If the cause is portal visuals, report the numbers and ask before cutting any.
- **Brain (item 2):** where a moved figure differs from the old hard-coded one, the true figure from the spell's data wins; report any change in choices. Add the grep guard to the unit tests permanently.
- **Reporting:** a short note every 15 minutes regardless of item. If a plan step turns out wrong, stop and tell the owner; no workaround.
- **Thunderclap (item 3):** the zigzag is exactly Spark's template, on the Air button. Its book line is a draft until the owner confirms it: the cheap model must NOT change the line, only show the owner the drafts proposed in the plan's reply.
- **Crystals (item 5):** stand them on the portal's side away from the court, clear of fights.
- The owner has no more notes for now.
- **Thunderclap's book line (item 3), confirmed by the owner:** "A clap of thunder that throws back and dazes everyone near you." Put it in `data/spells/thunderclap.tres` (`effect`) with the gesture change, and check the book page still fits.

---

# Exact steps for a small model (the owner will use Haiku for every session)

Rules for every session: read `CLAUDE.md` and this chapter first. Do only the items of your session. Say what you are about to change before you change it. After each item run its proof, then the test suite (removed 2026-12-18) (the quick set), and report in a few lines. Never loosen a test, add a retry or a longer wait. Never commit. If a step below does not match the code you find, STOP and tell the owner what you found. Look at every screenshot you take. Say what only the owner can judge (how it plays, how it sounds). Use the pattern `GODOT=...` from `CLAUDE.md` section 3 for the engine. Report every 15 minutes.

## Session A: items 1 and 9 (Hex private, air-pocket test)

**Decided by the owner (2026-12-04, relayed by the plan supervisor; these supersede the steps below where they differ):**
- Who struck: the attacker is passed into every `take_damage` call as a trailing `by` (`Wizard.take_damage(..., source, by)`, `Mob.take_damage(..., shot, by)`, `Decoy.take_damage(..., by)`). `Hex.multiplier(tree, body, by)` takes the striker as `MatchStats.owner_of(by)`, the resolver that credits blows (so a skeleton counts for its master). Callers with no attacker (burns, mending, closing walls, world hazards) pass nothing. `source` and `_safe_from(source)` are unchanged.
- Hunter's Mark: no special case. A faded wizard is found only by the one who hexed it (it calls `is_seen_by(caster)`), so faded wizards with no Hex are no longer found by it.
- Item 9 (air-pocket test) is dropped. The hold under a wreck is solid terrain (`World.in_rock`), so a wizard cannot stand in it. No `air_pocket_check`.
- The bubble is drawn only to the caster and the hexed wizard (`StatusBubbles.drawn()`); the match recorder logs the true state (`states()`).
- The old 50 px bump (`Wizard.UNSEEN_BUMP`) is removed: `Wizard.is_seen_by(viewer)` replaces `is_seen_from`.
- Proof: `tests/checks/hex_private_check` (removed 2026-12-18) (registered; twelve checks), with `limits_check` and `sneak_check` updated to the new sight rule.


Facts found in the code (2026-12-04), so you need not search:
- `Hex` (`scripts/spells/hex.gd`) has only `target`. It is made at `scripts/spells/aimed_spells.gd`, function `_hex(c: SpellCast)`: `var hex := Hex.new()`, `hex.target = cursed`, `c.add(hex)`. The caster is `c.caster` (the Vacuum spell just above uses `vacuum.caster = c.caster`).
- `Hex.multiplier(tree, body)` is read in two places: `scripts/wizard/wizard.gd` in `take_damage(amount, grace_hit := true, projectile := false, source: Object = null)` (the line `amount = roundi(amount * Hex.multiplier(get_tree(), self))`) and `scripts/creatures/mob.gd` in `take_damage(amount, school := "", shot := false)` (the line `dealt = roundi(dealt * Hex.multiplier(get_tree(), self))`).
- Who struck: `SpellTargets.hurt(body, amount, school, shot, lava, by)` knows `by` and computes `SpellTargets.striker_of(by)` (a Wizard or null). It then calls `MatchStats.strike(by)` just before `body.take_damage(...)`, and `MatchStats.strike(null)` after. A punch (`scripts/wizard/punch.gd`, `_land`) calls `MatchStats.strike(wizard)` and then `body.take_damage(DAMAGE, false)`. So there are two routes: through `SpellTargets.hurt`, and direct calls after `MatchStats.strike(...)`.
- Sight: `Wizard.is_seen_from(point)` (`wizard.gd`, near line 784) is `not is_faded() or center().distance_to(point) < UNSEEN_BUMP or Hex.multiplier(...) > 1.0`. Callers: `scripts/brain/eyes.gd` (`sees_wizard`), `scripts/creatures/mob.gd` (the loop that picks `player`), `scripts/spells/hunters_mark.gd` (`nearest_other`), `scripts/spells/insect_plague.gd` (`_nearest_wizard`).
- Bubble: `scripts/wizard/status_bubbles.gd` `var hex := Hex.on(tree, wizard)` sets `states["hexed"]`. Brain's picture: `scripts/brain/brain_picture.gd` `_showing` uses `Hex.on(...)` and `.left()`.
- Arrows: `scenes/hud.tscn` has an `EdgeArrows` node whose `group = &"hexes"`; `scripts/ui/edge_arrows.gd` `_draw` loops the group and skips the player's own body (`named.is_in_group("player")`).
- Existing test to change: `tests/checks/limits_check.gd` (removed 2026-12-18) lines 74-79 make a `Hex` on `me` and expect the brain to see a faded wizard ("a hexed one is: the dark star floats over them"). It must now set `hex.caster = brain's wizard` for the "seen" case and add a case with a different caster that is NOT seen. Also look at `tests/checks/brain_spells_check.gd` (removed 2026-12-18) and `spell_sweep_check.gd`, which cast Hex.

Steps:
1. `Hex`: add `var caster: Wizard`. In `_hex` set `hex.caster = c.caster` (check the type of `c.caster`). In `_physics_process` free the Hex if `not is_instance_valid(caster) or caster.dead` (owner: the Hex ends with its caster).
2. `Hex`: add `static func on_for(tree, body, viewer) -> Hex` that returns the Hex on `body` whose `caster == viewer`, else null. Change `Hex.multiplier(tree, body, striker)` to return `BONUS` only when a Hex on `body` has `caster == striker` (and `striker` is not null).
3. Damage: the multiplier needs the striker. In `Wizard.take_damage` and `Mob.take_damage` the striker is the wizard the most recent `MatchStats.strike(...)` named. Add a small public function to `MatchStats`, `static func striker() -> Wizard`, that returns `_by` if valid else null (ask the owner first if you would rather pass it as an argument: it touches many callers). Use `MatchStats.striker()` in both multiplier lines. Check that the AI's brain damage estimate (`scripts/brain/brain_attack.gd` around the `Hex.BONUS` line) is true to this: the +50% applies only for the caster, so the brain applies it only when `target["hexed"] > 0` and that picture came from its own cast (see step 6).
4. Sight: change `Wizard.is_seen_from(point)` into `Wizard.is_seen_by(viewer: Wizard) -> bool` returning `not is_faded() or Hex.on_for(get_tree(), self, viewer) != null`. Delete `UNSEEN_BUMP`. Update the four callers. `Mob` has no viewer wizard, so a mob uses the wizard it is looking at: `wizard.is_seen_by(<the mob's master or null>)`: since a mob is not a caster of a Hex, a faded wizard is simply not seen by it. `HuntersMark.nearest_other(tree, point, not_this)` has no viewer argument of its own: add one (the caster) and use `wizard.is_seen_by(caster)`. The owner said Hunter's Mark is unchanged, so check what it found before: a faded wizard it could find only through the bump or a Hex. With the bump gone, a faded wizard with no Hex is no longer found. That is a change from "unchanged": STOP and ask the owner before choosing.
5. Insect Plague: `wizard.is_seen_by(caster)`.
6. Bubble: in `status_bubbles.gd` show `hexed` only when the viewer (the person at this machine, or this wizard) is the caster or is the hexed wizard themselves. Same for `brain_picture._showing`: `hexed` only when the wizard that holds this brain cast it. The recorder (`match_recorder.gd`) logs states for every wizard and may keep reading the true state.
7. Arrows: in `edge_arrows.gd` `_draw`, for `group == &"hexes"` skip a Hex whose `caster` is not the person's wizard (`get_tree().get_first_node_in_group("player")`). Do it by a generic hook: skip a `thing` that has a `caster` property that is a valid Wizard other than the player.
8. Network: read `docs/handoff/11_network_play.md`. Find how a cast spell reaches the other machines. If a Hex exists on every machine, `caster` must be set there too. If it does not, say so in your report and stop for the owner. (A likeness's `take_damage` returns early, so the driving machine decides the damage.)
9. Tests: change `tests/checks/limits_check.gd` (removed 2026-12-18) as described; add `tests/checks/hex_private_check.gd` (removed 2026-12-18) (+ `.tscn`, and register it in the test suite (removed 2026-12-18) the way the others are): three wizards A, B, C. A hexes B. B is faded. Assert: A sees B, C does not; A's blow on B does 1.5 times, C's does 1 times; B's bubble is shown for A and B and not for C; kill A, the Hex is gone. Also assert that a faded wizard 10 px away is not seen by a wizard with no Hex (the bump is gone).
10. (Dropped by the owner, 2026-12-04: see the decisions above.)
11. Proof: the test suite (removed 2026-12-18), then the same for the other changed checks, then the test suite (removed 2026-12-18), then the test suite (removed 2026-12-18) for the network checks. Report the output.

## Session B: item 2 (the brain stops naming spells)

First say which step of `17_redesign_plan.md` (its last section) and sections 27 and 27a of `23_movement_planning.md` this is (CLAUDE.md requires it). Facts found:
- Spell names in `scripts/brain/`: `brain_self.gd` lines 175-182 (`_wash`: `Hex.on(...)`, `curse.left() * incoming() * (Hex.BONUS - 1.0)`, `Hemorrhage.on(...)`, `Hemorrhage.SECONDS * 0.5 * Hemorrhage.HARM / Hemorrhage.TICK`, and a loop over `brain.notice.known(&"snails")` adding `wizard.max_stamina`); `brain_attack.gd` line ~101 (`total *= Hex.BONUS`) and line ~169 (the snail's `n.caster == wizard`); `brain_hand.gd` line ~283 (`Hemorrhage.TREMOR`); `brain_picture.gd` line ~69 (`Hex.on`).
- `BodyStates.TABLE` (`scripts/wizard/body_states.gd`) already has `"hexed": {"takes": 1.5}`: it is the place for per-state facts. Read the whole file first and follow its form. Add what is missing under the state names `bleeding` (harm per tick, tick seconds, seconds), `drained` (the tremor in pixels), `pursued` (a snail on the heels: lethal).
- The owner decided: the true figure from the spell's data wins over the old hard-coded one; small changes in AI choices are allowed, but report any difference. Also keep Hex's new rule (Session A): the +50% is for the caster only, so the brain counts `hexed` on a foe only for its own Hex and on itself never as its own bonus (a hex on the brain's own wizard is the rival's, so its `takes` counts against it).
Steps:
1. Read `BodyStates.TABLE` and the code that reads it. List every place in `scripts/brain/` that names a spell class (`grep -nE "Hex|Hemorrhage|InvincibleSnail|Fireball|Leech|Vacuum" scripts/brain/*.gd`) and say how you will replace each.
2. Move each figure into `BodyStates.TABLE` or the spell's `.tres` (`Spell.strikes` / `applies`), and make the brain read it by state name. Keep names out of the brain.
3. Add `tests/unit/brain_names_test.gd` (removed 2026-12-18) (follow the form of the other tests in `tests/unit/` (removed 2026-12-18)): it reads every `scripts/brain/*.gd` and fails if one contains a spell class name taken from `SpellData` (names of files in `scripts/spells/` as classes). Prove it can fail: run it once with a name left in, and show the failure, then remove the name.
4. Run the test suite (removed 2026-12-18), then the brain checks (`brain_spells_check`, `limits_check`, `ai_drills_check` may already fail for known reasons in `16_open_work.md`: compare with a run BEFORE your change and report only the differences), and `--twice` on each.
5. Report any difference in choices on fixed seeds and the reason (the spell's data and the old number differing).

## Session C: items 3, 4, 5, 6 (small changes)

### Item 3 Thunderclap zigzag
- `data/spells/thunderclap.tres`: `gesture = "thunderclap"` becomes `gesture = "zigzag"`; `effect` becomes `"A clap of thunder that throws back and dazes everyone near you."` (owner confirmed). Cost stays 35.
- `scripts/gesture/gesture_templates.gd`: delete the `"thunderclap"` case in `preview_points` (about line 194) and `_cloud_and_bolt()` (about line 228) if nothing else uses it (`grep -rn "_cloud_and_bolt\|\"thunderclap\"" scripts tests tools`). Other users: `tests/checks/test_gestures.gd` (removed 2026-12-18) lines 153-155 (three near-misses that use the old shape: delete them, and add near-misses only if needed), `tests/legacy_brain/old_brain_hand.gd` (removed 2026-12-18) line 159 (a frozen old brain; change it to `"zigzag"` so it still runs, and say so), and the AI: `scripts/brain/brain_hand.gd` (it draws from `preview_points` through `Spell.drawn`; read how `Spell.drawn` names the gesture and make Thunderclap's the zigzag), also `scripts/wizard/cast_styles.gd` and `scripts/core/pages.gd` mention Thunderclap: read them and change only what names the old gesture.
- RISK: the Air button (middle) also has Featherfall (three wide, bent sweeps). Test that a Spark-shaped zigzag drawn on the middle button now casts Thunderclap and that a Featherfall stroke still casts Featherfall. If `tests/checks/test_gestures.gd` (removed 2026-12-18) shows a clash, STOP and tell the owner (they chose: stop and tell).
- The book's picture is made from the gesture; look at the Thunderclap page and check the line fits.

### Item 4 Page gesture drawing on pickup
- `scripts/arena/arena.gd` around line 205 calls `PageFlight.send(self, from, wizard, coming)` for every wizard that reads. Owner: only the person's own pickups show anything (names included); rivals' pickups show nothing. So call `PageFlight.send` only when `wizard == player` (or the person's wizard on this machine; check how `player` is set in a network game: it is the person at this machine). The page's flight itself is fine to hide too (the owner said nothing at all).
- `scripts/fx/page_flight.gd` `_arrive`: after the `FloatText.spawn(...)` for the name, add a small drawing of the page's gesture beside the name: about 24 px tall, in `color`, for `NAME_LIFE`. Get the points with `GestureTemplates.preview_points(<the gesture name of the page>)` (a spell's gesture is in `SpellData.spells[page].gesture`; a chant has none, so draw nothing for a chant). The book already draws these pictures: find how (search `preview_points` in `scripts/`), and reuse that routine rather than drawing your own. It is an interface drawing, so a line drawing is allowed. Put it as a small `Node2D` or `Line2D` child with a tween that fades it out, positioned at the same row as the name (`NAME_ROWS` rows, `15 px` apart) and to the right of the name, so rows do not overlap.
- Fallen wizard's book: read through the same `PageFlight` path; it shows the drawing too.
- Proof: a check that a rival's pickup creates no `PageFlight`.

### Item 5 Crystals beside the start portal
- `scripts/arena/lab.gd`: `TOWER := Vector2i(-36, -34)` is the tall wall with the crystals, at the far left of the court (`COURT := Vector2i(-36, -12)`, `SECTION := Vector2i(-34, -16)`). `_add_sparring_section` builds the wall with `_levels.build(face_x, _floor_y(...), start, 1.0)`. The start portal is `_lectern` (see `hud.point_to_portal(_lectern)` near line 452). Move the wall to the lectern's side away from the court (owner), clear of fights, keeping the partner always in the court.
- Read what uses `TOWER`, `face_x` and `_levels` (`grep -n "TOWER\|_levels\|LevelWall" scripts tests -r`) before moving it, including the lab check. Take a screenshot of the lab before and after; look at both.

### Item 6 Fire breath (and the other cones)
- `scripts/spells/fire_breath.gd` `_draw`: one flame texture is drawn from `_mouth` along `_direction()` for the full `reach`, whatever the puffs did. Fix: find the nearest stopped puff (`puff["stopped"]` is true) and the farthest point the flame reaches; scale or crop the texture so it ends there (crop with `draw_texture_rect_region` or limit the drawn rectangle's width). Keep the wall splash.
- Check `scripts/spells/spore_puff.gd` and `scripts/spells/water_jet.gd` for the same fault; the owner wants them fixed too if they have it (Spore Puff draws its puffs one by one at their real positions, so it probably has no fault).
- Proof: screenshots of a flame at a wall at three distances (look scene); a check that the drawn tip never passes a wall.

### Hand-play checklist for the owner (Session C)
Cast Thunderclap with a zigzag on the Air button; cast Featherfall and Spark and check neither is mistaken for it. Pick up pages and watch your own and a rival's. Walk to the lab, find the crystals, spar. Breathe fire at a wall.

## Session D: item 7 (jungle thunderstorms)

Facts: `Squall` (`scripts/scenery/squall.gd`) is a `CanvasLayer` that darkens the view on a timetable of the world's age (`period`, `length`, `delay`, `tint`, `strength`, `level()`); the jungle sets it in `scripts/arena/world_scenery.gd` (`rain = true`, `period = 75.0`, `length = 20.0`, `delay = 28.0`, `strength = 0.45`). `ScreenFlash.strike(tree, point, strength := 1.0)` flashes (`scripts/fx/screen_flash.gd`; Jolt calls it with 0.4); `ScreenFlash.lifting(tree)` lifts the Eclipse dark. `SparkStrike` (`scripts/spells/spark_strike.gd`) is the bolt: it stops at the first platform or ground and calls `ScreenFlash.strike(get_tree(), ground)`.
Owner's design: storms of about 30 s starting about 90 s apart, much darker (as in the caves), strikes anywhere in the world, uniformly, one about every second on average but irregular (gaps from 0.2 s to 5 s), each with a warning of about 0.6 s, stopped by a roof like Spark, Spark's damage, wet takes more (the law of lightning in `Damage`, not a rule of its own), may light a fire on dry ground (law of heat), full screen flash for every strike whatever the distance, the game's existing thunder and rain sounds only (make none).
Steps:
1. Read `squall.gd`, `world_scenery.gd` (the jungle part), `spark_strike.gd`, `screen_flash.gd`, `eclipse.gd`, and `CLAUDE.md` rule 15 (dice) and `scripts/core/dice.gd`.
2. Make a `Thunderstorm` script (`scripts/scenery/thunderstorm.gd`) that reads the world's age from the squall (so storm times are the same on every machine) and, while a storm is on, schedules strikes. The next strike's gap must be a function of the world's seed and the strike's index (a fixed pseudo-random sequence, e.g. `RandomNumberGenerator` seeded from the world seed and the strike number), so every machine gets the same strikes without any message. Gap: uniformly irregular, mean about 1 s, between 0.2 s and 5 s (for example an exponential draw clamped to that range). Place: a uniform column over the world's width, from the same sequence.
3. A strike: 0.6 s warning (a flicker/mark where it will hit: reuse the telegraph the game uses for other falling things, look at `Boulder`'s shadow and Spark), then call the same code as `SparkStrike` for the bolt, its damage (use Spark's constant, do not copy the number), roof test and the flash; apply the flash at full strength for every strike.
4. Darkness: set the jungle squall's `strength` higher during a storm (try 0.8) or add a stronger veil during a storm only; the flash must lift it (`ScreenFlash.lifting`). Look at screenshots in a storm and out of it.
5. Fire: ask `SpellTargets` / `Elements` how other lightning lights things (read `Substances`, `Damage`); a strike lights dry ground only where the law says (not on wet ground, not where the rain is putting fire out: the squall's `rain = true`).
6. The AI: a pending strike is `danger_at(point)` (every spell joins the `"danger"` group and implements `danger_at`).
7. Proof: a determinism check (the same seed: the same strike list from two runs with `--twice`), a check that a strike hurts a wizard under open sky and not one under a roof, and that a wet one takes more. Look at screenshots with `WORLD_SEED=0` (the jungle).

### Hand-play checklist for the owner (Session D)
Wait in the jungle for a storm: is it dark enough, are the flashes sporadic, is the warning fair, does it hurt too much or too little, is the sound right (you listen; I cannot).

## Session E: item 8 (portal and jungle jitter, and the AI planner)

Facts: with the AI asleep, portals and jungle each showed a worst frame near 19.4 ms every second against about 16.7 ms in the castle; with the AI awake, jungle physics reached 210 ms once. The planner is `MovePlan.work` with `THOUGHT := 60` in `scripts/brain/move_do.gd`. The edge cache misses (keys use exact body state), so caching will not do. The owner feels regular small hitches and big freezes, in portals and jungle, target 60 fps on vsync with the worst frame under about 20 ms. The owner allows a windowed run with `--audio-driver Dummy`.
Steps:
1. Perf probe: `tests/tools/perf.tscn` (removed 2026-12-18) takes `scene=`, `seed=`, `mode=`, `still=1`. It does not take a biome. Add `biome=NAME` (set `MatchState.first_biome = NAME` before the scene loads) to `tests/tools/perf.gd` (removed 2026-12-18).
2. Run portals, jungle, castle with the AI asleep (`mode=noai`) and awake; record every frame's time (not just the worst per second): extend the probe to print the count of frames over 20 ms and over 33 ms each second.
3. Bisect: hide in turn the portal fields, the scenery (`world_scenery.gd`), the HUD, the weather layer (`Squall`, `EmberRain`, the jungle rain), light nodes; use Godot's profiler (`Performance` monitors and `--verbose`) not custom tools. The portal world has `FieldPortal` nodes: read them. Report which removal removes the hitches.
4. Do not change anything for the visuals without the owner (numbers first, then ask).
5. Planner: change `MovePlan` so its work per frame is charged in simulated seconds (the number of simulated steps), not wall time, so a plan takes the same number of frames every run and can never spike. Keep `THOUGHT` as the budget in the same units. Prove: `--twice` on the brain checks, `tools/ai_trial.py` before and after (read the header of `tools/ai_trial.py` for how), and the jungle probe awake: worst frame under 33 ms, physics under 16 ms on average.
6. Spore puff warnings (`spore_puff.gd` line ~110): add a one-time `push_warning` in `_move_puffs` that prints the puff's position, velocity, age and step the first time one is not finite, and the caster and aim. Run a spore cast in the jungle and with a wind (Tornado, Gust) and water; report if it reproduces. Do not guess a fix.

### Hand-play checklist for the owner (Session E)
Play the portal world and the jungle: are the hitches and freezes gone? Do the AI wizards still move as they did?

## Starting prompts (paste one per session)

Common first lines for every session: "Read CLAUDE.md and docs/handoff/26_notes_plan.md. Work only on the items named below, one at a time. Follow the 'Exact steps' for your session. Do not commit. Stop and tell me if a step does not match the code. Report every 15 minutes."

- **A:** "Session A: Hex private to its caster (item 1) and the air-pocket test (item 9)."
- **B:** "Session B: item 2, the brain stops naming spells. Start by saying which step of 17_redesign_plan.md you are doing. Do session A first (it must be finished)."
- **C:** "Session C: items 3, 4, 5, 6 in that order, one proof each."
- **D:** "Session D: item 7, jungle thunderstorms."
- **E:** "Session E: item 8, the jitter, then the planner."

Order: A, then B, then C and D in either order, then E last (it may need an answer from the owner).
