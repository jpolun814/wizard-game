# How an AI wizard decides (rewrite of 2026-11-30; read before touching `scripts/brain/`)

Owner's goals: every decision weighs everything it can reasonably know; no hand-set rules, weights, waits or thresholds; no styles; difficulty changes only a
person's limits (reaction, aim, typing, memory); standard, published methods only; code that can be improved over time.

## The methods, and where each comes from

| Part | Method | Source |
|---|---|---|
| One shared store every decision reads | blackboard | https://en.wikipedia.org/wiki/Blackboard_system |
| Choosing | maximum expected utility over all options | https://en.wikipedia.org/wiki/Expected_utility_hypothesis ; http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter09_An_Introduction_to_Utility_Theory.pdf (section 9.3; NOT its hand-tuned curves) |
| Options that take different times | semi-Markov options, scored as gain less (value rate x time), the average-reward criterion; the rate is the marginal value theorem's | https://people.cs.umass.edu/~barto/courses/cs687/Sutton-Precup-Singh-AIJ99.pdf ; https://en.wikipedia.org/wiki/Marginal_value_theorem |
| Where to stand | generate places, score each, take the best (Unreal's Environment Query System; Killzone's position evaluation) | https://dev.epicgames.com/documentation/unreal-engine/environment-query-system-overview-in-unreal-engine ; https://www.guerrilla-games.com/read/killzones-ai-dynamic-procedural-tactics |
| What stamina is worth | value iteration on a single-resource revenue-management dynamic program; the bid price is V(s) - V(s - cost) | Talluri & van Ryzin, https://business.columbia.edu/sites/default/files-efs/pubfiles/3958/Tutorials2005-chapter06.pdf ; Sutton & Barto ch. 4, http://incompleteideas.net/book/the-book-2nd.html |
| What a rival may hold and how often they cast | Dirichlet-multinomial and Gamma-Poisson beliefs; how strong they are, and how often a rival casts, estimated from recorded matches (empirical Bayes) | https://en.wikipedia.org/wiki/Dirichlet-multinomial_distribution ; https://en.wikipedia.org/wiki/Empirical_Bayes_method ; https://arxiv.org/abs/1207.1411 |
| Which spells a rival is expected to cast | every spell as likely as another until the match shows otherwise (owner, 2026-12-24, #354); what is seen cast and taken in the match teaches it. No record of earlier matches goes into it | the symmetric Dirichlet prior |
| Whether a blow lands | the chance the target's reaction time (lognormal) is longer than the warning, fitted to recorded shots by maximum likelihood; corrected per rival by how often they have in fact been hit (Gamma prior) | https://lindeloev.github.io/shiny-rt ; https://en.wikipedia.org/wiki/Maximum_likelihood_estimation ; https://en.wikipedia.org/wiki/Beta-binomial_distribution |
| How a rival's habits change that for one kind of blow (a Barrier against shots) | a hierarchical estimate: each way a blow reaches them has its own Gamma posterior, centered on the figure for all ways | https://en.wikipedia.org/wiki/Empirical_Bayes_method |
| What a spell that neither strikes nor heals adds to a page | expected utility: the mean of what casting it was judged worth in the AI's own fights, times the casts a fight those who hold it make (from recorded matches; one until then, a guess). A travel spell gets nothing from this: its way is not in that judgment | https://en.wikipedia.org/wiki/Expected_utility_hypothesis |
| Whom a rival's next blow is meant for | rule of succession over the bodies there are to aim at | https://en.wikipedia.org/wiki/Rule_of_succession |
| Health in a fight with several | a player's share of all strength, the normalized score of multi-player search | https://webdocs.cs.ualberta.ca/~nathanst/papers/multiplayergamesthesis.pdf |

| Where to look for what it does not know of | frontier-based exploration: make for the nearest boundary between what it has looked at and what it has not | Yamauchi 1997, https://ieeexplore.ieee.org/document/613851/authors |
| Which way a rival steps from its shots, and so where to lead them | the rule of succession over the shots watched | https://en.wikipedia.org/wiki/Rule_of_succession |
| Dodging side to side | even odds of turning, the mixed strategy of matching pennies | https://en.wikipedia.org/wiki/Matching_pennies |
| Whether a rival has seen through a false page | even odds for each one laid, nothing being known | https://en.wikipedia.org/wiki/Principle_of_indifference |
| Searching for a way by spells | weighted A*, weight `MovePlan.GREED` (no bound claimed: the guess may overshoot) | https://en.wikipedia.org/wiki/A*_search_algorithm#Bounded_relaxation |

## What it remembers

A place it can see is read from what is there. A place it cannot (off its screen, behind smoke, in the dark) is answered from memory (`BrainNotice`): a thing
that harms over an area is remembered as it was when last seen, so one that has come since is unknown to it and one that has gone is still believed in; any
other danger counts only if it has set eyes on it. A page, a gate, a portal and a crossing are known once seen. How long the world will last is known only once it
begins to shake, and only to one who has been through the shaking in an earlier world. A gate opened out of its sight still stands as far as it knows.

Whether it can see a thing with an extent is asked of several points of what lies on its screen, not only the nearest (0.1, 0.5 and 0.9 across and 0.1
and 0.5 down: a computing budget of this project's own). One point seen is taken as the thing seen. What it sets eyes on that harms and did
not know of makes it think its way again when it lies on that way (D* Lite replans for changes on the path:
https://en.wikipedia.org/wiki/D*#D*_Lite).

## Standing, and judging an errand

The game gives stamina back only to one who is not walking, so a place where it would stand is also credited with what the stamina that comes back is worth
(`StaminaValue`). Part way along a way by spells, errands are reckoned from where the leg in hand sets it down.

## The currency and the one score

Strength is maximum stamina (what a wizard loses when hurt). Among me (h) and the rivals I know of (h_i, believed), my standing is U = h / (h + sum h_i). Measured in points of my
own strength, a point of mine is worth 1 and a point of a rival's is worth **w = h / sum h_i**. So, with nobody writing a rule: hurt, or outnumbered, my own safety counts for more
than their harm; whole against a worn rival, pressing counts for more.

    score(option) = E[harm done]*w + E[strength gained] - E[harm taken while doing it and after] - price(stamina used) - rho*seconds + E[value of what it gets me]

`rho` is what a second is worth (points): the points a second of the best errand `BrainGoals` has found. `price` comes from the stamina program. Spells, chants, places and errands are all scored in these points and the best of each is taken. What is still outside it is listed at the end.

## The parts (all in `scripts/brain/`)

| File | Class | What it is |
|---|---|---|
| `brain_priors.gd` | `BrainPriors` | figures estimated from recorded matches (`data/ai/priors.json`, made by `tools/estimate_priors.py`) |
| `brain_belief.gd` | `BrainBelief` | per rival, from what was seen only: spells, how often, stamina, strength, how often they are hit |
| `brain_picture.gd` | `BrainPicture` | the shared store: self, rivals, creatures, shots, stones and strokes on their way, darkness. A new thing is taken in only after a reaction time. (Pages, gates and places that harm are still read from the world's lists, through what the eyes have noticed) |
| `brain_attack.gd` | `AttackModel` | what one cast does to one rival (from `Spell.strikes` and the laws) |
| `brain_throw.gd` | `ThrowPrice` | what being thrown costs, from where the body would land: one price for every reader (#414) |
| `brain_threat.gd` | `ThreatModel` | what comes at me: things in flight now, and what rivals are expected to cast, at any place and posture |
| `brain_self.gd` | `SelfModel` | what a spell or chant cast for oneself changes (from `Spell.helps`/`heal` and the chants' data) |
| `brain_slips.gd` | `BrainSlips` | how its hand slips: the aiming error, and the chance that a stroke is read as the spell it means (#433, #439; the table is `BrainReads`) |
| `brain_aim.gd` | `BrainAim` | where its own cast will start, and so the way, distance and fall from there to a point (#427) |
| `brain_ground.gd` | `BrainGround` | what the ground about is like: drops, cover overhead, where a step would end |
| `brain_stamina.gd` | `StaminaValue` | the value of stamina (value iteration) |
| `brain_hands.gd` | `HandOptions` | every thing the hands can do now, each scored |
| `brain_places.gd` | `BrainPlaces` | every place the feet can make for nearby, each scored |
| `brain_goals.gd` | `BrainGoals` | where to travel: every page, portal, gate, rival, unseen ground, each scored |
| `brain_breath.gd` | `BrainBreath` | its breath under water: the nearest air, how long it is to there, and what drowning would take, counted into every place and every stroke that stops it |
| `brain_progress.gd` | `BrainProgress` | how each errand is getting on: the time and the tries that came to nothing |
| `wizard_brain.gd` | `WizardBrain` | sense, picture, choose, carry out |
| `sky_brain.gd`, `sky_places.gd`, `sky_goals.gd` | `SkyBrain`, `SkyPlaces`, `SkyGoals` | the same, for the sky world, where places are anywhere in the air |

Carrying out is unchanged in kind: `BrainHand` (strokes), `BrainChant` (typing), `BrainTravel` (walking a way), `MoveDo` (ways made by spells), `BrainSight`/`Eyes` (seeing).

**How fast a body walks** is one rule for the game and the AI (`BodyStates.walking`): every state of the table that has a pace, a bear's and a golem's, and half with no stamina. A row of the picture has it worked out once, when the row is made (`BrainPicture.walk_of`, from what shows on the body and the stamina it is believed to have), and `pace_of` answers 0 while it is held. Its own walking over time is one sum too (`BrainPace`, `BrainPicture.paces`, #416): the pace it has now while each state on it lasts, and what is left as each ends. Errand times, places, the look ahead for harm and the planner all read it; a flight keeps the pace it was worked out at (`PlanLeg.pace`), and a way thought at a walk the body has since lost is thought again. The map's own leaps are refused to a body too slow to cover them (`MoveMap.covers`). Still on the plain pace: how near an errand has been brought (`BrainTravel._note_progress` and `WizardRoute.seconds_left`, a length in one unit, so that a state coming or going is not read as time lost).

**What a spell does to how a body moves** is priced with its states (`AttackModel.states_worth`), as seconds in which the body cannot get out of the way:

* **A pull** (`strikes` `pull` and `pull_reach`): the pull at the body's distance from the hole (`Motion.drawn_in`, which the hole itself uses) drags it `pull / 60` px/s each tick, and by `pull - Wizard.SHOVE_SHED` px/s more each second when that is above 0, as `Wizard.pull` has it; the share of its walking pace that takes, never more than all of it, summed over the seconds the hole lasts (`Motion.pace_lost`). The caster is charged the same at their own distance from where they would lay it.
* **A pit** (`parts` `pit`): the seconds to fall to the bottom and jump out, `sqrt(2d/g) + (v - sqrt(v^2 - 2gd))/g`, with `v` the jump's speed (`Motion.pit_seconds`), and `d` how deep the AI's own stroke digs within the level's limits (`AttackModel.pit_depth`). Deeper than a jump rises, the fight's length.

**What a throw is worth** (`ThrowPrice`, #414) is one price that a cast, a rival's threat, a place and a page all ask: into lava (from where the body would land: along the way it is carried, until rock stops it, and under each step of the way down to the first rock, over ground it has seen; a throw aside, as a Tornado's, is a chance by how far the air lets such a speed take it), what the one thrown cannot do while it walks back, its time in the air, a stroke or chant broken off, and fire under them. A threat row for a spell that only throws is kept. What the thrown one can do from somewhere else is asked of the threat model for a cast; for itself and for places it is what can be done now, more or less often as recorded fights are at that distance (`ThreatModel.in_reach`). Where no place is known (a page), it is the average over the places it knows of (where it could stand in the squares seen, every few columns; its own lava costs it nothing while it is proof against it), looked over one at each look (`ThrowPrice.look_over_places`). No fall hurts in this game, so a drop counts only for what lies under it. Not priced: the walk back from a throw aside, an Earthquake's knocks, and a throw into water.

**Drowning** (`strikes` `drowns`: Vacuum) takes nothing while the body has air (`Lungs.BREATH` seconds) and then `harm` every `every` seconds until it ends, so what counts is the time it is expected to hold past the air. One `kept_up` ends when its caster casts again, at the recorded rate, so that wait is exponential: `(e^(-rate x air) - e^(-rate x lasts)) / rate` seconds. No law of blows touches it (a veil, a hex, ice), and stone does not breathe. The chants a held breath stops are not priced: there is no figure for their share of casting.

**What digs** (a part `pit`) opens in the rock, or in a ridge of the peaks. It is no blow and no threat for one who stands on a bough or a plank over the rock (`BrainGround.on_rock`); every other spell put on the ground lands on a bough too.

**A pool's shock** (`strikes` `shock`) is never on the one a blow strikes. It is counted for whoever else stands in that water with the one cast at (`PondQueries.shared`), and for the one cast at when the blow misses; a caster in that water is charged it too.

## Where its casts start

A shot, a beam or a stream does not leave the middle of the body. `Spell.leaves` says where each one starts and `SpellCast.start_of` is the one answer, asked by the recipe that makes it and by `BrainAim`, with the AI's own staff, the body turned as the cast will turn it (`WizardStance`, #429). A shot goes from the side its stroke ended on, so the hand ends a stroke on the side it was aimed from (`BrainAim.solve`, `ending_beside`); where no side holds, the spell is no option. The angle, the distance (reach and flight time), the fall of a lob, the height of what flies level and the open line to the target are all reckoned from there; who may be in between is only whom it knows of. A new spell that leaves the staff or the mouth says so in its data. Not reckoned from there: a rival's cast still to come and a blow judged from a place it has yet to stand on (which way either will be pointed is not known), and where the AI itself will have got to by the end of the stroke.

## Giving up, waiting and getting stuck

No wait or giving-up time is typed. `BrainMoves` holds them all; `tools/estimate_moves.py` writes what recorded matches say into `data/ai/moves.json`.

| Figure | From the record | With nothing recorded |
|---|---|---|
| how long a step (cast, settle, mount, flight, ride, way out, undo, walk, stair) is waited on | the restart cut-off with the least expected time to succeed ([Luby, Sinclair, Zuckerman 1993](https://www.cs.utexas.edu/~diz/pubs/speedup.pdf)), counting what starting again costs (the time recorded from giving a step up to beginning it again) and treating an attempt given up as censored ([Kaplan-Meier](https://en.wikipedia.org/wiki/Kaplan%E2%80%93Meier_estimator)) | their universal sequence 1, 1, 2, 1, 1, 2, 4 ... times how long the step was expected to take plus the time to answer, counted for the one leg |
| how often a kind of move comes off; the planner expects 1 / p tries | [rule of succession](https://en.wikipedia.org/wiki/Rule_of_succession) | the same rule with nothing seen: even odds |
| how much longer a hold-up lasts | mean residual life from the [Kaplan-Meier estimate](https://en.wikipedia.org/wiki/Kaplan%E2%80%93Meier_estimator) | as long again as it has lasted (an assumption: [Lindy](https://en.wikipedia.org/wiki/Lindy_effect)) |

Each errand keeps the time it has lost (spent without getting nearer, by the seconds of its way still to go; when the way's end moves, with its rival or to the
next stretch of ground it has not seen, what it is measured against moves as much; the time lost stands until it is nearer than ever, or comes up with the
rival it hunts) and what its failed tries are expected still to take. Both are added to what the errand
takes, so a stuck errand's rate falls until another is worth more (the marginal value theorem, https://en.wikipedia.org/wiki/Marginal_value_theorem). A change in
the ground forgets it all.

How long a thing in the way takes to go once a spell has got to it is the thing's own figure (`goes_in`). The record that fills `moves.json` is made with no
`moves.json` in place: with one, no step is held longer than the file already says, and a wait could only be kept or shortened.

Stamina is kept for every use there is for it: what the hands could do, and a leap, a way by spells, a gate or an errand by spells (`WizardBrain.uses`). A leap
along a way it is already walking is not put to the price.

## Not inside the one score (as of 2026-11-30)

Typed values that limit computing, not choices: `MoveDo.THOUGHT`, `OUT_EVERY`, `SUPPOSE`, `SUPPOSE_ROOM`, `AROUND`, `WAY_OUT`; `MovePlan.AIR_CASTS`, `FLY_MOST`,
`STEEPS`, `THROWS`, `RIDE_MOST`, `STATE_BITS`, `PERILS_MOST`, `NEAR_PERIL`, `SHORT_WALK`, `SHORTCUT_PLACES`, `GREED` (weighted A*), `UP_PACE`, `LEAN_EVERY`,
`LEAN_WITHIN`; `BrainPlaces.STEPS`, `SAMPLE`, `PAST`; `BrainGoals.EVERY`;
`BrainExplore.SQUARE` and `RINGS`; `BrainNotice.AGAIN`; `SkyPlaces.WAYS` and `OUT`; the two degrees to which `MovePlan` tells dragged strokes apart (a stroke drawn over a moving view is judged by what the game's own reader makes of it,
and carries where it then points), `ThreatModel.GRAIN` (the tables of what each rival could do are made again, no sooner than the median reaction time, only when what they are made from changes: its own shield, states, veil, health, motion or attack rate, or a rival's distance, hold, health, stamina or what they are believed to hold and cast; distance, health and stamina told apart to 32; what stands between and overhead is looked at again at every look), `StaminaValue`'s `STEP`, `KEPT_OFFERS`, `SWEEPS` and `SETTLED` (no further sweep after one that moved nothing by more; not a bound on how far the values are from where they settle); `BrainGoals.next_point` (six steps).

Steering tolerances (slack for lining up a stroke, arriving at a tile, standing still): `MoveDo.STILL_FOR`, `ON_THE_SPOT`, `EDGE`, `AT_A_FACE`, `FULL_STROKE`,
`HOP_ON`, `LAID_FOR`, `SCREEN_EDGE`, `HIGHER_WHEN_SHORT`, `LEAST_LAID`, `VINE_SCALE`; `MovePlan.SETTLE`, `CLEAR`, `FOOT_AHEAD`, `AT_THE_TOP`, `STEP_UP`,
`SIGHT`, `LAID_AT_ONCE`, `RIDE_FROM`, `TILTS`, `WADE_LEAP`; `WizardRoute`'s own.

Other fixed choices still made:

* A body counts as moving above `BrainPriors.MOVING` (40 px a second): a typed line, the one the odds of a hit were measured with (`tools/measure_people.py`).
* An unknown hazard with no figure of its own counts as an average blow (from the recorded matches).
* How often a rival's hand is looked over, and the other typed figures `docs/ai_audit.md` lists as open.
* A way by spells is looked for one place at a time.

## Sources not yet in the picture

* Sounds from off screen. (A page seen being taken counts as one sighting of its spell, and an errand
  that cannot be done before a world gives way is worth nothing.)
* The chants `minimap`, `insight`, `rift` and `dowsing` are never said: the game gives an AI wizard nothing for them (`Rituals.said_by`). Nor is the Scrying Eye:
  an AI wizard does not read its window, so saying it is worth nothing. `deep_breath` is said only to get through gas.

## Cover from a sentinel

Each cover is scored: the harm of the bolts it stops (from the sentinel's own figures) and what else casting it is worth, less its stamina and time. A portal that
closes out of sight is still there to it until it sees the place.

## Bounds on a gain

No option is worth more than there is to be had: an attack, at most all the strength the rival has left plus what they could do in a fight; added harm (a curse,
hurry), at most their strength; the value of stamina, at most all the rivals' strength. Stamina is kept for harm, which can be done again, not for a curse or a
hold, which is not had twice over.

## Weak in the drills (2026-11-30; the drills' check went with the test suite on 2026-12-18, so some may be mended)

Each of these is weighed in the score; what the drills showed is that it seldom wins.

* A spell that lifts or hides the caster (Rocket Jump, Sneak, Decoy) is rarely or never worth casting as scored.
* A blow adds to a page only what it beats the best blow held by, so a second school of weaker blows adds nothing by them.
* Lily pads, thorns and ice under or about a rival raise the worth of fire and breaking spells little or not at all.
* A great stroke drawn overhead is often not read or answered before the spell falls.

## 2026-12-23: Slam and Shadow Cast (issue #110)

Slam is an attack read from its data like any other. Shadow Cast is one more gift in `SelfModel` (`helps.echoes`): the harm the brain already expects to do, again, for as long as the shadow would last
(`lasts`, or until `breaks_at` harm at the rate harm is coming). No new hand-set figure. Not in the picture: a rival's shadow (where its copies come from) is not noticed or aimed around.

## 2026-12-26: what stopping to draw costs under water (issue #420)

A stroke the view would drag is drawn standing, and out of its depth nothing stands: it comes down from its last stroke and sinks. So:

* The hand waits only for a moment that will come (`BrainHand.wait_for`: the top of the stroke it is in, or the bed, by the game's own swimming figures and the
  measured drift table). Sinking with neither in reach, the spell is no option.
* Every option of the hand carries the breath the stop takes (`BrainBreath.lost_by_stopping`): the stop itself, the height lost in it, and the lungs it does not
  fill near the surface. It is nothing with breath to spare. The standing terms count the wait as well as the drawing.
* `HandOptions.cost_of` (what a spell is worth over many casts) is its stamina and the time of the stroke only: none of where it happens to be just now.
* `BrainPlaces.lost_by_standing` leaves breath out, so it is not counted twice.
* `BrainHand.STILL_STEP` and `BrainBreath.STEP` are how finely a stop is looked ahead (computing limits, not choices).
* What a shield or hiding keeps off is what has been coming by blows (`Mending.recent_blows`). Drowning was counted there too, so the longer it went without air
  the more those were worth, and the longer it stood to cast them.

## 2026-12-27: an unsteady hand is weighed, not foreseen (issues #433, #439)

The hand that draws adds an aiming error and wanders, more the lower its level, so a stroke may not be read as the spell meant: a misfire, or another spell. That clumsiness is meant. The score knows of it:

* **One source of the chance:** `data/ai/stroke_read.json`, looked up by `BrainReads`. `tools/measure_read.gd` works it out ahead: every spell's stroke, drawn with care and by 48 wandering hands at each level's wander, every way it can be pointed (halved down to 2 degrees where two ways differ), each read through `Caster.read`. A match reads nothing for it and rolls no dice. #433's reckoning from the `misread` spans is gone; `misread` still says whether the meant stroke is offered at all (`BrainHand.meant_attack`).
* Everything a blow does is multiplied by it, its stamina and time are not; the multiplied odds are what the rival is expected to be hit with (`BrainBelief.note_my_cast`). The same goes for a blow at a creature, for what it casts for itself, a turned shot and a carrying spell (those three are drawn with care, so their chance is all but always 1), and for what a page or a level of a striking spell is worth (`BrainWorth.spell_worth`).
* The aiming error is normal with the spread the hand draws with (`BrainSlips.aim_spread`), and the table is summed over it. A longer stroke wanders as a smaller wander would on the measured one ($Q takes no account of size).
* **Stale file:** the file carries a mark of the examples, every spell's drawn stroke, the levels' wanders and the reader's limits (`BrainReads.mark`); `tests/unit/test_brain_reads.gd` fails until the tool is run again.
* Not in it: the screen's shake, a bleeding hand, the slide of a view still moving (that is `stroke_drift.json`'s, drawn without wander for most spells), the follow-up blow a soaking or an oiling is counted for, and the strokes it draws to get about (drawn with care).

## Rules for changing it

1. A new source of information goes into the picture or the belief; then every score that depends on it uses it. Never add an `if` that acts on it by itself.
2. A figure is either from the game's data, estimated from recorded matches (`priors.json`), or learned in play. If none can be had, tell the owner; do not type one.
3. What a person's body limits (reaction, drawing, typing, aim wander, screen, memory) is not a decision and stays in `BrainLevel` and the hand and eyes (chapter 18).

## Getting about: what was added on the night of 2026-11-30

All of these are the game's own facts or its own models, not new settings.

* **A stroke drawn over a moving view** is planned with the shape it will really have: the planner bends the line by how far the view moves, asks the game's
  reader what it would take it for, and carries along where it then points. A turned shape (a bolt pointed down at something) is planned only at angles the
  reader accepts.
* **A stroke goes off** two physics steps after its drawing time: the planner reckons with them.
* **Water slows** whoever is in it (`Pond.peril_at`), so a leap planned from there is a slowed leap.
* **A remembered thing** harms within the area it was seen to have, with nothing added round it.
* **A flight or a ride is given up** only when it has come no nearer its end for as long as `BrainMoves.wait` allows, not for running past its estimate (the
  usual stuck detection in game movement). How long a move may stall has no recording yet (steps "fly stall", "ride stall"): until one is made it is the
  time the whole move was thought to take, by Luby's sequence. Coming nearer is told to one world pixel.
* **A kept way is set out on** only from where it can be walked onto; from farther off it is thought again.
* **A failed try**: one try at an errand is its seconds and the time between casts, and after n failures (n + 2) / 2 times as many tries are expected (the rule of succession's
  update of the chance a try was thought to have).
* **Exploring** leaves out a way whose harm is as much as it has left, and counts what a way would take from it (`ThreatModel.walk_harm`) as time, in choosing where to look next; waiting in thorns that harm only
  whoever moves is compared with the harm of walking the rest of the way.

## 2026-12-01: errands

* **Going looking** brings pages and rivals, each at the rate recorded matches found them (`page_rate`, `meet_rate`; owner, 2026-12-01: when there is nothing else
  to do they hunt rivals, and start well before the map is done). The page part needs ground never seen next to ground seen (frontier-based exploration ends with
  no frontier). Not built: knowing *where* rivals are likely to be (occupancy maps: Isla, [Third Eye Crime](https://ojs.aaai.org/index.php/AIIDE/article/download/12424/12283/15952), AIIDE 2013).
* **The harm of a walk** is taken off every errand on foot (a way that would take all it has is no way). A page reached on foot through harm is also weighed by
  its spells, priced once the way is thought out.
* **A fight it would have to travel to** is judged as it would be there: its attacks are not ruled out because the rival is off its screen now.
* **The route map** (`WorldNav`) charges every leap its stamina, however long, so flat ground is walked and not leapt (long leaps cost the same as walking before,
  and a way came out as points 9 columns apart, which made walking look short and harmless). Walks are measured along the way (`WorldNav.length`).

## Harm is a price, never a veto (owner, 2026-12-01)

A rule that forbids a move into harm is a hand-set rule. Leaping in, wading, going round, a spell's way and going elsewhere are options, each priced.
Harm takes **maximum** stamina and is counted point for point; a leap spends stamina, which comes back, and is priced by `StaminaValue`. They are never added as
the same thing. The route map takes a toll for harm it knows of (`BrainTravel._toll`); on meeting harm, going on is weighed against what stopping gives up
(`_cost_of_stopping`, `BrainGoals.worth_of_way`). The game's facts that remain: no leap out of what holds the feet, no way that takes all it has, no drop with
nowhere to stand at the bottom. Not yet in the sum: the next best errand when one is given up, and a spell's way as one of the things compared on the spot.

## 2026-12-01, overnight: more of the same sum

* **Meeting an unknown rival** is a trade: what its own spells would do at usual fighting distances, less the recorded harm a fighting wizard takes
  (`BrainGoals.unknown_trade`). A fight it would lose it need not take up, so a meeting is never worth less than nothing. With a weak book this is often nothing.
* **A first bite or a catching flame** (`peril_at`'s `after`) is counted whole on getting in, along a way (`ThreatModel.walk_harm`, `entry_at`, `BrainTravel._toll`).
* **Giving up a way** loses what it is for, less what the next best errand would bring in the same time (`lost_by_giving_up`). Comparing rates this way is the
  marginal value theorem: Charnov 1976, https://doi.org/10.1016/0040-5809(76)90040-X
* **A way by spells not yet thought out** is weighed as costing nothing, then priced once thought: This is an assumption of ours: lazy search
  (Dellin and Srinivasa 2016, https://arxiv.org/abs/1603.03490) backs putting the costly working out off, not pricing it as free (audit M50).
* **Errands read only ways over seen ground.** With none, an errand is timed along the straight line with no harm and no leaps: the same optimism, and it does
  favour unknown ground over a known way round (audit M47).
* This replaces "Not yet in the sum: the next best errand" above. A spell's way is still not compared on the spot.

### Spells `brain_spells_check` gives the AI that it does not cast (for the owner's judgment)

The best score seen over a minute, in points of max stamina. Worth is what the cast was judged to bring; the score is worth less stamina and time.

| Spell | Worth | Score | Reading |
|---|---|---|---|
| Hemorrhage | 19.8 | -0.2 | costs 20 max stamina |
| Scythe | 29.5 | -0.5 | costs max stamina |
| Immortal Snail | 35.5 | -84.5 | costs 120 max stamina |
| Firewall | 1.5 | -0.1 | little judged harm |
| Blizzard | 0.5 | -0.8 | little judged harm |
| Water Jet | 0.6 | -0.7 | does no harm |
| Tide Surf | 0.03 | -1.4 | little judged harm |
| Supernova | 0.2 | -1.1 | judged almost sure to miss: worth a second look |
| Hailstorm | 1.8 | -3.4 | |
| Mudslide | 4.9 | -2.5 | |
| Black Hole | 2.7 | -10.5 | |
| Adrenaline | 7.0 | -9.7 | |
| Leech | 11.7 | -12.3 | |
| Fight or Flight | 0.6 | -20.6 | |
| Earthquake | 0 | not offered | no walls and no harm to a standing rival |
| Sinkhole | 0 | not offered | does no harm; its shape could not be drawn there either |
| Mirage | | not offered | not looked into |
| Vacuum | 1.6 | +1.0 | began a cast once; the check still failed: not looked into |
| Featherfall | 22.2 | +20.3 | every 0.5 s stroke begun in the fall would be dragged unreadable |
| Hunter's Mark | | | the rival left the world after 5 s: the check's scene, not looked into |

## 2026-12-01, later

* **The two free pricings (M35, M47):** told to the owner with the other choice (charge what routes typically cost); their answer: "sure i guess that's fine? idk what other options there are".
* **A spell that strikes its target outright** (`strikes.by == "target"`) is judged by how often recorded engaged casts of such spells drew blood
  (`priors.json` `on_target`, 0.78; `tools/estimate_priors.py`), not by a fit made for things that fly. Hemorrhage is cast now; the table above predates this.
* **Recorded movement timings (24 AI matches).** Two things found by the movement drills:
  - One success rate for every jump (0.86) made the AI retry a long leap over fish until it died. Leaps are now recorded with their size and fitted by logistic
    regression on columns across and rows up (`estimate_moves.fit_jumps`, `BrainMoves.success`).
  - No table of hold-ups is written. Kaplan-Meier with the abandoned ones censored said about 100 s more after half a second; competing risks (Putter, Fiocco and
    Geskus 2007, https://doi.org/10.1002/sim.2712) also broke the chase drills. What is left depends on what the AI chose to leave, so `held_left` keeps its
    stand-in (as long again as it has lasted). OPEN.
* **A fallen jump is remembered** (both movement planners): after n falls and no landing, n + 2 tries are expected, each as long as those that fell
  (`BrainTravel.leap_again`, the rule already used for crossings). Before this a wizard on a mountain slope repeated one short jump for 35 s.
* **Recorded timings are still not installed:** even with the above, the drills have 8 failures and 1 with no verdict against 3. So `data/ai/moves.json` does not
  exist and `tools/ai_rules_check.py`/`rules_check.py` says so. OPEN.
* **Against the old brain:** 60 duels, the new one won 58% (+0.17 places +- 0.14, undecided).
* **Matches of four against the old brain** (28 games): the new one won 71% (+0.29 places +- 0.33, undecided), and took 288 damage a game to 181. Much of the
  extra was its own burning: Cauterize cast 61 times to the old brain's 2. Its worth capped the heal-less-burn at what was missing, instead of capping the heal and
  then taking off the burn (`SpellFacts.net_heal` now does that). Fixed after those matches; not yet played again.
* **Speed** (60 s of eight wizards, no window): 62 s, the old brain 41 s. Not tried in a real window.

## 2026-12-01: speed, a third recording, matches again

* Speed, built: `BrainExplore.toward_known` is one search over seen ground (`AStar2D` neighbor filter, partial path); what is asked about a place is kept
  for the frame (`BrainNotice.worked`, `perils_at`, `bearing_on`). Four 45 s matches of eight, headless, wall seconds: 45/42/127/46 before, 43/39/95/39
  after, 33/31/48/33 with the old brain. The memo left every record of a 60 s match the same.
* Still stalls up to 3 s: `MovePlan._read_dragged` runs the full recognizer for hundreds of Shadow Step strokes in one queued step. Reading one a frame was
  tried and taken out (a plan then took 13 s and the loft drill failed). Open for the owner: work the answers out ahead, read on all cores, or GDExtension.
* Drills 57/60. Third recording (23 of 24 matches): the drills with its figures fail 10, so `data/ai/moves.json` is still not installed.
* Against the old brain, both undecided: duels 33 of 60 won; 2 against 2, 22 of 28 won (+0.71 places, +-0.30), but 50% more damage taken (25642 to 17078),
  5000 of the 8564 extra from burning. Why it burns more is not yet traced.

## 2026-12-01 midday: the stall, and the burning

* The burning is mostly price paid: per wizard per 2 against 2 match the new brain took 458 and healed 321 (net 137), the old 305 and 70 (net 235);
  2560 of its 8129 burn damage follows Cauterize. Max stamina spent on casting is not in those figures.
* `BrainGoals._kit_blow` is remembered by the spells held (every logged record the same).
* Four 45 s matches of eight, wall seconds: 43/33/59/39 (old brain 33/32/48/33; before the speed work 45/42/127/46). Worst pause in match 8103: 0.17 s.
* `behind_wall_check` failed ("got over a wall") before the speed work too. Two causes, both fixed:
  1. The wizard turns itself into a golem (it cannot cast) and then drew its Shadow Step: the pen refused every stroke. `MoveDo._settle` now waits while
     `silenced()` is true (a daze, a golem, a bear), and gives the way up if a ring of silence it knows of covers it (`Silence.mutes`); `MovePlan._come`
     leaves out a cast made from inside a known ring; `_no_way` remembers how many rings there were when it was written.
  2. A leg that ends in the air (`Leg.hangs`) left `MoveDo.committed()` false for the frames before the next leg began, so the ordinary choice of a place
     held the feet (it stood still and fell straight down, about 2 s). `MoveDo._hanging_on()` now counts that as in the middle of the way.
* Speed, route searches: `BrainTravel._toll` splits into `_harm_of` (what the world takes on that step, remembered in `notice.worked()` for as long as its answers
  stand) and the part that depends on the wizard's pace and stamina. `BrainThreat.entry_at` is remembered the same way. On match 8103 the searches fell from
  9.1 s to 7.1 s of the profile; the wall seconds did not move (43/34/59/38). What is left is thin: no single part above 15 s of 54.
* After these: quick checks 6 failed of 95 (brain_spells x4, test_gestures, room_sense), unit tests 108 pass, drills 56/60 (loft: Shadow Step now fails: its second
  plan is made with a lower value for a second of its way, 2.1 against 3.9, and draws its stroke while falling fast, so the Step goes off late; the first try
  fails the same way in both versions).
* Against the old brain after these changes: duels 55% of 60 games (+0.10 places +-0.12, undecided); 2 against 2, 79% of 28 (+0.61 places +-0.27, undecided, leaning better). Not recorded again.

### Looking and deciding at a person's rate (2026-12-01)
- `WizardBrain.think` now looks and decides every `THINK_EVERY` (6) physics frames, 100 ms, each wizard on its own frame (time slicing); the feet (`_think_quickly`) run every frame, and so does the planner's thinking (`go.tick_thought`, a fixed small amount a frame, so no frame has much of it). Reaction time stays a separate delay applied to what the brain is shown (`BrainPicture`).
- Every second frame gave the same drills as every frame (56 of 60). Every sixth frame passes 58 of 60 only when the drill set-up also marks a page as noticed (`brain.notice.mark`); without that line 19 of 60 pass, because a page placed by the drill is never noticed. That line is NOT in the drill set-up yet: it waits for the owner's OK.
- `limits_check` asks the brain 2 to 3 frames after a change; at a 100 ms rate the brain has not yet looked, so two of its lines fail ("it thinks them where it last saw them", "a spell whose page was just read is not drawn at once"). The game is right in play (it only casts from its own thinking); the checks need to wait a thinking period. Also waits for OK.
- Time per frame of all brains on four 45 s matches: mean 14.0 ms before this work, 3.8 to 8.5 ms now; worst frame 145 ms to 96 to 176 ms.

**Drawing it on the run (same day).** A spell needs a row in `data/ai/stroke_drift.json`, or the hand thinks it can be drawn mid-jump. Without one, the AI's `^` was stretched into other shapes (0 Slams in a lab scene); with it, 70 of 72 strokes made a Slam. The table comes from `ai_tools/measure_drift.gd`; the whole of it was measured again for #111, which added eight missing rows. Slam's `strikes` also carry `sight` and `hits_caster`. None of this was measured in whole matches. A flick drawn leftward does not stand what one drawn rightward does (#129: Frostbolt 480 px of slide one way and about 56 the other), so its row holds both, and the hand and the planner read the one for the way the stroke runs (`BrainStrokes.drift_row`).
