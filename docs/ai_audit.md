# AI brain audit

For the session working on `scripts/brain/`. An auditing session checks the brain against the owner's rules about every 10 minutes and records findings here. It edits only this file.

**Rules checked:** the AI rule at the top of `CLAUDE.md`; `docs/handoff/25_ai_decisions.md`; the end of `17_redesign_plan.md`; `23_movement_planning.md` sections 27 and 27a;
`18_human_limits.md`.

**How to use it:** fix or answer each OPEN item. Don't mark items fixed yourself; the next pass does that. If you disagree, or a rule can't be met, tell the owner.
Never fix an item by typing a new figure, adding an exception to a check, or loosening a test.

Line numbers are as of the pass that found the item.

---

## Pass 1: 2026-11-30 08:30 (uncommitted work on top of a7e34aa6)

Read in full: `wizard_brain`, `brain_picture`, `brain_belief`, `brain_threat`, `brain_attack`, `brain_self`, `brain_hands`, `brain_places`, `brain_goals`, `brain_stamina`,
`brain_ground`, `brain_priors`, `brain_hand`, `brain_chant`, `brain_level`, `brain_sight`, `brain_danger`, `sky_*`, `estimate_priors.py`.
**Not yet read:** `brain_travel`, `brain_gates`, `brain_explore`, `brain_notice`, `brain_strokes`, `eyes`, `move_*`, `room_scan` (only searched). No game checks were run.

`python tools/ai_rules_check.py --all`: 9 lines fail. `brain_hand.gd:7-8` (CHORD_GAP) is a measured limit of a person's hand, so it is not a choice (ch. 25 rule 3).
The other 7 are real: `move_do.gd:16,24,809`, `move_plan.gd:10,28`, `room_scan.gd:10`, `wizard_brain.gd:37`.

### A. The AI knows what a person could not (ch. 18)

- **A1 OPEN. A rival out of sight is read live.** `brain_picture.gd:45-60` and `81-93`: `body_of(..., seen=false)` still reads the rival's current wet, oiled, burning,
  `burning_time`, frozen, held, slowed, hex, golem, bear, shield, veil, submerged, drawing, dazed, silenced and faded. Only velocity and `grounded` depend on `seen`.
  Rivals stay known for up to 8 s x memory after leaving sight (limits 1, 4, 7).
- **A2 OPEN. Same through `AttackModel._already`** (`brain_attack.gd:130-164`): exact seconds left of each state, read from the wizard, seen or not.
- **A3 OPEN (already listed in `knowledge_check`).** `brain_danger` reads all `danger` and `shoals`, and `sky_places` all `thunderclouds`, whether seen or not.
- `knowledge_check` can't catch A1 or A2: it matches names like `other.stamina`, not state reads.

### B. Hand-set choices inside the parts that were rewritten (ch. 25 rules 1 and 2)

