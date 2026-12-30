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
other danger counts only if it has set eyes on it. A page, a bell, and a portal are known once seen. How long the world will last is known only once it
begins to shake, and only to one who has been through the shaking in an earlier world.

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

`rho` is what a second is worth (points): the points a second of the best errand `BrainGoals` has found. `price` comes from the stamina program. Spells, chants, places and errands are all scored in these points and the best of each is taken.

## The parts (all in `scripts/brain/`)

| File | Class | What it is |
|---|---|---|
| `brain_priors.gd` | `BrainPriors` | figures estimated from recorded matches (`data/ai/priors.json`, made by `tools/estimate_priors.py`) |
| `brain_belief.gd`, `creature_belief.gd` | `BrainBelief`, `CreatureBelief` | per rival / creature, from what was seen only: spells, how often, stamina, strength, how often they are hit |
| `brain_picture.gd` | `BrainPicture` | the shared store: self, rivals, creatures, shots, stones and strokes on their way, darkness. A new thing is taken in only after a reaction time |
| `brain_attack.gd` | `AttackModel` | what one cast does to one rival (from `Spell.strikes` and the laws) |
| `brain_throw.gd` | `ThrowPrice` | what being thrown costs, from where the body would land: one price for every reader (#414) |
| `brain_threat.gd` | `ThreatModel` | what comes at me: things in flight now, and what rivals are expected to cast, at any place and posture |
| `brain_self.gd` | `SelfModel` | what a spell or chant cast for oneself changes (from `Spell.helps`/`heal` and the chants' data) |
| `brain_worth.gd` | `BrainWorth` | values pages, levels, and familiar bonds from the current kit and scores |
| `brain_sacrifice.gd` | `BrainSacrifice` | weighs which spell to sacrifice when over the spellbook soft cap (#468) |
| `brain_slips.gd`, `brain_reads.gd` | `BrainSlips`, `BrainReads` | aiming error and chance a wandering stroke reads as the meant spell (`data/ai/stroke_read.json`, #433, #439) |
| `brain_aim.gd`, `brain_leads.gd` | `BrainAim`, `BrainLeads` | cast origin, travel/fall, and target leading (#427) |
| `brain_ground.gd`, `brain_trails.gd` | `BrainGround`, `BrainTrails` | nearby ground/cover and recent trails |
| `brain_stamina.gd` | `StaminaValue` | the value of stamina (value iteration) |
| `brain_hands.gd`, `brain_held.gd` | `HandOptions`, `BrainHeld` | every thing the hands can do now, each scored |
| `brain_places.gd` | `BrainPlaces` | every place the feet can make for nearby, each scored |
| `brain_goals.gd`, `brain_ways.gd`, `brain_baits.gd` | `BrainGoals`, `BrainWays`, `BrainBaits` | errands (pages, bells, portals, rivals, unseen ground), cached spell ways, and laid Mirage baits |
| `brain_breath.gd` | `BrainBreath` | breath under water: nearest air, travel time, and drowning cost |
| `brain_progress.gd`, `brain_moves.gd` | `BrainProgress`, `BrainMoves` | errand progress, stalled-step restarts, and move success rates |
| `move_do.gd`, `move_planner.gd`, `move_plan.gd`, `plan_budget.gd` | `MoveDo`, `MovePlanner`, `MovePlan`, `PlanBudget` | spell-assisted movement planning and shared per-tick planning budget |
| `wizard_brain.gd` | `WizardBrain` | sense, picture, choose, carry out (every `THINK_EVERY` = 6 physics ticks; feet and planner tick every frame) |
| `sky_brain.gd`, `sky_places.gd`, `sky_goals.gd` | `SkyBrain`, `SkyPlaces`, `SkyGoals` | the same, for the sky world, where places are anywhere in the air |

Carrying out: `BrainHand`, `BrainShapes`, `BrainStrokes` (strokes), `BrainChant` (typing), `BrainTravel`, `SlowTurn` (walking a way), `MoveDo` (ways made by spells), `BrainSight`/`Eyes` (seeing).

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

No wait or giving-up time is typed. `BrainMoves` holds the restart and hold-up formulas (using the universal Luby sequence, rule of succession, and Lindy residual life):

| Figure | Method |
|---|---|
| how long a step (cast, settle, mount, flight, ride, way out, undo, walk, stair) is waited on | [Luby, Sinclair, Zuckerman 1993](https://www.cs.utexas.edu/~diz/pubs/speedup.pdf) universal sequence 1, 1, 2, 1, 1, 2, 4 ... times expected step duration + reaction time |
| how often a kind of move comes off; the planner expects 1 / p tries | [rule of succession](https://en.wikipedia.org/wiki/Rule_of_succession) (even odds before evidence; failed jumps remembered via `BrainTravel.leap_again`) |
| how much longer a hold-up lasts | [Lindy](https://en.wikipedia.org/wiki/Lindy_effect) assumption (as long again as it has lasted) |

Each errand keeps the time it has lost (spent without getting nearer, by the seconds of its way still to go; when the way's end moves, what it is measured against moves as much) and what its failed tries are expected still to take. Both are added to what the errand takes, so a stuck errand's rate falls until another is worth more ([marginal value theorem](https://en.wikipedia.org/wiki/Marginal_value_theorem)). A change in the ground forgets it all.

How long a thing in the way takes to go once a spell has got to it is the thing's own figure (`goes_in`).

Stamina is kept for every use there is for it: what the hands could do, and a leap, a way by spells, or an errand by spells (`WizardBrain.uses`). A leap along a way it is already walking is not put to the price.

## Not inside the one score

Typed values that limit computing, not choices: `MoveDo.THOUGHT`, `OUT_EVERY`, `SUPPOSE`, `SUPPOSE_ROOM`, `AROUND`, `WAY_OUT`; `MovePlan.AIR_CASTS`, `FLY_MOST`,
`STEEPS`, `THROWS`, `RIDE_MOST`, `STATE_BITS`, `PERILS_MOST`, `NEAR_PERIL`, `SHORT_WALK`, `SHORTCUT_PLACES`, `GREED` (weighted A*), `UP_PACE`, `LEAN_EVERY`,
`LEAN_WITHIN`; `BrainPlaces.STEPS`, `PAST`; `BrainGoals.EVERY`;
`BrainExplore.SQUARE` and `RINGS`; `BrainNotice.AGAIN`; `SkyPlaces.WAYS` and `OUT`; the two degrees to which `MovePlan` tells dragged strokes apart (a stroke drawn over a moving view is judged by what the game's own reader makes of it,
and carries where it then points), `ThreatModel.GRAIN` (the tables of what each rival could do are made again, no sooner than the median reaction time, only when what they are made from changes: its own shield, states, veil, health, motion or attack rate, or a rival's distance, hold, health, stamina or what they are believed to hold and cast; distance, health and stamina told apart to 32; what stands between and overhead is looked at again at every look), `StaminaValue`'s `STEP`, `KEPT_OFFERS`, `SWEEPS` and `SETTLED` (no further sweep after one that moved nothing by more; not a bound on how far the values are from where they settle); `BrainGoals.next_point` (six steps).

Steering tolerances (slack for lining up a stroke, arriving at a tile, standing still): `MoveDo.STILL_FOR`, `ON_THE_SPOT`, `EDGE`, `AT_A_FACE`, `FULL_STROKE`,
`HOP_ON`, `LAID_FOR`, `SCREEN_EDGE`, `HIGHER_WHEN_SHORT`, `LEAST_LAID`, `VINE_SCALE`; `MovePlan.SETTLE`, `CLEAR`, `FOOT_AHEAD`, `AT_THE_TOP`, `STEP_UP`,
`SIGHT`, `LAID_AT_ONCE`, `RIDE_FROM`, `TILTS`, `WADE_LEAP`; `WizardRoute`'s own.

Other fixed choices still made:

* A body counts as moving above `BrainPriors.MOVING` (40 px a second): a typed line, the one the odds of a hit were measured with (`tools/measure_people.py`).
* An unknown hazard with no figure of its own counts as an average blow (from the recorded matches).
* A way by spells is looked for one place at a time.

## Everything a decision should weigh (owner, 2026-11-30; not optional, add to it)

Only what a person in its seat could know (`18_human_limits.md`): what it has seen, its own book, and the rules of the game. Never a rival's hidden book or stamina.

- **Rivals:** attacks seen from them (plus starting belief before any is seen), which spells they have shown or picked up, likely stamina (from casts and standing), how often they fall open (standing, mid-chant, silenced, holding breath), how they move (closing in, keeping off, recovering), how they dodge/answer shots, active shields/armor/haste/Adrenaline, range and cover, who last hurt whom, chants heard/seen.
- **Health & stakes:** own perceived strength vs rivals', near-death / finishing blows, max stamina, Second Chance, states on either body (wet, oiled, hexed, etc.), third parties (other wizards, giants, skeletons) visible nearby (NOT how many are left alive: `18_human_limits.md` limit 8).
- **World & hazards:** getting out of lava, volcanoes, closing walls, collapses (once seen/felt, NOT the clock), deep water/breath, snail, expiring portals; what already stands in the world (walls, fires, whirlwinds); shots and strokes in flight; the place (darkness, rain, deep water, open sky); safe places to stand and recover stamina.
- **Needs & economy:** reaching pages, bells, portals, higher ground, gaps; healing and washing off states; light in the dark; chants (zero stamina), blood spells (max stamina), Leech, bear/golem forms.

## Sources not yet in the picture

* Sounds from off screen. (A page seen being taken counts as one sighting of its spell, and an errand that cannot be done before a world gives way is worth nothing.)
* The chants `minimap`, `insight`, `rift` and `dowsing` are never said: the game gives an AI wizard nothing for them (`Rituals.said_by`). Nor is the Scrying Eye. `deep_breath` is said only to get through gas.
* Occupancy maps for where unseen rivals are likely to be (Isla, [Third Eye Crime](https://ojs.aaai.org/index.php/AIIDE/article/download/12424/12283/15952), AIIDE 2013).
* A rival's Shadow Cast shadow (where its copies come from) is not noticed or aimed around.

## Cover from a sentinel

Each cover is scored: the harm of the bolts it stops (from the sentinel's own figures) and what else casting it is worth, less its stamina and time. A portal that
closes out of sight is still there to it until it sees the place.

## Bounds on a gain

No option is worth more than there is to be had: an attack, at most all the strength the rival has left plus what they could do in a fight; added harm (a curse,
hurry), at most their strength; the value of stamina, at most all the rivals' strength. Stamina is kept for harm, which can be done again, not for a curse or a
hold, which is not had twice over.

## Slam and Shadow Cast (#110)

Slam is an attack read from its data like any other. Shadow Cast is one more gift in `SelfModel` (`helps.echoes`): the harm the brain already expects to do, again, for as long as the shadow would last
(`lasts`, or until `breaks_at` harm at the rate harm is coming). No new hand-set figure.

## What stopping to draw costs under water (#420)

A stroke the view would drag is drawn standing, and out of its depth nothing stands: it comes down from its last stroke and sinks. So:

* The hand waits only for a moment that will come (`BrainHand.wait_for`: the top of the stroke it is in, or the bed, by the game's own swimming figures and the
  measured drift table). Sinking with neither in reach, the spell is no option.
* Every option of the hand carries the breath the stop takes (`BrainBreath.lost_by_stopping`): the stop itself, the height lost in it, and the lungs it does not
  fill near the surface. It is nothing with breath to spare. The standing terms count the wait as well as the drawing.
* `HandOptions.cost_of` (what a spell is worth over many casts) is its stamina and the time of the stroke only: none of where it happens to be just now.
* `BrainPlaces.lost_by_standing` leaves breath out, so it is not counted twice.
* `BrainHand.STILL_STEP` and `BrainBreath.STEP` are how finely a stop is looked ahead (computing limits, not choices).
* What a shield or hiding keeps off is what has been coming by blows (`Mending.recent_blows`). Drowning is excluded from that count.

## Unsteady hand is weighed, not foreseen (#433, #439)

The hand that draws adds an aiming error and wanders, more the lower its level, so a stroke may not be read as the spell meant: a misfire, or another spell. That clumsiness is meant. The score knows of it:

* **One source of the chance:** `data/ai/stroke_read.json`, looked up by `BrainReads`. `tools/measure_read.gd` works it out ahead: every spell's stroke, drawn with care and by 48 wandering hands at each level's wander, every way it can be pointed (halved down to 2 degrees where two ways differ), each read through `Caster.read`. A match reads nothing for it and rolls no dice. `misread` still says whether the meant stroke is offered at all (`BrainHand.meant_attack`).
* Everything a blow does is multiplied by it, its stamina and time are not; the multiplied odds are what the rival is expected to be hit with (`BrainBelief.note_my_cast`). The same goes for a blow at a creature, for what it casts for itself, a turned shot and a carrying spell, and for what a page or a level of a striking spell is worth (`BrainWorth.spell_worth`).
* The aiming error is normal with the spread the hand draws with (`BrainSlips.aim_spread`), and the table is summed over it. A longer stroke wanders as a smaller wander would on the measured one (`$Q` takes no account of size).
* **Stale file:** the file carries a mark of the examples, every spell's drawn stroke, the levels' wanders and the reader's limits (`BrainReads.mark`); `tests/unit/test_brain_reads.gd` fails until the tool is run again.
* Not in it: the screen's shake, a bleeding hand, the slide of a view still moving (`stroke_drift.json`), the follow-up blow a soaking or oiling is counted for, and travel strokes (drawn with care).

## Rules for changing it

1. A new source of information goes into the picture or the belief; then every score that depends on it uses it. Never add an `if` that acts on it by itself.
2. A figure is either from the game's data, estimated from recorded matches (`priors.json`), or learned in play. If none can be had, tell the owner; do not type one.
3. What a person's body limits (reaction, drawing, typing, aim wander, screen, memory) is not a decision and stays in `BrainLevel` and the hand and eyes (`18_human_limits.md`).

## Key design invariants

- **Harm is a price, never a veto (owner, 2026-12-01):** no rule forbids a move into harm. Leaping in, wading, going round, a spell's way and going elsewhere are options, each priced. Harm takes max stamina (counted point for point); leaps spend regenerating stamina (priced by `StaminaValue`). `WorldNav` charges leaps their stamina; `BrainTravel._toll` tolls known harm; giving up an errand loses its worth less the next best errand's rate (`lost_by_giving_up`, marginal value theorem).
- **Dragged strokes & moving views:** the planner bends strokes by view motion and queries the real reader; a spell needs a row in `data/ai/stroke_drift.json` (`ai_tools/measure_drift.gd`, including `leftward` for directional flicks, #129), or the hand assumes it can draw mid-jump.
- **Errands & unknown ground:** going looking brings pages and rivals at recorded rates (`page_rate`, `meet_rate`); meeting an unknown rival is priced by `BrainGoals.unknown_trade` (never negative). Unthought spell ways and unseen-ground errands are priced lazily/optimistically (owner-approved) until thought out.
- **Time slicing:** `WizardBrain.think` runs every `THINK_EVERY` (6) physics ticks (100 ms), staggered across wizards; feet (`_think_quickly`) and budgeted planning (`go.tick_thought` / `PlanBudget`) tick every frame. Reaction time stays a separate delay in `BrainPicture`.
- **Direct-target spells** (`strikes.by == "target"`) use recorded hit odds (`priors.json` `on_target`), not projectile flight fits.
- **Silenced / airborne spell-ways:** `MoveDo._settle` waits while `silenced()` and drops ways from inside known Silence rings; airborne legs (`Leg.hangs`) stay committed via `MoveDo._hanging_on()`.