- **B1 OPEN.** `brain_sight.gd:117`: whoever cast at it, within `800.0`, has their distance multiplied by `0.5` when picking the opponent. Typed weight and threshold, outside the score.
- **B2 OPEN.** `brain_attack.gd:201,203`: `own_raised() < 2`, `mirages_set() < 2`, `real_page_near(500.0)`. Typed caps on when a spell is allowed.
- **B3 OPEN.** `brain_attack.gd:255,309` (`reaction_median() * 0.5`), `311` (`dist < 200.0` for self harm over oil), `178` (`< 0.8`).
- **B4 OPEN.** `brain_chant.gd:98`: a failed chant waits a typed `3.0` s. `ai_rules_check.py` misses it.
- **B5 OPEN.** `brain_threat.gd:194`: an unknown stroke counts only inside `-260 / +140` px and over `WARY_SIZE`.
- **B6 OPEN. Figures borrowed to stand for something else:** `brain_threat.gd:153` (casting rate as the decay for a creature's arrival), `170` and `sky_places.gd:50`
  (`harm_per_cast` as the harm of an unknown hazard and of a thundercloud, whose harm is in the game's data).
- **B7 OPEN.** `brain_places.gd:190`: weaving flips after reaction time plus a random amount; `203`: `request_jump(0.8)`.
- **B8 OPEN (partly admitted in ch. 25).** `wizard_brain.gd:18-47` constants still drive `brain_travel` / `brain_gates`: `SWIM_HOLD` (a kept fighting range, which
  `brain_places`' own header says no longer exists; **corrected in pass 2: `SWIM_HOLD` is dead code, see B8a**), `DASH_AFTER`, `DASH_MAX`, `DASH_MIN_MAX`, `GIVE_UP`, `LOOK_AGAIN`, `CLEAR_TRIES`, `COVER_RANGE`, `STRIKE_STAND`,
  `STAIR_PATIENCE`, `PORTAL_LEFT`, `PORTAL_JUMP_FOR`, `PAGE_STEPS_TIME`, `STUCK_FOR`, `AIR_SPARE`. Chapter 25 mentions waits and give-up times, not the ranges and thresholds.

### C. Sources that don't reach the decisions (ch. 23 sections 27 and 27a: "none of this list is optional")

- **C1 OPEN. Stamina's price sees only attacks on the nearest rival.** `brain_hands.gd:87-109` is the only caller of `stamina_value.note`, using `foes[0]` and
  `that_strike()`. Defense, healing, washing, light, getting out, getting somewhere (jumps, gaps, pages, portals) and other rivals give the price no need to hold stamina for.
- **C2 OPEN.** `ThreatModel` ignores who a rival is after (`belief.after_me` is used only by B1), so every known rival is counted as casting at this wizard.
- **C3 OPEN.** `SelfModel` judges against `foes[0]` only (`brain_self.gd:68,129-146,198`).
- **C4 OPEN.** Not in the belief or picture at all, from what was searched: pages others took and fallen books, sounds from off screen, what a chant being said will give,
  a collapse it can see or feel.
- **C5 OPEN.** The plan asks for a check that fails when a decision reads the world behind the picture's back, or a source is read by nothing. None exists. Direct reads
  now: `brain_goals`, `sky_goals` (pages), `brain_self`, `brain_attack` (snails, hex), `brain_places` (waters), `sky_places` (clouds). Chapter 25 admits only some.

### D. Tests changed along with the rewrite (CLAUDE.md 0a; plan: old drills are shown to the owner before any change)

- **D1 OPEN, owner to confirm.** `ai_drills_check.gd`: rewritten, `TRIALS` 16 to 4, controls changed from "idea switched off" to "fact absent".
- **D2 OPEN.** `ai_drills_check.gd:312` (`kit_pages`): the bar was loosened from "greater by more than 0.2" to "greater by anything".
- **D3 OPEN.** `duel_check.gd:68-73`: "wounded, keeps farther off" and "under a third, gets out" are replaced by `threat.worth_now()` falling. That figure is
  `max_stamina / total` by definition, so it passes whatever the wizard does. Nothing now tests that a worn wizard behaves differently.
- **D4 OPEN, owner to confirm.** `brain_spells_check.gd:14,130,212`: some spells now get Ignite alongside, and rivals are held still for all attacks. The comments
  give reasons, but the scenes were made easier for the brain.
- **D5 OPEN.** `brain_switches_test` and `stamina_price_test` are deleted (their code is gone). `stamina_value_test` and `brain_belief_test` are new and not yet reviewed.

### E. Documents

- **E1 OPEN.** `17_redesign_plan.md:157` says "NOT BUILT"; its last section says it was built. `CLAUDE.md` still asks agents to name a step of that replaced plan.
- **E2 WITHDRAWN (pass 2).** The `brain_places.gd` header is not contradicted by `SWIM_HOLD`, which nothing runs.

### In order

No fighting styles or aggression left in `scripts/brain/`; no bare `randf` there; no spell named in the brain; no wait typed in spell data; no stamina threshold on attacking.

---

## Pass 2: 2026-11-30 08:44

Changed since pass 1: `brain_goals`, `brain_travel`, `brain_picture` (a comment), and `limits_check`, `mirage_check`, `new_spells_check`, `room_sense_check`,
`tutorial_ai_check`. Newly read: `brain_travel`, `brain_gates`, `brain_explore`, `brain_notice`. Still not read: `brain_strokes`, `eyes`, `move_*`, `room_scan`.
`ai_rules_check.py --all`: the same 9 lines as pass 1. **All pass 1 items are still open** (B8 corrected below). No game checks were run.

### New in the latest edits

- **F1 OPEN. A typed wait now drives a new decision.** `brain_travel.gd:552-553` puts `NO_FOOT_WAY` into `skip` for `GIVE_UP` (45 s) when a hunt gets stuck, and
  `brain_goals.gd:212` reads it to choose a way by spells. The rule is no new hand-set wait. It is also one flag for all rivals, not one per rival.
- **F2 OPEN.** `brain_goals.gd:211-223`: when the "foe" errand goes by spells, the errand was already scored by straight-line walking time (`_rivals`), so what that
  way costs in stamina and time is not in the score that chose it, unless `MoveDo` weighs it (not yet read).

### Corrections to pass 1

- **B8a OPEN.** `SWIM_HOLD` only runs when `swim(..., fighting=true, ...)`, and both callers pass `false` (`brain_travel.gd:72`, `brain_places.gd:209`). It is dead
  code, not a live range rule. `back_away_from` (`brain_travel.gd:421`, `BACK_AWAY`) has no caller in `scripts/` or `tests/` either. Delete both.

### Knowledge a person would not have (ch. 18)

- **A4 OPEN.** `brain_notice.gd:182-200`: a gate or crossing seen once is read from the world's live list, so it learns that someone else opened it without seeing that.
- **A5 OPEN.** `brain_explore.gd:134-137`: `open.size() < 2` counts every open portal, seen or not. Line 139 reads `remaining()` of a portal out of sight.
- **A6 OPEN.** `brain_explore.gd:40`: `Wreck.covers` consults every wreck, seen or not.

### Hand-set choices

- **B9 OPEN.** `brain_explore.gd:47`: where to explore is chosen by `path length + randf() * 12 - 14 if the same direction`, outside the one score. `brain_goals` scores
  only whether to explore.
- **B10 OPEN (partly admitted in ch. 25).** `brain_travel.gd`: `STAIR_LOOKS_ELSEWHERE`, `STAIR_AWAY`, `QUIET_LONG`, `HELD_UP`, `CLEAR_FOR`, `223` (`dash = 1.6`),
  `watch_progress` (random wander of 1.5 to 3 s). `ai_rules_check.py` finds none of these.
- **B11 OPEN.** `brain_gates.gd:29-30,219-237,304-309`: cover and gate-clearing spells are taken in a fixed order (cheapest first, shields first against several), first
  one affordable, with no score and no stamina price. The comment at line 28 still mentions the removed `nb_ways` switch.

### Tests

- `limits_check`, `mirage_check`, `new_spells_check`, `room_sense_check`, `tutorial_ai_check`: the changes follow renamed code or hold the scene still for what it
  measures. No bar was loosened.

### In order

Travel's `find_path` goes only over ground it has seen (`brain_travel.gd:445-449`); gates, crossings, portals and air pockets are first learned of by sight.

---

## Pass 3: 2026-11-30 08:54

No code, test, data or tool changes since pass 2. `ai_rules_check.py --all`: the same 9 lines. **All earlier findings are still open.**
Used the pass to read `eyes`, and the costing and knowledge parts of `move_do` and `move_plan` (not every line of them; `move_map`, `move_body`, `room_scan` and
`brain_strokes` only outlined). No game checks were run.

### The planner has a currency of its own (CLAUDE.md: one score for every possible action)

- **G1 OPEN. This is the largest gap found in movement.** `move_plan.gd` prices a way in **seconds**, not in points of maximum stamina: stamina spent is counted as the
  time to get it back (`937`: `spent / Wizard.STAMINA_REGEN`), never through `StaminaValue`; harm is turned into seconds by a typed rate (`26`: `HARM := 0.5`,
  `132`: scaled by `(200 / max)^2`). So a spell used to travel is judged differently from the same stamina or harm anywhere else.
- **G2 OPEN.** Typed preferences inside that price: `JUMP_CARE` (`33`, `543`), `RISK` (`32`, `749`), `CHANCE_HARM` (`31`, `944`), `HURT_MOST` (`27`), `SURE` (`35`),
  `SURELY` (`34`, `896`). `GREED` (`39`) only steers the search.
- **G3 OPEN.** `move_do.gd:243`: how much a goal is worth to the planner adds `travel.balked / HELD_LONG` (typed 10) to a value, and `desperate` sets it to 1.0 flat.
  `546`: `reckoned * MORE_THAN_RECKONED - HARM_SLACK`, typed margins on when to give a way up.
- **G4 OPEN.** `move_plan.gd:155`: every spell of the school `"Blood"` is left out of travel by name of school. `ai_rules_check.py` looks for spell names only.

This settles **F2**: the way by spells is not priced in the errand's score, and its own price is in another currency. Chapter 25 admits `MovePlan`'s typed waits, not
that its choices are outside the one score.

### Knowledge

- **A7 OPEN, minor.** `move_do.gd:310-322` (`_safe_beside`) walks the whole world's ground map with no check of what has been seen.

### In order

`Eyes` holds the screen, smoke, dark and Sneak limits. `MovePlan` takes only tiles the wizard has seen (`kit()["knows"]`, `move_plan.gd:935-936`).

---

## Pass 4: 2026-11-30 09:14

Changed: `brain_goals.gd` and `tests/checks/movement_drills.gd`. `ai_rules_check.py`: the same 9 lines. **All earlier findings are still open.** No game checks were run.
(A check at 09:04 found nothing changed.)

- **F3 OPEN.** `brain_goals.gd:63-64`: while a way by spells is active, errands are not scored at all until the goal is lost. A rival, a better page or new danger
  can't change where it is going, however long the way takes. That is a decision that skips the picture. If switching mid-way has a cost, the score should carry it.
- **F1, F2 still stand** for the lines around it. The page branch now stands while the way is worked out (`route.clear`), with no new figure.
- **D6 OPEN, owner to confirm.** `movement_drills.gd:198`: drills with a rival now also give the wizard Ignite. The comment's reason follows from the new scoring, but it
  is another scene changed alongside the brain (see D4).

---

## Pass 5: 2026-11-30 09:24 (taken while `move_do` and `move_plan` were being edited)

A large set of edits answers many findings. `ai_rules_check.py`: still 9 lines. Statuses below replace the earlier ones.

### Fixed

A2, B1, B4, B8a, C2, D2, F3, G4.

### Partly fixed

- **A1.** Out of sight, a rival is now what was last seen, counted down. Left: `brain_picture.gd:61`, `chanting` is still read live for an unseen rival
  (`belief.chanting` reads `shown_words`). Use `seen and ...`, or keep it with the rest of what was last seen.
- **A3.** Hazards are now gated and storm harm is the game's figure. See A8.
- **B2.** `< 2` and `500.0` are gone; `brain_attack.gd:170` `mirages_set() == 0` is still a typed cap, and no score decides it.
- **B3.** Left: `brain_attack.gd:145` (`< 0.8`).
- **B6.** Storm fixed. `brain_threat.gd` creature decay and unknown-hazard harm unchanged.
- **C1.** The price now hears every attack, creature, self-spell and defense. Travel, jumps and spells used to get somewhere are still not offered to it.
- **C3.** Left: `brain_goals.gd:45`, `brain_hands.gd:278-279`, `brain_self.gd:222` use `foes[0]` only.
- **D1.** `TRIALS` is back to 16. The changed controls still need the owner's approval.
- **F1.** Now one flag per rival; `GIVE_UP` (45 s) is still the typed wait.
- **G1.** In progress at the time of reading: `move_plan.gd:934` `_stamina_seconds` still returns `spent / STAMINA_REGEN`, and `move_do` passes no `stamina_price` yet.

### Still open, unchanged

A4, A5, A6, A7, B5, B7, B8, B9, B10, B11, C4, C5, D3, D4, D5, D6, E1, G3.

### New

- **A8 OPEN.** `brain_danger.gd:18` `looked_at` counts `explore.explored` as seen. `brain_travel.gd:161,163,231` mark squares explored that were never looked at, to
  give a direction up. `explore.seen` is the set "written by its eyes alone". Also `on_screen` ignores smoke and dark, and a place seen once is read live ever after.
- **G5 OPEN (may be mid-edit).** `move_plan.gd:132`: `const HARM := 0.5` was removed and `0.5` typed into the line. That does not resolve G2: the figure is the same
  and now has no name, so no check or search finds it. It must come from data, or be raised with the owner.
- **H1 OPEN.** Source not recorded: `brain_belief.aimed_share` uses the rule of succession; add it to the methods table in ch. 25.
- **D7 OPEN. Checks are failing** (`reports/test_history.jsonl`, run of 09:19, before the latest edits; 17 of 159): `ai_drills_check` (all 4 shards),
  `brain_spells_check` (all 4), `behind_wall_check`, `cross_check` (armor, gas, pads, step), `dark_check`, `movement_drills`, `room_sense_check`, `test_gestures`.
  Fix the brain or tell the owner; do not change a scene or bar to get them through.

---

## Pass 6: 2026-11-30 10:41

No file under `scripts/`, `tests/` or `docs/` has changed since about 09:27. `ai_rules_check.py`: the same 9 lines.

### Fixed since pass 5

- **A1** (`chanting` now needs `seen`). **A8**, the main part (`looked_at` now uses `explore.seen`).
- **D3.** `duel_check` measures again whether a worn wizard keeps farther off.
- **G1.** `MovePlan` now prices stamina through `StaminaValue` and harm in points, turned into seconds. **G5.** The typed `0.5` is gone.
- **H1.** The rule of succession is in ch. 25. **E1**, the ch. 17 header.

### Correction

- **G4 is not fixed** (pass 5 said it was). `move_plan.gd` `_learn` still leaves out every spell paid in maximum stamina; only the school's name is gone. Ch. 25 now admits it.

### Still open

- **Checks fail: D7.** The run of 09:37, after the last edits, has the same 17 of 159 failing: `ai_drills_check` (all 4), `brain_spells_check` (all 4),
  `behind_wall_check`, `cross_check` (armor, gas, pads, step), `dark_check`, `movement_drills`, `room_sense_check`, `test_gestures`. The work is not done while these fail.
- A4, A5, A6, A7; A8's rest (`on_screen` ignores smoke and dark; a place seen once is read live afterwards).
- B2, B3, B5, B6, B7, B8, B9, B10, B11, C1, C3, C4, C5, F1, F2, G2, G3. Ch. 25 now lists most of these as outside the score. **Listing a gap does not close it**,
  and the owner has not approved any of them as exceptions.
- D1, D4, D5, D6: await the owner.
- E1's rest: `CLAUDE.md` still asks for the step of the replaced plan. Its text is the owner's to change.

### New, minor

- **G6 OPEN.** `move_do.gd:243`: a second of a way is never worth less than `harm_rate`. The figure is from data, but using it as a floor is a choice with no source.

---

## Pass 7: 2026-11-30 11:41 (the working session is back; `brain_places` was saved as this was read)

Changed: `brain_places`, `move_do`, `brain_goals`. A place reached by spells is now weighed with the other places. `ai_rules_check.py`: the same 9 lines.
No check run since 09:37. All items open at pass 6 are still open.

- **I1 OPEN, remove before finishing.** `brain_places.gd:162`: a debug print marked `DBGPROBE`, switched by the environment variable `WDBG`. It calls
  `brain.go.ask` itself, so turning it on changes what the wizard does.
- **I2 OPEN.** `brain_places.gd:171` `_score_spell_way`: the time of a way by spells is taken as the straight line at walking speed. The planner's own time, the strokes
  and standing exposed while drawing are not in the score, so such a way looks quicker and safer than it is, against walking and against casting.
- **I3 OPEN.** `move_do.gd:417` `stamina_of_way` adds `spell.cost`, not what a drawn size costs (`cost_for`).
- **I4 OPEN.** `brain_places.gd:150-158`: such a place is looked for only 320 px to either side, away from the nearest rival first, and only when a rival is known;
  the first that qualifies ends the search. `foes[0]` again (see C3).
- **I5 OPEN.** `brain_goals.gd:62`: while `go.fleeing`, errands are not scored. The feet can still stop it for a better place, but nothing about errands can
  (compare F3).

---

## Pass 8: 2026-11-30 11:45

Changed: `brain_ground`, `brain_places`, `move_do`. `ai_rules_check.py`: the same 9 lines. No check run since 09:37.

- **I1 fixed:** the debug probe is gone. **I2-I5 still open.**
- **I6 OPEN.** `move_do.gd:417` `plan_now` works a whole way out in one frame (`plan.work()` with no budget). `ask` thinks over several frames. Choosing a place now
  gets a way with no thinking time (ch. 18: the AI does no more than a person), and a long plan can stall the game's frame. Until now only `get_out`, in harm, did this.
- **I7 OPEN, minor.** `brain_places.gd:159`: how often a way by spells is looked for borrows `BrainGoals.EVERY`. `brain_ground.gd:97`: a jump's height is typed as
  `90.0` (twice in `walkable`) rather than taken from the wizard's jump figures.

---

## Pass 9: 2026-11-30 11:55 (large edit, written about 11:53; no check run since 09:37)

### Likely errors: look at these first

- **J1 OPEN.** `brain_explore.gd:136` `for portal ...` is indented one tab deeper than the lines before it. GDScript should reject the file.
- **J2 OPEN.** `brain_threat.gd:208` passes `points` (now `0.0`, set at line 196) as the `ours` argument of `states_worth`. Before this edit it held `mean_blow()`. A coming
  stroke's slowing, rooting and "takes more harm" states now count for nothing.
- **J3 OPEN.** `brain_threat.gd:194`: `name != "" and A or B` reads as `(name != "" and A) or B`. A stroke it cannot name is skipped when it is to one side of it, not the other.
- **J4 OPEN.** `tests/tools/arena_sim.gd:354` still reads `b.travel.danger_wait`, which no longer exists.

### Fixed

A6, A7, B5, B9, G4 (see G7). The typed give-up times, stair and lava waits, dash limits, wander, cover range, clear tries, portal limits (B4, B8, B10) are gone;
`ai_rules_check.py` is down from 9 lines to 7. `HURT_MOST` and `CHANCE_HARM` are gone. `brain_reads_test` now guards part of C5.

### Partly fixed

- **A4, A5.** `BrainNotice.known` limits things to those once seen, and gates are remembered as last seen. Other things it knows of are still read live.
- **B6.** The creature figure changed from decay at the casting rate to a straight ramp over `fight_seconds`. No source for either.
- **B7.** `request_jump(0.8)` is gone.
- **C5.** The new test does not cover `brain_belief`, `brain_sight`, `wizard_brain` or `brain_explore` (`wizard_brain.gd:336,345,374,382` read world lists), nor reads
  through helpers such as `Perils.all`.
- **F1.** `NO_FOOT_WAY` is gone, but `brain_goals.gd:281` is a new fixed rule: feet are given up once lost time exceeds the walk's length. No score compares the two ways.

### New

- **G7 OPEN.** `move_plan.gd:151`: spells paid in maximum stamina are now planned with, but `_dear` treats their cost as ordinary stamina, which comes back.
  Maximum stamina is health. They will look far cheaper than they are.
- **K1 OPEN. Source needed** (ch. 25 not updated): `brain_goals` `_score` counts lost time as expected again; `failed` doubles it each time (a typed factor of 2);
  `brain_hands.gd` adds `lost_by_standing() * min(draw * cast_rate, 1)`.
- **K2 OPEN.** `brain_gates.give_up_on`: a failed crossing is never tried again until the ground changes. That is a permanent rule, not something weighed.
- **K3 OPEN, minor.** `brain_goals` `_score` for rivals in `sky_goals.gd` has no key, so a chase in the sky never counts lost time.

Still open as before: A3's rest, A8's rest, B2, B3, B11, C1, C3, C4, E1's rest, F2, G2 (`RISK`, `JUMP_CARE`, `SURE`, `SURELY`), G3 (`MORE_THAN_RECKONED`,
`HARM_SLACK`), G6, I2-I7, D1, D4-D7.

---

## Pass 10: 2026-11-30 12:04

Changed: `brain_explore`, `brain_threat`, ch. 25. `ai_rules_check.py`: 7 lines. No check run since 09:37.

- **J1 fixed** (the indentation). **J2, J3, J4 still open:** `brain_threat.gd:208` with `:196`, `brain_threat.gd:194`, `tests/tools/arena_sim.gd:354`.
- **K1 partly:** ch. 25 now describes lost time and names the marginal value theorem. Still needed: a link to it, and a source for "lasts as long again"
  and for doubling the cost of a failed try. The theorem alone gives neither.
- **L1 OPEN.** Ch. 25 "Typed values or fixed rules that remain" reads as the whole list but is not. Missing: `MORE_THAN_RECKONED`, `HARM_SLACK` (G3), the floor on a
  second's worth (G6), maximum-stamina spells priced as stamina (G7), a failed crossing never retried (K2), `mirages_set() == 0` (B2), `< 0.8` (B3), spell ways
  looked for only 320 px to either side (I4), and `foes[0]` alone in several places (C3).

---

## Pass 11: 2026-11-30 12:17 (changes from 12:05 to 12:16)

`ai_rules_check.py`: 6 lines. **No check run since 09:37**, when 17 of 159 failed; D7 stands, and none of the edits since has been through the checks.

### Fixed

J2, J3, J4, B2, F2, G6, I5, K2. F1: walking and a way by spells to a rival are now scored against each other. G7: maximum stamina now counts as harm in the planner
(see M1). `RoomScan.THICKET_GAP`, the lava stopping distances and the clear-of-harm distances now come from body and reaction figures.

### Partly fixed

- **B7.** Weaving is now even odds each reaction time.
- **C3.** Self-spells aim at the most dangerous rival, and the self model looks at all of them.
- **I4.** Spell ways are now looked for at every step distance and at each rival.

### New

- **M1 OPEN.** Maximum-stamina spells look counted twice: `move_do.gd:428` `stamina_of_way` includes their cost, and `move_do.gd:447` `max_of_way` is then
  taken off as well (`brain_goals.gd:304`). Check the planner's own `spent` the same way.
- **M2 OPEN.** `brain_goals.gd:107` reads the exact seconds until the world gives way. A person is warned but, unless a countdown is on screen, is not told the
  number (ch. 18). Show where a person gets it, or have the AI estimate it.
- **M3 OPEN, minor.** `move_do.gd:493` names `tools/estimate_moves.py`, which does not exist yet. The records it needs are now being logged, but no wait has
  been replaced by them.
- **M4 OPEN, minor.** Sources without a link: "even odds" for a laid Mirage (`brain_attack.gd:209`) and the even-odds weave.
- **L1 OPEN, now also out of date.** Ch. 25's list was written before the 12:16 edits: it still lists the one-Mirage cap, the old crossing rule, doubling on failure,
  the unscored walk-or-spell choice, errands not scored while getting away, and the `harm_rate` floor.

Still open: A3-A5 (rests), A8's rest, B3, B6, B11, C1, C4, E1's rest, G2, G3, I2, I3, I6, I7, K1, K3, D1, D4-D6.

**Correction to pass 11:** **B3** is fixed (`brain_attack.gd:145` now uses the body's geometry), and no `foes[0]` is left in `scripts/brain/`, so **C3** is fixed too.
Take both off the open list above.

---

## Pass 12: 2026-11-30 12:25 (edits from about 12:19 to 12:25, possibly still under way)

- **N1 OPEN, blocking.** `scripts/brain/brain_moves.gd` reads `res://data/ai/moves.json`, and **that file does not exist** at the time of this pass. `data()` would
  fail on the first wait, which `wizard_route.gd` and `move_do.gd` now ask for. Run `tools/estimate_moves.py` on real logs and keep its output; do not write the file
  by hand. Say which logs it came from: with no `held` records, `held_left` returns 0 and a stuck errand never loses worth.

### Fixed (in code, untested)

G2 (`RISK`, `JUMP_CARE`, `SURE`, `SURELY`, `UNDO_WAIT`), G3, M3. The typed waits, retry counts and forget times of `MoveDo` and `WizardRoute` are replaced by
recorded figures. `ai_rules_check.py` is down to 3 lines: two are the measured chord timing in `brain_hand.gd:7-8` and one is a reset at `move_do.gd:858`; none
looks like a real breach. K1's doubled cost is gone.

### New

- **N2 OPEN.** Ch. 25 does not yet describe `BrainMoves`. Add it with links for the Luby restart cut-off, the Kaplan-Meier estimate and the rule of succession.
  The Luby cut-off assumes a retry is an independent fresh try; say whether that holds for a step retried from the same spot.
- **N3 OPEN, minor.** `move_plan.gd:31` `GREED` is the one typed planner figure left. If it is the usual weighted A* factor, say so in ch. 25 with a link.

D7: no check has run since 09:37.

## Pass 13 (2026-11-30, 13:30). Read from the code; nothing run but `tools/ai_rules_check.py --all`

**Fixed in code, untested**
- **N1** (the missing `data/ai/moves.json` stopping the AI): `BrainMoves.data()` now allows for no file and falls back (`scripts/brain/brain_moves.gd:15-58`). The file still does not exist, so every figure in play is a fallback.
- The log key `t` of `held` and `move` events is now `lasted`, in both the game and `tools/estimate_moves.py`.
- **N2**: ch. 25 now describes `BrainMoves` with links.
- `MORE_THAN_RECKONED`, `HARM_SLACK` are gone.

**New or changed**
- **M5**: the give-up counts are never cleared (`move_do.gd:64,946-951` `_given_up`; `wizard_route.gd:26-27,131,234`). `BrainMoves.wait` says `given_up` is "how many times this one has been given up", but they count every give-up of that kind of step for as long as the object lives, at any place. Waits therefore grow over a match for unrelated attempts. Luby's sequence is for retries of one problem: count per leg/target, or clear on success or a change of errand or ground.
- **M6**: with nothing recorded, the first wait is exactly the expected time (`expected * 1`). Any step whose estimate is a little short is given up the first time: `cast` for a chant expects only a reaction time (`move_do.gd:264`), a stroke only `draw_time` (`:811`). Check in a run how often first tries are dropped; do not add a typed slack.
- **M7**: `undo_seconds` with nothing recorded is "as long again as it takes to get the spell off" (`brain_moves.gd:46-48`). No source links how long a thing takes to go with how long a cast takes. The spells' and perils' own data would be the figure to use, if they hold one.
- **M8**: `tests/checks/movement_drills.gd:37-39` can now write drill runs as logs for the estimator. Figures taken from drills would be fitted to the same scripted places that check the movement, and ch. 25 says "recorded matches". Ask the owner before building `moves.json` from drills.
- **L2**: ch. 25 files "`WizardRoute`'s own" under steering tolerances. `HOP_GAP` (0.6 s), `ON_THE_SPOT` (0.6 s) and `CROSSING_MARGIN` (0.5 s) in `wizard_route.gd:16-21` are typed waits, and `MoveDo.DRAW`/`CHORD` (stroke times, `move_do.gd:9-10`) are not listed at all. `BrainGoals.EVERY` is how often it decides, not only a computing limit.
- **N3** partly: `GREED` is now listed as weighted A*; still no link, and it changes which way is chosen.
- **L1** partly: the typed-rules list was rewritten and now leans on this file for the rest. Mirage's even odds (`brain_attack.gd:209`) and the weave (`brain_places.gd:266`) still stand without a source (M4) and are no longer named in ch. 25.

**Checks**: no run since 09:37 (17 of 159 not ok), including `movement_drills`, which was just edited. Rules check: 3 lines, none a real breach.

## Pass 14 (2026-11-30, 14:35). Read from the code; nothing run but `tools/ai_rules_check.py --all`

- Two crash fixes, no rule broken: errand keys of different types are no longer compared directly (`brain_goals.gd:149`); a rival gone since its blows were noted is skipped (`brain_places.gd:127`).
- The yardstick (frozen old brain) was rebuilt, now with its own `was_move_plan.gd`. No rule broken.
- **M9** (minor): `scripts/wizard/wizard_route.gd` is still shared with the yardstick, and its waits now come from the new `BrainMoves` (`wizard_route.gd:129,233`). The old brain therefore walks with the new brain's give-up rule, so an old-against-new comparison does not measure that change. Say so with any comparison figure.
- No new answer here to M5, M6, M7, M8, L2, N3; ch. 25 unchanged.

**Checks**: the test history shows no run since 09:37 (17 of 159 not ok). Rules check: the same 3 lines.

## Pass 15 (2026-11-30, 14:55). Read from the code; nothing run but `tools/ai_rules_check.py --all`

**Fixed in code, untested**
- **M1**: maximum-stamina spells are no longer counted twice (`move_do.gd:423-431`, `move_plan.gd:959-965`).
- **M5**: give-up counts are now kept per target and cleared on arrival or when failures are forgotten.
- **M6**, mostly: a reaction time is added to the expected time in `MoveDo._over_wait`. Not in `wizard_route.gd` (stair, route), though ch. 25 now says "plus the time to answer" for every step including walk and stair: add it there or narrow the sentence.
- **M9**: the yardstick has its own copy of `wizard_route.gd`.
- **L2**: `HOP_GAP`, `ON_THE_SPOT`, `CROSSING_MARGIN`, `MoveDo.DRAW`/`CHORD` replaced by game figures.
- Also replaced by figures from the game: `CUT_DROP`, `DEEP`, `RUNS_ON`, `STORM_MARGIN`, `SWIM_RISE`, `AIR_SPARE`, `AIR_SCAN`, `PAGE_STEPS`, `SENTINEL_LOOKOUT`, `ATTACK_DRAW`.
- Human limits: dodge watching, "on a bridge", thickets now need the thing to be seen; a portal's time left is an expectation, no longer its exact figure.

**New or still open**
- **M10**: `tools/estimate_moves.py` `cut_off` takes the cost of starting again to be "as long as a success takes". That is an assumption with no source; the logs could measure it (give-up to the next success).
- **M11**: the cut-off can only be one of the recorded success times, and logs made while a wait is in force hold no success longer than it. Re-estimating from such logs can keep or shorten a wait, hardly lengthen it. Say how the logs for each round are to be made.
- **M12** (check in a run): going up for air now assumes a rise of about 237 px/s (was 150) with one reaction time of breath spare (was 1.5 s). Run the ocean checks and watch for drowning.
- **L3**: `wizard_brain.gd:133` still multiplies the untimed stroke by `0.6`, and `brain_strokes.gd:63` takes `0.75` of the usual time as the quick end.
- Open: M7, M8, M10-M12, M4 (even odds), N3 (`GREED` link), and the older items listed in earlier passes.

**Checks**: the test history shows no run since 09:37 (17 of 159 not ok). A great deal has changed since. Rules check: the same 3 lines.

## Pass 16 (2026-11-30, 16:06). Read from the code; nothing run but `tools/ai_rules_check.py --all`

**Fix first**
- **N4**: `tests/checks/eye_check.gd:94-96` reads `brain._eye_time` and expects a brain that has lost everyone to send out a Scrying Eye. The variable is gone and ch. 25 now says the AI never says that chant. `eye_check` is in `tools/run_checks.py`, so it will fail. Taking the behaviour away is the owner's call: tell them before changing or removing that part of the check.
- **M14**: the new worth of a spell that neither strikes nor heals (`brain_goals.gd`, `school_value`, last branch) is a formula of its own: `spell_share * SPELLS.size() / (Pages.EACH.size() + 1)`, then "as good as a blow of the kit". The revealed preference link says choices show what people value; it gives neither that scaling nor that equivalence. This is not an established method as written. Ask the owner, or use a named estimator with the figure taken from data.

**Smaller**
- **M13**: the `GREED` comment says the way found costs at most 1.3 times the best (`move_plan.gd:31`). That bound needs a heuristic that never overestimates; `move_plan.gd:1011` uses `UP_PACE` ("only a guess") and 700. Show it never overestimates or drop the claim. 1.3 itself is still typed.
- **M15**: what harms is now remembered (`brain_notice.gd`), but `perils_known()` hands the movement planner the live nodes, so a known one it cannot see is read as it is now; one that has gone is dropped at once, though `perils_at` believes in it until seen.
- **M16**: `world_stages.gd:40-47`: the new `collapsing()` sits between `seconds_left()` and its comment. And ch. 25 says how long the world lasts is known "once it begins to shake"; in a match's first world nobody has seen it before.
- `brain_reads_test.gd` allows reads by file and group name, so a second, unguarded `"danger"` read in an allowed file would pass.

**Fixed in code, untested**
- M7 (a thing's own `goes_in`), M10 (restart cost measured from the logs), M11 (ch. 25 says how to record), L3, M4 (sources named), B6 (creature arrival), C5, C1 (all uses of stamina offered), M2 (mostly).
- Human limits: harm off screen now comes from memory; its own false pages are counted, not everyone's; the rival it knows nothing of is no longer found; the portal and page figures come from the game.
- Typed distances and times removed from exploring, gates, pages, casts and chants. A Barrier habit now lowers what a thrown spell is expected to do.

**Checks**: the test history shows no run since 09:37 (17 of 159 not ok). Rules check: the same 3 lines.

## Pass 17 (2026-11-30 17:20)

Read the edits since 16:06. Nothing was run but `python tools/ai_rules_check.py --all` (the same 3 lines as before, none a real breach). No test run is recorded since 09:37 (17 of 159 not ok then), and this was another large round, including game scripts (`projectile.gd`, `flaming_sphere.gd`, `golem_form.gd`, `wild_shape.gd`, `wizard.gd`, `caster.gd`: named constants only).

### Fix first

* **M15, still open in part (ch. 18).** `brain_notice.gd` `Remembered._shown` asks `eyes.on_screen(point)`, not `eyes.sees_point(point)`. So a remembered peril behind ground, smoke or the dark of an eclipse, but within the screen's rectangle, is read **live** by the planner (`peril_at`, `surface_at`). `perils_at` in the same file uses `sees_point`, and ch. 25 "What it remembers" says smoke and dark are answered from memory. The code and the doc disagree.

### New

* **M17. A leap over a Flaming Sphere is scored by a different shape than the sphere burns with.** `flaming_sphere.gd` burns when the body's **center** is within `RADIUS + TOUCH` (32 px) of the ball's. `brain_picture.gd` picks it up with that figure, but `brain_threat.gd` then asks `BrainPicture.clears(..., thick = RADIUS)`, which wants about 51 px (half a body's height plus the radius). A leap that would clear it is scored as a hit.
* **M18. Comments split from what they describe.** `brain_priors.gd`: `const MOVING` now sits between `lands()`'s doc comment and `lands()` (the same slip as M16). `caster.gd`: `MIN_POINTS` sits under the comment about where the caster's character is.
* **M19 (small). `brain_gates.cover` now ranks covers by a score, but casts the best one even when that score is below zero**, and does not set it against going round or taking the hit.

### Open, changed

* **M14, still open.** The "revealed preference" formula is replaced by `_chosen_worth` under Luce's choice axiom, and ch. 25 now says it is an estimate that ignores who held the spell. Luce relates the odds of choosing between things offered together. Here (a) the shares come from all casts, so a rarely held spell looks little wanted; (b) the share enters twice (how many casts it gets, and what each is worth), so the result goes with the share squared; (c) the casts it takes are added without taking away what they replace; (d) the old cap is gone. The standard method is a choice model fitted with what was on offer each time (conditional logit, https://en.wikipedia.org/wiki/Discrete_choice). If the logs cannot support that, tell the owner rather than keep an invented formula.
* **N4, unchanged.** `tests/checks/eye_check.gd:94-96` still reads `brain._eye_time`. Dropping the Scrying Eye is the owner's decision; do not change or remove the check without asking.

### Fixed or improved (from reading the code; untested)

* M16: the comment is back on `seconds_left()`, and the collapse time is used only after a first world.
* M13: no bound is claimed for the weighted search any more (`GREED` stays a typed computing limit).
* M6: fully fixed since pass 16 (route and stair waits include the reaction time).
* The unit test's allow list now counts the lines allowed per file.
* Portals and gates that change out of sight are still believed as last seen.
* Dodging a rival's shots uses the rule of succession; the leap and sidestep checks use the real sizes of bodies and shots (but see M17); several typed distances are gone. `MOVING` (40) is typed, listed in ch. 25, and matches `tools/measure_people.py`.

## Pass 18 (2026-11-30 17:33)

Two files changed since 17:20: `brain_stamina.gd` and `brain_threat.gd`. Both changes are speed-ups (a cached lookup, the interpolation written inline, value iteration stopping early), and read as keeping the same answers apart from the early stop. No new rule breach. The rules check shows the same 3 lines; no test run is recorded since 09:37, so neither the answers nor the speed gain is confirmed by me.

* **Small:** `brain_stamina.gd` `SETTLED` (0.5 points) is a new typed computing limit that ch. 25's list does not name. A per-sweep change of 0.5 does not mean the values are within 0.5 of their fixed point: with the chance of the fight going on near 1 the gap can be several times that (the values carry over between updates, which narrows it).
* M14, M15, M17, M18, M19 and N4 from pass 17 are unchanged.

## Pass 19 (2026-11-30 17:42)

Read the edits since 17:33. No new finding. The rules check shows the same 3 lines; no test run is recorded since 09:37, so everything below is from reading the code.

* **M15 fixed:** `Remembered._shown` asks `eyes.sees_point`, so a hidden peril is answered from memory.
* **M17 fixed:** a Flaming Sphere is now scored by how near the body's middle comes, with `RADIUS + TOUCH`, the figure it burns by.
* **M18 fixed:** both comments are back where they belong.
* **M19 mostly fixed:** no cover is cast when its score is zero or less. The cover is still weighed only against doing nothing, not against another way round.
* `SETTLED` is listed in ch. 25, with the limit of what it promises said.
* **Still open from this round of passes:** M14 (the formula for spells that neither strike nor heal) and N4 (`eye_check.gd` reads a removed variable; the owner's call).

## Pass 20 (2026-11-30 18:17)

Read the edits since 17:42. The rules check shows the same 3 lines; no test run is recorded since 09:37.

**M14: the invented formula is gone.** A page of a spell that neither strikes nor heals is now worth the mean of `self_model.spell_value` seen in the AI's own fights, times casts a fight, times fights. That is an ordinary expected value. What remains:

* **a. The figure it relies on does not exist yet.** `data/ai/priors.json` has no `casts_per_fight`, so `brain_priors.casts_per_fight` returns **1.0 for every spell**: a typed guess (the rule: estimate it or tell the owner). `tools/estimate_priors.py` has the new code but its output has not been rebuilt.
* **b. The estimator's ratio is not "casts per fight".** `held_casts` counts every cast the holder made in that world, fighting or not, including by wizards with no fight at all (`count` 0), and divides by fights only.
* **c. Cost is not taken off.** `spell_value` is what casting is worth before its stamina and time (`brain_gates._cover_score` subtracts both itself). `school_value` multiplies the gross figure by the casts.
* **d. Mean over any moment, count over chosen moments.** The value is averaged over every look with a rival known, while people (and the AI) cast when it is worth it. This is likely to value such pages too low.

**New, said in ch. 25 by the work itself:** a page of a travel spell is now worth **nothing** unless its school also strikes or heals better, because `spell_value` does not hold the way it opens. The plan asks every score to weigh every source; this is a known hole, and the owner should know of it.

N4 unchanged.

## Pass 21 (2026-11-30 18:45)

One file changed since 18:17: `brain_travel.gd` now remembers walking searches (`_searched`) while the wizard is on the same tile and the map has not been rebuilt. `WorldNav.path` depends only on what the cache is keyed on, so the answers should be the same. No new finding. The rules check shows the same 3 lines; no test run is recorded since 09:37. M14 (a to d), the travel-spell page value, and N4 are unchanged.

## Pass 22 (2026-11-30 18:54)

Edits since 18:45: `brain_notice.gd` raises `news` when a harming thing is first seen, and `wizard_brain._heed_news` then thinks the way and the goal over again (`arena.gd`: a blank line only). The rules check shows the same 3 lines; no test run is recorded since 09:37.

* **M20. The rethink is wider than its cause.** (Read from the code, not run.) Any new peril sets it off, wherever it is and whether or not it touches the way, including ones spells make during a fight. Each time it calls `go.forget_failures()` (which clears every way and way-over it had given up on, though nothing about those changed), `go.stop()` (which also drops `fleeing`, `chasing`, `desperate`, `braving` and the way out of harm) and blanks `goal`. Fire a row of new perils, such as a rival laying one after another, and the wizard may keep restarting and retrying ways it had already found impossible. The usual method replans when the change lies on the path (D* Lite: https://en.wikipedia.org/wiki/D*#D*_Lite). Ch. 25 has no row or link for this.
* M14 (a to d), the travel-spell page value, and N4 are unchanged.

## Pass 23 (2026-11-30 19:07)

Read the edits since 18:54. The rules check shows the same 3 lines; no test run is recorded since 09:37.

**Good, from reading the code:** `brain_goals.failed` now adds the expected further tries once instead of piling them up on each failure, which is what the rule of succession says. A place it would stand at is now credited with the stamina that comes back there, in the same currency, from the game's own figures, and ch. 25 says so.

* **M21 (small). An errand is not judged at all while a spell route is under way and the feet are off the ground** (`brain_goals.tick`). A swimmer or a wizard on a long way up may not be on a floor for a long time, and whatever has changed meanwhile is not weighed (a goal that is gone is still caught by `brain_travel`). The stated reason is that the way would be reckoned from the wrong place; reckoning from where the current leg lands would keep the decision in the score.
* **Small:** `brain_notice._before_eyes` now samples fixed fractions of the box (0.1, 0.5, 0.9 across; 0.1, 0.5 down). They are computing choices that ch. 25's typed list does not name, and the "as engines do" reason has no link there. One visible point still hands it the whole extent of the thing.
* **M20 unchanged.** Ch. 25 now says a newly seen harm makes it think its way again, but the code still clears every given-up way and drops fleeing for any new peril anywhere.
* M14 (a to d), the travel-spell page value, and N4 are unchanged.

## Pass 24 (2026-11-30 19:42)

Edits since 19:07: `brain_goals.gd`, `move_do.gd` (several ways kept at once, so one asked of elsewhere does not throw another away), `brain_notice.gd` (a remembered pool keeps the level it was last seen at, which is right). The rules check shows the same 3 lines; no test run is recorded since 09:37.

* **M22. `brain_goals.failed` no longer matches the rule it cites.** It now adds `n × t` after n failures. The comment's reason is that 2 tries were expected before anything was seen and "the errand's time was reckoned then", but `_score` counts the errand's `seconds` **once**, not twice. With one try in `seconds`, an expected n + 2 tries means adding **n + 1** more (the pass 18:54 to 19:07 form, which pass 23 praised). If the intent is that two tries are the starting expectation, `seconds` must count two from the start, or be scaled by (n + 2) / 2. Say which, and make the code and comment agree.
* **M23. A way's price can now be stale.** `move_do.has_thought` answers yes for any kept plan to that tile, from wherever and whenever it was thought, and `brain_goals` scores the errand with its seconds, stamina and maximum stamina. The comment says "from a little way off" but nothing limits the distance, and kept plans are not dropped when stamina or the book changes. `ask` thinks again before setting out, but the choice has already been made on the old figures.
* M20, M21, M14 (a to d), the travel-spell page value, and N4 are unchanged.

## Pass 25 (2026-11-30 19:55)

Edits since 19:42: `brain_threat.gd` now keeps what rivals could do for a "look" (the median reaction time) and caches `rate_from`; ch. 25 lists `GRAIN`. The rules check shows the same 3 lines; no test run is recorded since 09:37.

* **M24. The threat score now runs on an old picture, including of the AI's own body.** (From reading the code.) `refresh()` returns early unless the set or order of rivals changes or the median reaction time has passed, and `_harms` is keyed only on rival, distance band, clear line, cover overhead, pace and blocked ways. Left out, and so stale for that long: its own shield (`wizard.has_shield()` is read inside `rate_from`), its own states and velocity (`me`), and, through `_tables` and `_all`, the rivals' stamina and strength. So just after it raises a Barrier, or is frozen or soaked, places are still scored as before. A person's delay belongs to what they must take in, and `brain_picture.gd` says nothing outside it applies that delay; this is a second delay outside the picture, and none at all is due on one's own body. If the aim is speed, put everything the answer depends on in the key (or clear it when `me` or a rival's row changes).
* M22, M23, M20, M21, M14 (a to d), the travel-spell page value, and N4 are unchanged.

## Pass 26 (2026-11-30 20:05)

Read the edits since 19:55, including a rebuilt `data/ai/priors.json` (only `casts_per_fight` was added; no other figure changed). The rules check shows the same 3 lines; no test run is recorded since 09:37. All from reading the code.

**Fixed:**
* **M14 (a to d):** the figures exist now (all 75 spells have one), count only casts made in fights, stamina and time are taken off, and the mean is over moments when casting gains something.
* **M20:** a newly seen harm now drops kept ways, and stops the way in hand only when it lies on it; given-up ways are no longer cleared.
* **M21:** errands are judged in the air again, from where the leg in hand lands.
* **M22:** back to n + 1, matching the rule cited.

**M23, mostly fixed:** a kept way is dropped when the book has changed, stamina no longer covers it, or a new harm is seen. It can still price an errand from a way thought far from where the wizard now stands.

**New:**
* **M25. A link does not back what it is cited for.** Ch. 25 "What it remembers" says engines' sight tests take several points of a target and links Unreal's AI Perception page. That page describes sight range, view cone and clipping, and says nothing about testing several points (checked 2026-11-30). Cite a source that does say it, or drop the claim and list the sample points as this project's own computing choice. (Unreal's `IAISightTargetInterface` reference may be the right one; I have not checked it.)

**Still open:** M24 (the threat score runs on an old picture, including of its own body), the travel-spell page value, and N4 (`eye_check.gd`; the owner's call).

## Pass 27 (2026-11-30 21:08)

Read the edits since 20:05 (11 files). The rules check shows the same 3 lines; no test run is recorded since 09:37. All from reading the code.

**Fixed:** M24 (the threat look is now refreshed when its own shield, states, health or motion, or a rival's hold, health or stamina, change; left out of `_state`: its own `veil` count, which `harm_to` reads). M25 (the link is gone and the sample points are called this project's own).

**New:**
* **M26. `brain_goals.failed` has changed form again, and its comment is not true.** With no leg time it adds `(n + 1) / cast_rate` and says this is "the time a try at an errand is given in `_score`". A try there is `seconds + 1 / cast_rate`: the errand's own walk is left out of every retry. With a leg time it adds `(n + 1) * max(seconds, reaction)` and no longer the `1 / cast_rate`. Settle what one try costs, from `_score`, and keep it.
* **M27. A fact about water is written into the planner.** `move_plan.gd` makes up `{"harm": 0.0, "pace": slowed}` for water, "see Pond", because `Pond.peril_at` returns nothing for water although its own comment says water slows. Say it in `Pond.peril_at`, so every reader of perils gets it (facts of the world live with the thing, not in the brain).
* **M28. A recorded-duration limit is now applied to a different quantity.** For "fly" and "ride", `_over_wait` is given `_stalled(leg)` (time since last coming 1 px nearer) where it was given the time in the leg, but `BrainMoves.wait` is still worked out from `expected` and from how long whole moves take. A move can now go without progress for as long as a whole move was allowed. The 1 px is a typed tolerance not in ch. 25.
* **M29 (small).** `piranhas.gd` `peril_box` lost its 8 px margin, but `peril_at` there still harms in `water.grow(8.0)`, and `BrainNotice.Remembered.peril_at` now tests the box with no margin while `perils_at` in the same file still grows it by 8. A remembered shoal misses its edge.
* **Small:** `caster.gd` `reads_as` was put between `cast_stroke` and its doc comment (the same slip as M16 and M18).

**Still open:** M23 (partly), the travel-spell page value, N4 (`eye_check.gd`; the owner's call).

## Pass 28 (2026-11-30 21:28)

Read the edits since 21:08. The rules check now shows 2 lines (the measured chord timing; the third was a reset value, now written `-INF`). No test run is recorded since 09:37. All from reading the code.

**Fixed:**
* **M26:** one try is the errand's seconds plus the time between casts, and n failures multiply the tries by (n + 2) / 2, which is what the comment says. (Small: `lost_now` counts a failure as half the time between casts only, without the errand's seconds, so the two places price a failure differently.)
* **M27:** water's slowing is said by `Pond.peril_at`; the planner's made-up entry is gone.
* **M29:** `piranhas.gd` `peril_box` now covers everywhere the fish can bite.
* The `caster.gd` comment is back on `cast_stroke`.

**M28, changed, partly open.** The stall limit has its own step names ("fly stall", "ride stall") and ch. 25 says no recording exists for them. But nothing would ever make one: `tools/estimate_moves.py` names steps "fly" and "ride", never these. So the limit stays the move's own estimated time for good, unless the estimator learns them. The new ch. 25 section calls this "the usual stuck detection in game movement" with no link (the standard-practice rule asks for one).

**M23, partly:** a kept way is no longer set out on from where it cannot be walked onto. An errand can still be priced from a way thought far off.

**Small:** `move_do.gd`: `_can_settle_at` was put between `_settle` and its doc comment (the same slip as M16 and M18, again).

**Still open:** the travel-spell page value, and N4 (`eye_check.gd`; the owner's call).

## Pass 29 (2026-11-30 21:38)

One change since 21:28: exploring leaves out a way whose harm is at least all the wizard has left (`brain_explore.gd`; ch. 25 says so). The cut is the game's own fact (a wizard with none left is dead), so no new breach. The rules check shows the same 2 lines; no test run is recorded since 09:37.

* **M30. Only exploring weighs the harm along a walk.** `walk_harm` is used in choosing where to look (and in waiting among thorns), but the errands scored by `brain_goals._score` (pages, portals, gates, a hunt) count a walk by its seconds alone, so the same way through lava or thorns costs nothing there, and no way is left out for being deadly. The rule is one score from every source: put the harm of the way into `_score`.
* M28 (partly), M23 (partly), the travel-spell page value, and N4 are unchanged.

## Pass 30 (2026-12-01 00:15). A new auditing session takes over; the working session was still editing

`brain_explore.gd` and `brain_goals.gd` were saved at 00:11. There is no copy from before that save, so this pass reads them as they are, not as a change.
`ai_rules_check.py --all`: the same 2 lines (the measured chord timing). No test run is recorded since 11-30 09:37 (17 of 159 not ok then). Nothing else was run.

* **M30, partly open.** Exploring now counts the harm along a way (`brain_explore.gd:99-102`). Pages, portals, gates and hunts still count a walk by its seconds or
  length alone (`brain_goals.gd:221,230,237,246,260`); `_pages` takes off `_risk` at the page itself, not along the way.
* **M31 (small).** `brain_explore.gd:102`: the harm is turned into seconds with a typed floor, `maxf(explore_rate(), 0.001)`. With nothing worth finding, any harm at
  all then outweighs any distance. Which ground to explore is also still chosen by its own cost in tiles, not in points.
* **Checked, still open:** N4 (`eye_check.gd:94-96` reads `_eye_time`, which no script has; the owner's call). M28 (`move_do.gd:662,930` use "ride stall" and
  "fly stall", which `tools/estimate_moves.py` never writes). `data/ai/moves.json` does not exist, so every wait in play is a fallback.

## Pass 31 (2026-12-01, the save of 00:12:57)

Changed: `brain_explore.gd`, `brain_goals.gd`. When nothing is worth anything, going back over old ground now takes no way that has any harm on it
(`choose_explore(start, true)`). `ai_rules_check.py --all`: the same 2 lines. Nothing else was run.

* **No new breach.** With a gain of nothing, refusing any harm is what the one score would say, and no figure was typed.
* **M32 (small).** The fallback's own comment (`brain_goals.gd:106`) says it goes over its ground "where a rival may have come". That is a gain, and it is scored
  nowhere, so the way is treated as worth nothing. The comment at `brain_explore.gd:102` ("one who dies on the way") now also covers the unhurt case, which it
  does not describe.
* M30 (partly), M31, M28 and N4 are unchanged.

## Pass 32 (2026-12-01, the save of 00:17:10)

Changed: `brain_explore.gd`, `brain_goals.gd`. The separate fallback is gone, and "explore" is now always one of the scored errands, with ground left or not.
Going over seen ground refuses any harm. `ai_rules_check.py --all`: the same 2 lines. Nothing else was run.

* **M32 fixed:** going back over old ground is now scored with the other errands.
* **M33 OPEN. A borrowed figure.** `brain_goals.gd:268-269`: with no unseen ground left, going over seen ground is still worth `explore_rate()`, which is
  `page_rate` (how often pages are come upon while looking) times a page's mean worth. The rule removed here said pages are come upon only on ground not yet
  looked at. So a gain recorded for new ground now stands for whatever old ground may hold (a rival who has moved there, a fallen book), and it competes with
  real pages, portals and hunts. Estimate what seen ground yields, from the record or the belief about where rivals are, or tell the owner.
* **Small:** neither the "no harm over seen ground" rule nor this worth is in ch. 25.
* M30 (partly), M31, M28 and N4 are unchanged.

## Pass 33 (2026-12-01, the save of 00:20:12)

Changed: `brain_explore.gd`, `brain_goals.gd`. `ground_left()` and the "no harm over seen ground" rule are removed. `ai_rules_check.py --all`: the same 2 lines.
Nothing else was run.

* **M33 OPEN, now wider.** Nothing tells unseen ground from seen any more: `_unseen` (`brain_goals.gd:268-269`) always scores exploring at `explore_rate()`, the
  rate pages are found on new ground, and `choose_explore` takes any way short of a deadly one. So once everything has been looked at, it still values going round
  again as if it were new, and will take harm for it. This also parts from frontier exploration as cited (Yamauchi), which ends when no frontier is left;
  `look_afresh` starts it over. What it has seen is a source (ch. 18, limit 5) and the score no longer reads whether any is left.
* **Small:** `_unseen` has no `##` comment now, and its name no longer says what it does.
* M30 (partly), M31, M28 and N4 are unchanged.

## Pass 34 (2026-12-01, the save of 00:25:16)

Changed: `brain_explore.gd`, `brain_goals.gd`. Walking harm now counts against pages, portals, rivals, gates and the way out; a page can be scored both on foot
and by spells; `ground_left()` is back. `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

**Fixed:** M30 (the harm of the way is in the errands' value), M33.

**Look at these first**
* **M36 OPEN. A rival can vanish from the options because of the walk.** `brain_goals.gd` `_rivals`: `value` is now net of walking harm, and `value <= 0.0:
  continue` drops the rival before any way by spells is considered. A rival past deadly lava (harm INF) is never gone to, even by flying over. In `_take`
  ("foe"), the way by spells is also priced from that same `value`, so it is charged the harm of the walk it avoids. Keep the gross value and take each way's
  own harm off it, as `_pages` now does.
* **M34 OPEN. With nothing unseen and nothing worth going for, it has no errand.** The fallback that went over old ground is gone (00:17), and `choose_explore`
  is now reached only through the explore option, which needs `ground_left()`. `seen` only grows, so a wizard that has seen everything and knows of no rival
  never goes looking again, though rivals move. Check in a run.

**Also**
* **M35 OPEN. A way not yet thought out is scored as free** (`_page_by_spells`: cost 0, the walk's or straight line's seconds). It then outscores the same page on
  foot whenever the walk harms at all. This is an assumption with no source and is not in ch. 25.
* **M37 OPEN (ch. 18, limits 5 and 19).** `_rivals`, `_gates` and `_way_out` measure harm along `travel.raw_path`, which is "over the whole world's map", unseen
  ground included. `_take` uses `find_path`, which keeps to what it has seen.
* **Small:** `_rivals` takes the harm of the walked path but the seconds of the straight line.
* M31, M28 and N4 are unchanged.

## Pass 35 (2026-12-01, the save of 00:28:58)

Changed: `brain_goals.gd`, `brain_places.gd`. `offense_from(feet, once_there)` no longer asks whether a rival is on screen now when judging a place it would
first travel to (`fight_rate`). `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

* **No new breach.** It rightly stops an off-screen rival from always being worth nothing to go to. It still uses the rival as last known.
* M34, M35, M36 and M37 are unchanged, as are M31, M28 and N4.

## 2026-12-01 (by the writer of the code, not an audit pass)

* M30: addressed (`brain_goals`; the route map now walks flat ground step by step, so the harm is added up along it).

## Pass 36 (2026-12-01, ch. 25 saved at 00:33:39)

Changed: `25_ai_decisions.md` only (a section on errands). It matches the code as of pass 35.

* **M34 stands, now stated in ch. 25** ("With none and nothing else worth anything, it stands"). Saying so does not close it, and the owner has not agreed to it.
* **M38 OPEN, found by the working session itself.** Ch. 25: a route is points up to a jump apart, but walk harm (`ThreatModel.walk_harm`) and walking time
  (`BrainGoals._seconds`) count each as one tile, so both come out far too small. It bears on every errand score, M30's fix included, and on `harm >=
  max_stamina` (a deadly way may be taken as safe). Measure along the distance between the points.
* M35, M36 and M37 are not mentioned there.

## Pass 37 (2026-12-01, saves of 00:36 to 00:37)

Changed: `brain_goals.gd`, `brain_explore.gd`, `scripts/world/world_nav.gd`, `tools/estimate_priors.py`, `data/ai/priors.json` (only `meet_rate` added).
`ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

**Fixed or better**
* **M34 and M33 fixed:** exploring is always an errand again, but seen ground is now worth only the chance of meeting a rival, from a figure estimated from the
  record (`meet_rate`), and pages only while ground is unseen (or in the sky).
* **M38, partly:** walking times now use `WorldNav.length`. Still counting points as tiles: `ThreatModel.walk_harm` (`brain_threat.gd:204-208`), so harm along a
  way is still far too small, and `_take` "explore" (`lost_now() <= _seconds(brain.route.remaining())`). `raw_path`'s `round_about.size() <= path.size() + extra`
  compares points with tiles too.
* `SHORT_JUMP`, a typed figure in `world_nav.gd`, is gone.

**New**
* **M39 OPEN. Meeting a rival is scored as pure gain.** `explore_rate` adds `meet_rate * harm_rate * worth * fight_seconds`: the harm it would do in a fight, with
  none of the harm it would take. A rival it does know of is scored by the net trade, never more than the strength they have (`fight_value`). So an unknown rival
  can be worth more than a known one, and a wounded or weak wizard is drawn to look for fights. Net the harm taken, from the same record or belief.
* **M40 (small).** `WorldNav` now charges a leap's cost for a leap of any length. The yardstick (`tests/yardstick/`) walks on the same file, so an old-against-new
  comparison does not measure this change.
* **Docs:** ch. 25's "2026-12-01: errands" section is already out of date (it says exploring ends with the unseen ground, and that it stands), and `meet_rate`
  needs its line there with a source.

M35, M36, M37, M31, M28 and N4 are unchanged.

## Pass 38 (2026-12-01, saves of 00:41)

Changed: `brain_goals.gd`, `25_ai_decisions.md`. `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

* **M38 narrowed, and passes 36 and 37 overstated what was left.** The `WorldNav` change of 00:36 stops long leaps standing in for walking, so flat ground comes
  out point by point and counting points is about right there. What remains: a leap or fall still counts as one tile in `ThreatModel.walk_harm`, which also never
  looks at the ground between its two ends. Ch. 25 dropped its "Known wrong" line; this part is still so.
* **Fixed:** errands are timed by the way's length, not the straight line (pass 34's small item).
* **M37 OPEN, wider.** `_way_tiles` now also times rivals, gates and the way out along `raw_path`, over unseen ground included. Use `find_path`, or only a way
  that `through_known` accepts, as `_pages` does.
* **For the owner to confirm:** ch. 25 records "owner, 2026-12-01: when there is nothing else to do they hunt rivals, and start well before the map is done". The
  auditing session did not see that said.
* M39 and its pure-gain value are unchanged, as are M35, M36, M40, M31, M28 and N4.

## Pass 39 (2026-12-01, saves of 00:55 to 00:56), with a sweep for vetoes on harm

**The owner's point (00:58): a rule that forbids a move into harm is a hand-set rule. Jumping in, walking in, going round, a spell's way and going elsewhere are
options, each priced and compared.** Earlier passes missed this whole class. Passes read for typed figures and missed typed yes/no answers, and
`ai_rules_check.py` does not look for them.

**Fixed in this save (read from the code; nothing run)**
* The leap into harm that was always held (`if into: brain.route.hold_leap()`) and the thorns treated as lethal to anyone with no fire (`brain_danger.lethal_at`)
  are gone. The map now adds a toll for known harm (`_toll`, `WorldNav.path`), and `_steer` compares going on with not going on.

**V: places where harm still answers yes or no. All OPEN.** (ch. 17 table, "Escape from harm" and "Answering a stroke, a stone, fire": options like any other.)
* **V1** `brain_hands.gd:196`: a spell that carries it is not offered if it sets down where anything hurts, though the next lines already price that harm.
* **V2** `brain_ground.gd:58,99` (`bad_drop`, `walkable`): a place to walk to is never considered if the way drops into anything harmful.
* **V3** `brain_places.gd:280`: dodging side to side turns away from any harm at all.
* **V4** `brain_travel.gd` `_steer`, the `within` block: standing in harm, it always backs or spells its way out; going on through is not compared.
* **V5** `move_do.gd:358-370` (`_safe_beside`, `get_out`): only places with no harm at all are candidates; a place with little harm does not exist to it.
* **V6** `brain_travel.gd:300-301` (`_take_another_way`): "nobody goes to stand in what harms them", so the target is moved.
* **V7** `brain_attack.gd:152`: a cast is ruled out when the spot past the rival is in danger.
* **V8** `wizard_brain.gd:144`: no chant while standing in any danger, however slight against what the chant gives.
* **V9** `brain_travel.gd` `_cost_of_waiting`: the opposite veto. A thing that stays (thorns, a pool, spikes) makes waiting cost INF, so it goes through at any
  price short of death. A spell's way is tried only when it does not go on, and turning to another errand is not in the sum.

**Left as the game's facts, not choices:** no leap out of what holds the feet. A way that takes all its strength is refused (`_toll`, `_walk_harm`, exploring);
check this against Second Chance and the golem.

**Also in this save**
* **M41 (small).** `_leap_price` is taken off pages only; rivals, gates, portals and the way out do not pay for their leaps.
* **M31, wider.** `_toll` turns harm into tiles with the same typed floor, `maxf(rate, 0.001)`.

## Pass 40 (2026-12-01, saves of 01:00)

Changed: `brain_goals.gd`, `brain_travel.gd`. `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

* **V9, mostly fixed.** A thing that stays no longer makes stopping cost INF: it costs what the way is for (`worth_of_way`), so harm is now weighed against a value.
  Left: a way by its spells is still tried only after deciding not to go on, so it is not one of the things compared; and the whole errand is counted as lost,
  with nothing for the next best errand it would take instead, which tilts it toward pushing through.
* **M42 OPEN. The same walk's harm is counted twice for most errands.** `worth_of_way` adds the harm back only where the option has a `"harm"` key, which only
  walked pages do. Rivals, portals, gates and the way out store a `value` already net of walking harm, which `_steer` then compares with that harm again. The more
  harm on the way, the less the errand seems worth; it can go to zero or below.
* **M43 (small).** `_is_current` answers yes for any portal, gate or way out, so `worth_of_way` may read another one's value. With no stored value it uses
  `brain.route.remaining()`, which counts points, not tiles (M38).
* V1 to V8 are unchanged.

## Pass 41 (2026-12-01, saves of 01:03)

Eight brain files. `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

**Fixed:** V1, V2, V5, V6, V7, V8 (each now priced or removed), M36 (a rival past a costly walk stays an errand), M42.
**Partly:** V3 (weaving now turns toward the lesser harm; still a rule outside the score). V4 (going on is compared with backing out, but backing out is charged
the whole errand, as if it could not be taken up again).

**New**
* **M45 OPEN. A losing errand can be taken.** `brain_goals.choose` lets a rival with `rate <= 0` through when it can go by spells, and in `_take` "foe" with no
  way on foot `on_foot` is -INF, so any spell way beats it, however negative `by` is. Require `by > 0`.
* **M44 (small).** With a deadly walk, `value` is -INF and `harm` INF, so `worth_of_way` gets -INF + INF, which is not a number.
* **M46 (small).** Harm where a spell sets it down is priced for one reaction time (`brain_hands.gd`, dash and carry); `_safe_beside` prices a stay as
  `1 / cast_rate`. One question, two lengths of time.

## 2026-12-01 (by the writer of the code, not an audit pass), on pass 39 and 40

Addressed: V1 to V8, M42, M36. Open: V9's rest (next best errand; a spell's way compared on the spot), M31, M35, M37, M39, M41, M43, M28, N4, and the golem and
Second Chance in "a way that takes all it has".

## Pass 42 (2026-12-01, ch. 25 saved at 01:06)

Ch. 25 now states the owner's rule: harm is a price, never a veto. It is added to **the rules checked** by this audit.

* It matches the code as read, and names two gaps still open (the next best errand; a spell's way compared on the spot).
* Not named there: V3 (weaving still turns by a yes/no comparison outside the score), M45 (a losing errand can be taken by spells), V4's rest.
* M44, M45, M46 are unchanged.

## Pass 43 (2026-12-01, saves of 01:10 to 01:13)

Changed: `brain_goals`, `brain_threat`, `brain_travel`, `move_do`, `tools/estimate_moves.py`. `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run.

**Fixed:** M37 (errands read only ways over seen ground), M39 (an unknown rival is scored net of the harm taken), M41, M42, M44, M45, M28 (stalls are now
recorded for the estimator). V4 and V9: giving up now costs what is lost less what the next best errand would bring.

**New**
* **M48 OPEN. A thing's after-harm is counted twice.** `walk_harm` and `_toll` now add `after` in full on getting in (`entry_at`), while `hazard_at` still adds
  `after / fight_seconds` for every second inside. Take it out of one.
* **M47 (small).** An errand with no seen way is timed along the straight line with no harm and no leaps, so unknown ground scores better than a known way
  round. An assumption with no source, not in ch. 25.
* **Docs:** `lost_by_giving_up` cites Charnov 1976 with no link, and ch. 25's "Not yet in the sum: the next best errand" is now out of date.

**Still open:** V3, V4 and V9's rest (a spell's way is not compared on the spot), M38 (a leap or fall still counts as one tile; `worth_of_way` and
`lost_by_giving_up` time `route.remaining()`, which counts points), M43's rest, M35, M40, M46, M31, N4.

## Pass 44 (2026-12-01, saves of 01:31 to 01:33)

`brain_explore.ground_left` and `move_do.can_go_by_spells` now answer no where there is no map of ways. Guards, not choices: **no new breach**.
`ai_rules_check.py --all`: the same 2 lines. Open items as in pass 43.

## 2026-12-01 (by the writer of the code, not an audit pass), on pass 43

M48 fixed. M47 and the Charnov link are now in ch. 25.

## Pass 45 (2026-12-01, saves of 01:47)

Changed: `brain_threat`, `brain_travel`, ch. 25. `ai_rules_check.py --all`: the same 2 lines. Nothing run by the auditor.

* **M48 fixed:** along a way, after-harm is counted once, on getting in.
* **M47** is now stated in ch. 25 and stays open (the owner has not approved it).
* **M49 (small, to check).** With `spread_entry` false, a thing whose only harm is after-harm leaves `hazard_at` at 0, so the fallback for a thing in `danger`
  (`harm_per_cast / HURT_GRACE` a second) may apply and add a typical blow on top of the entry harm.
* **M50 (small; M35's source).** Ch. 25 cites Dellin and Srinivasa for weighing an unthought way as free. The abstract (arXiv 1603.03490, read by the auditor's
  helper; abstract only) backs putting off costly evaluation, and says nothing of pricing the unevaluated as free. A way not yet walked or paid for is not a free one.
* **For the owner:** ch. 25 now lists 20 spells `brain_spells_check` gives the AI that it does not cast, with scores, "for the owner's judgment".
* V3, the spell-way part of V4 and V9, M38's rest, M40, M43's rest, M46, M31 and N4 are unchanged.

## Pass 46 (2026-12-01, save of 01:53)

`brain_places.gd`: a place where it holds still is credited with returning stamina whether or not it is on the floor. This matches the game
(`wizard.gd:915`: it comes back whenever the wizard is not stepping) and removes a yes/no condition. **No new breach.** `ai_rules_check.py`: the same 2 lines.
Open items as in pass 45.

## Pass 47 (2026-12-01, save of 01:56)

`brain_places.gd`: the `wizard.is_on_floor()` condition on returning stamina is back, and its comment is gone.

* **M51 OPEN (small).** The game returns stamina whenever the wizard is not stepping, in the air too (`wizard.gd:915`). The condition denies that, and asks about
  where the wizard is now, not the place being judged. If it was put back to mend a behavior, the cause is elsewhere: say what it was.
* `ai_rules_check.py`: the same 2 lines. Other items as in pass 45.

## 2026-12-01 (by the writer of the code), on passes 45 to 47

M50: ch. 25 reworded. M51: the condition went back because removing it failed the drill "loft: Shadow Step" and did not fix the flee drills; the cause there is not
found, so M51 stays open. M49: every `after` thing today also has a harm a second, so the fallback does not apply; still open.

## Pass 48 (2026-12-01, ch. 25 saved at 02:01)

* **M50 fixed:** ch. 25 now calls the free pricing of an unthought spell way its own assumption.
* **M35 and M47 stay OPEN, for the owner:** two optimistic assumptions with no source (an unthought spell way costs nothing; unseen ground has no harm and no
  leaps). Both are stated; neither is approved.

## Pass 49 (2026-12-01 07:05; saves of 02:17 to 06:14, no watch running for most of them)

Read the full diff: 12 game and brain scripts, `eye_check.gd`, two estimators, `priors.json`, ch. 25. `ai_rules_check.py --all`: the same 2 lines. The auditor ran
no game checks; `reports/test_history.jsonl` still ends 11-30 09:37.

**Fixed or sound**
* Heals: the cap is now on what is mended, with the burn taken off after (`SpellFacts.net_heal`). Gone rivals are dropped from the picture. Crossing extra cost
  comes from the crossing's own span. `on_target` is estimated from the record.
* **M35, M47:** ch. 25 records the owner's answer ("sure i guess that's fine? idk what other options there are"). Auditor to confirm with the owner.

**For the owner**
* **N4:** the Scrying Eye assertion is **removed** from `eye_check.gd` (and its header rewritten). Dropping that behavior was the owner's call; no approval is
  recorded.
* Ch. 25 reports: against the old brain 58% of duels and 71% of four-way games, neither decided; 288 damage taken a game to 181 (much of it a heal bug since
  fixed, not replayed); 60 s of eight wizards takes 62 s of computing to the old brain's 41 s.

**New**
* **M52 OPEN. Data is accepted or dropped by whether the drills pass.** `estimate_moves.py` now writes `"held": []` always, and `moves.json` is not installed,
  because recorded figures broke drills. So every wait is a stand-in, and `jump_fit` is never used. Ch. 25 says OPEN. Find why the figures break them.
* **M53 (small).** `on_target_spells` counts blood within a typed window (0.2 s before to 3 s after a cast); not in ch. 25.
* **M54 (small).** `fit_jumps`: a hand-written Newton solver with a typed prior variance (100) and minimum (10 rows), and no link in ch. 25 for logistic
  regression (standard-practice rule).
* **M55 (small).** `wizard_route.gd`: a leap counts as fallen two tiles below both ends, a typed figure.
* **M56 (small).** A fallen leap is forgotten only by landing it (`BrainTravel.fallen`), and the toll steers away from trying. A change in the ground does not
  clear it, unlike lost errands (`forget_failures`).
* V3, the spell-way part of V4 and V9, M38's rest, M49, M51, M31, M40, M43's rest and M46 were not touched.

## Pass 50 (2026-12-01, saves of 07:12)

`brain_notice`, `brain_threat`, `brain_travel`, `brain_explore`, `world_nav`: answers about places are now kept for one frame, and `toward_known` uses one engine
search limited to seen squares (`AStar2D`'s neighbor filter and partial path). Read as speed work that keeps the same answers and the same limits on what it may
know. **No new breach.** `ai_rules_check.py`: the same 2 lines. Neither the speed nor the sameness of the answers has been run by the auditor.
Open items as in pass 49.

## Pass 51 (2026-12-01 07:50): full read of the AI, not only what changed

Asked for by the owner. Read in full: every file in `scripts/brain/`, `scripts/wizard/wizard_route.gd`, `scripts/world/world_nav.gd`, `tools/estimate_priors.py`,
`tools/estimate_moves.py`, `tools/ai_rules_check.py`. **Not read in full:** the test scenes, `data/ai/*.json`, the game code the AI calls (only spot checks).
No file in the AI changed since pass 50. Nothing was run but `ai_rules_check.py --all` (the same 2 lines). Behavior has not been observed.

Earlier passes read changed lines, so most of what follows is old code, not new damage.

### Rules that decide instead of a price (all OPEN)

- **V10. Only the AI loses its spell when hit.** `wizard_brain.gd:137-138`: a hit of 6 or more (typed `INTERRUPT_DAMAGE`) while it draws makes it drop the stroke.
  `_interrupt_cast` has no other caller: a person's stroke is dropped only by a faint, ice or death (a hit does close a person's chant box, so that half matches).
  `brain_attack.gd:237-239` also counts a hit as breaking a rival's stroke, which is not true of a person. For the owner: should a hit break strokes for everyone, or no one?
- **V11. Harm is still a yes/no in movement.** The pass 39 sweep missed these: `brain_gates.gd:155,204` (a harmful tile is never a place to look from or make for);
  `move_do.gd:350` (`toward`); `brain_travel.gd:158-165` (an explore target that harms is given up, whatever the harm); `move_plan.gd:553` (it never casts a
  carry, launch, climb or state from a tile that harms, so it cannot plan to fireproof itself from inside fire).
- **V12. A cast that missed once is forbidden for life.** `move_do.gd:173,1044` put it in `failed`; `move_plan.gd:630` drops every way using it. Nothing clears
  `failed`, not even a change in the ground. Jumps that fall short are priced (`leap_again`); casts should be the same.
- **V13. A way by spells is not compared.** `brain_places.gd:200`: not weighed at all where a walk exists, however long or harmful. `brain_travel.gd:154,171,215`
  (`_take_another_way`): the first one found is taken without setting its price against waiting, going on or going back.
- **V14. Drops decide.** `brain_hands.gd:199` and `brain_attack.gd:154`: a carry or dash that sets down lower than a jump's height is never offered, whatever it
  gets away from. `brain_explore.gd:96`, `brain_gates.gd:156`: no drop without a way back.
- **V15. "Its own thing is still there" zeroes a cast.** `brain_attack.gd:177-184`, `brain_self.gd:205-221`: worth is 0 if the earlier one is on screen near the
  rival (attacks) or merely on screen (self spells, however far off or useless there).
- **V16. Clearing a gate is cast outside the score** (B11, still open). `brain_gates.gd:322-348`: the cheapest spell it can pay for, cast without being compared
  with anything the hands could do; `stand_clear` forces a walk back.
- **V17.** `brain_hand.gd:137-138`: if any shot is coming, a spell that forms at the stroke's end is put a typed 0.4 of the way to the rival, whatever the spell.

### Things the score leaves out (all OPEN)

- **M57. Breath is in no score.** Only `swim()` thinks of air (`brain_travel.gd:356-361`). Places weigh nothing for drowning, and a `walk`, `weave` or `leap`
  choice never reaches `swim()`, so an underwater fight can run the breath out.
- **M58. A leap's landing is never looked at.** `brain_places.gd:61-65`: the place is judged at take-off height, with no ground check (walks get `walkable`). A leap
  out over lava or a pit reads as safe.
- **M59.** `brain_places.gd:245-246`: following the route counts no harm from the ground, unlike every other place. Line 52: side steps and leaps are not generated
  when the only danger is a falling stone.
- **M60.** `brain_hands.gd:143-164`: a strike at a creature takes off nothing for what the spell does to its caster.
- **M61.** The sky scores its own way: `sky_goals.gd:27-38` has no count of new pages and no leap or harm terms as on the ground; `sky_places.gd` weighs no stamina
  coming back and no spell that moves it.
- **M62 (ch. 18).** `brain_explore.gd:139-147`: ground counts as seen when its square is on screen, dark and smoke or not.
- **M63 (typed, not in ch. 25's list).** `brain_travel.gd:60,63` (0.4 s, 3 rows, 6 columns), `:217` (0.8 pace); `brain_hand.gd:10,12` (`HOLD_STILL`, `DRAG_MARGIN`);
  `move_plan.gd:285` (0.8 of a ride), `:602` (half a chance throw); `brain_goals.gd:292` (a portal is worth `explore_rate` for `fight_seconds`, a borrowed
  length); `estimate_priors.py` (floors 0.02 and 1e-4, `CLEAR`, `ENGAGED`, `BREAK`, and a hand-written fitting search, as M54).

### Earlier items checked again and still standing

V3 (`brain_places.gd:280`), V4 and V9's rest, M31 (`brain_explore.gd:104`, `brain_travel.gd:482`, `move_plan.gd:130`), M38's rest, M46, M51 (`brain_places.gd:164`),
M52 to M56.

## Owner's answers (2026-12-01, given to the auditing session), on pass 51 and passes 49 to 50

* **V10: a hit cancels a person's drawing too, same threshold (owner's last word: "id rather hits cancel my drawing too. same threshold."). To be done. OPEN.**
  A hit of 6 or more while any wizard draws drops the spell, a person's as an AI's. Since 2026-10-17 only the AI's was dropped.
  - It is a rule of the game, so write it once for every wizard (`wizard.gd` where it takes damage), with the 6 beside it, not in `WizardBrain`; the brain reads it.
  - A person's stroke is `Caster`'s, not `Pen`'s. `Caster.clear_stroke` drops it, but with the buttons still held `_process` begins a new one on the next frame:
    ask for a release first. Show the same "Interrupted!" sparks, and see that it works for each person in a network game.
  - Chant boxes are not part of this and stay as they are. A check should prove both sides of the threshold for a person and for an AI.
  - `brain_attack.gd:237-239` (a hit counts as breaking a rival's stroke) then becomes true.
* **M35: accepted by the owner, to be done. OPEN.** Charge a spell way not yet thought out a lower bound, not zero. A spell way holds at least one cast, so it
  costs at least the cheapest movement spell the wizard holds (its stamina and drawing time, from the spell data), with travel timed no slower than the fastest
  way it has. With no such spell there is no spell way. This is the admissible heuristic of A* (Hart, Nilsson and Raphael 1968); no typed figure. Ch. 25 needs
  the link and its "costing nothing" entry replaced.
* **M47: stays as it is (owner approved).** It can be named in ch. 25 as the freespace assumption, a standard method (Koenig, Smirnov and Tovey 2003,
  https://idm-lab.org/bib/abstracts/Koen03a.html; D* Lite uses it, https://www.cs.cmu.edu/~maxim/files/dlite_tro05_abs.html). Seen only as search summaries.
* **N4 closed:** the owner approved removing the Scrying Eye assertion.

## Pass 52 (2026-12-01 08:25, saves of 08:22)

Changed: `move_plan.gd`, `move_do.gd`, `world_nav.gd`. `ai_rules_check.py --all`: the same 2 lines. Read from the code; nothing run, so neither the speed nor the
sameness of the plans is confirmed.

* **Speed work: no new breach.** A queued step now reads at most one new stroke per call and is worked out again later; readings are kept on the map of ways and
  shared by all wizards. Checked: `Caster.reads_as` binds every spell, not the asker's book, so the answer is the same for everyone and tells nobody anything.
* **A fix:** a dragged stroke is now remembered by the ratio of its two lengths as well as its angles.
* **M64 (small, ch. 25).** The new computing limit (one fresh reading a call) and the new grain (a tenth, on that ratio) are not in "Not inside the one score".
* **Note on M35:** thinking a way out can now take more frames, and until it is thought it is weighed as costing nothing. M35's lower bound (accepted) covers this.
* V10 (hits and drawing) and M35 are not touched yet.

## Pass 53 (2026-12-01 08:31, saves of 08:29)

`move_plan.gd`, `move_do.gd` and `world_nav.gd`: everything pass 52 described is taken back out. **M64 is moot**, and so is the fix to how a dragged stroke is
remembered: two drags with the same angles and different lengths share one reading again. `ai_rules_check.py`: the same 2 lines. Nothing run.
