class_name AttackModel
extends RefCounted

## What one cast of an attack does, worked out from what the spell is (`Spell.strikes`), the laws of
## the world and the state of the body it is aimed at. The same
## sums serve both ways: what its own cast does to a rival (here), and what a rival's would do to it
## (`ThreatModel`). Everything is in points of maximum stamina.
## Nothing here knows one spell from another, and no figure here weighs one thing against another:
## see docs/handoff/25_ai_decisions.md.

const HALF_BODY := 24.0
# ways that leave the caster, so that the stroke does not show where they will end
const OUT_OF_HAND := ["shot", "lob", "roll", "spray", "ray", "front", "around", "dash"]
# ways that are put down where they are drawn
const ON_THE_SPOT := ["ground", "target", "spot", "sky", "roof"]

var brain: WizardBrain
var wizard: Wizard
var _react_median := 0.0


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The middle of a person's answering times, from recorded matches.
static func reaction_median() -> float:
	return exp(float(BrainPriors.data()["reaction"]["mu"]))


## Seconds from when a body can first know of it to when it strikes.
static func warning(does: Dictionary, dist: float, draw: float) -> float:
	return warned_from(unflown(does, draw), flight_speed(does), dist)


## The part of `warning` that is the same from anywhere.
static func unflown(does: Dictionary, draw: float) -> float:
	return does.get("after",
		0.0) + draw * ((1.0 - BrainSight.READ_SHARE) if does["by"] in OUT_OF_HAND else 1.0)


## How fast it crosses the way to a body, which is warned of it that much longer; INF, which adds
## nothing, for what does not.
static func flight_speed(does: Dictionary) -> float:
	if does.has("speed") and does["by"] != "creature" and does["by"] != "body":
		return float(does["speed"])
	return INF


## `warning`, of its two parts.
static func warned_from(seconds: float, speed: float, dist: float) -> float:
	return seconds + dist / speed


## Half the width a body in a row of the picture takes, as these sums have it.
static func _half(body: Dictionary) -> float:
	return FormBody.half_of(body, HALF_BODY)


## The chance that it finds a body that has this much warning of it.
static func landing(does: Dictionary, warned: float, target: Dictionary) -> float:
	return landing_on(does, warned, target, doing(target), pace_about(target))


## What a body is at, as the recorded shares of casts that find one are told apart.
static func doing(target: Dictionary) -> String:
	return ("busy" if target["drawing"] or target["chanting"] or target["dazed"]
			else ("still" if (target["vel"] as Vector2).length() < BrainPriors.MOVING else "moving"))


## The pace a body steps out of the way at.
static func pace_about(target: Dictionary) -> float:
	return maxf(BrainPicture.pace_of(target), 1.0)


## `landing` for one who has already asked what the body is at and its pace (`doing`, `pace_about`):
## a sum over many spells asks them of one body once.
static func landing_on(does: Dictionary, warned: float, target: Dictionary, kind: String,
	pace: float) -> float:
	var by: String = does["by"]
	if by == "world" or by == "bait" or does.has("shares_cost"):
		return 1.0
	if target["held"] and warned <= float(target["held_for"]):
		return float(BrainPriors.data()["hit"]["still"]["aim"])
	if by == "target":  # put straight onto a body: the share recorded casts of such spells drew blood
		return BrainPriors.num("on_target")
	var clear: float = (float(does.get("half", HALF_BODY)) + _half(target)) / pace
	# what walks after them: it catches whoever is not quicker, and the quicker only while they stop
	if by == "creature" or by == "body":
		return clampf(float(does.get("speed", 0.0)) / pace, 0.0, 1.0)
	return BrainPriors.lands(kind, warned, clear)


## Seconds a body stays in a thing that goes on.
static func time_in(does: Dictionary, target: Dictionary) -> float:
	var lasts: float = does.get("lasts", 0.0)
	if does.get("kept_up", false):
		lasts = minf(lasts, 1.0 / BrainPriors.num("cast_rate"))  # it ends when its caster casts again
	if does.get("follows", false) or does.has("pull") or does["by"] in ["creature", "body"]:
		return lasts
	var pace := maxf(BrainPicture.pace_of(target), 1.0)
	var out: float = ((float(does.get("half", HALF_BODY)) + _half(target)) / pace
		+ reaction_median())
	# it strikes a footfall: one who cannot step is not struck, one standing is struck when they step
	# off
	if does.get("steps", false):
		if target["held"]:
			return 0.0
		return minf(lasts,
			float(does["every"]) if (target["vel"] as Vector2).length() < BrainPriors.MOVING else out)
	return minf(lasts, float(target["held_for"]) + out)


## The harm one cast does to a body it finds, with what the laws make of it for the state the
## body is in. `level` is the spell's level in the book that casts it: the brain's own casts pass
## their level, and a rival's spell is read at level 1 (the brain never reads a rival's book; 32b
## step 10).
static func harm_to(spell: Spell, target: Dictionary, dist: float, level := 1) -> float:
	var does := spell.strikes_at(level)
	var total: float = does.get("harm", 0.0)
	if total <= 0.0:
		return 0.0
	if does.has("drowns"):
		return _drowned(does, target)
	var kind := (Damage.LIGHTNING if "lightning" in spell.made_of
		else String(Damage.OF_SCHOOL.get(spell.school, "")))
	var blows := 1.0
	if does.has("every"):
		var moving := target
		if target["frozen"] and Damage.shatters(kind):  # the first blow breaks the ice
			moving = target.duplicate()
			moving.merge({"held": false, "held_for": 0.0, "frozen": false}, true)
		var time := time_in(does, moving)
		if time <= 0.0:
			return 0.0
		blows = maxf(time / float(does["every"]), 1.0)
	# as many pieces as a body at this distance is wide enough to catch
	if spell.pellets > 1 and spell.spread > 0.0:
		var arc := maxf(dist, 1.0) * spell.spread
		var wide := 2.0 * FormBody.half_of(target, SpellFacts.BODY * 0.5)
		blows *= clampf(wide / (arc / float(spell.pellets - 1)), 1.0, float(spell.pellets))
	var landed := maxf(blows - float(target["veil"]), 0.0)  # a veil turns the first of them away
	total *= landed
	if landed <= 0.0:
		return 0.0
	if kind == Damage.HEAT and not target["wet"]:
		total += _burn(target)
	return _under_the_laws(total, kind, target)


## The harm likely to come of taking a body's breath. It lasts `lasts` seconds, and one `kept_up`
## only until its caster casts again (casts come at a rate, so that wait is exponential, as time_in
## has its mean); the body loses nothing while it has air. So it is the expected time past the air,
## the integral from the one to the other of the chance it still holds, times the harm a second.
static func _drowned(does: Dictionary, target: Dictionary) -> float:
	if target["stone"]:  # stone does not breathe
		return 0.0
	var lasts: float = does["lasts"]
	var seconds := maxf(lasts - Lungs.BREATH, 0.0)
	if does.get("kept_up", false) and seconds > 0.0:
		var rate := BrainPriors.num("cast_rate")
		seconds = (exp(-rate * Lungs.BREATH) - exp(-rate * lasts)) / rate
	return minf(float(does["harm"]) / float(does["every"]) * seconds, float(target["strength"]))


## What the pool gives a body in it that the blow itself does not strike (`strikes` shock), with
## what the laws make of it. Whether it is in the water is the caller's to ask.
static func shock_to(spell: Spell, target: Dictionary, level := 1) -> float:
	var total: float = spell.strikes_at(level).get("shock", 0.0)
	if total <= 0.0 or float(target["veil"]) >= 1.0:
		return 0.0
	return _under_the_laws(total,
		Damage.LIGHTNING if "lightning" in spell.made_of else "", target)


## What the burn a flame sets adds: twice as long over oil; a burn already on them is not had twice.
static func _burn(target: Dictionary) -> float:
	var burn: float = (float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS
			* (Substances.OILED_BURN if target["oiled"] else 1.0))
	return maxf(burn - float(target["burn_left"]) * Substances.BURN_DAMAGE / Substances.BURN_GAP, 0.0)


## What the laws of the world make of this much harm of a kind on a body as it is.
static func _under_the_laws(harm: float, kind: String, target: Dictionary) -> float:
	var total := harm
	if kind == Damage.LIGHTNING:
		total *= Substances.SHOCK if target["wet"] else 1.0
	if Damage.shatters(kind) and target["frozen"]:
		total *= Damage.SHATTER
	if target["hexed"]:
		total *= Hex.BONUS
	if target["stone"]:
		total *= 0.5
	if target["bear"]:
		return 1.0  # a bear has one point: any blow turns it back
	return minf(total, float(target["strength"]))


## Seconds in which a body cannot get out of the way for what the spell does to how it moves: a pull
## drags at it for as long as it is in it, and out of a pit it has to fall and jump. `from` is how
## far the body stands from where the spell acts.
static func motion_lost(spell: Spell, target: Dictionary, from: float, level := 1) -> float:
	var does := spell.strikes_at(level)
	var lost := 0.0
	if does.has("pull"):
		# (even while held: what it walks once let go)
		lost += Motion.pace_lost(Motion.drawn_in(does["pull"], does["pull_reach"], from),
			target["pace"], time_in(does, target))
	if not spell.effect_of("pit").is_empty():
		var climb := Motion.pit_seconds(pit_depth(spell, level),
			float(ProjectSettings.get_setting("physics/2d/default_gravity")))
		# (deeper than a jump: it is down there for as long as the fight lasts)
		lost += climb if is_finite(climb) else BrainPriors.num("fight_seconds")
	return lost


## How deep a pit its own stroke digs on level ground: as far as the stroke goes below the ground it
## is laid on (see `BrainHand`), within the limits of the spell's level.
static func pit_depth(spell: Spell, level := 1) -> float:
	var pit := Spell.among(spell.parts_at(level), "pit")
	var shape := GestureTemplates.bounds(GestureTemplates.preview_points(spell.gesture))
	var below: float = ((spell.drawn.get("off", Vector2.ZERO) as Vector2).y
		+ shape.size.y * 0.5 * BrainShapes.drawn_size(spell))
	return clampf(below, float(pit["deep_least"]), float(pit["deep_most"]))


## What the states it puts on a body are worth to the caster, in the caster's reckoning: `theirs` is
## the harm a second that body could do the caster (kept from it
## while it cannot cast), `ours` the harm a second the caster could do it (more of which lands while
## it cannot get away), both already in the caster's points. What it does to how the body moves is
## counted with them (`motion_lost`); `from` is how far the body stands from where the spell acts,
## and when not said, where the AI lays it beside the one it casts at.
static func states_worth(spell: Spell, target: Dictionary, theirs: float, ours: float,
	level := 1, from := -1.0) -> float:
	var does := spell.strikes_at(level)
	var worth := 0.0
	var states: Dictionary = does.get("states", {})
	var misses := 1.0 - float(BrainPriors.data()["hit"]["all"]["aim"])
	for state: String in states:
		var seconds: float = states[state]
		# a state a place gives is had while they are in it, and a little after
		if does.has("lasts") and does["by"] in ["spot", "sky", "ground", "spray", "world"]:
			seconds = minf(float(does["lasts"]), time_in(does, target) + seconds)
		seconds = maxf(seconds - _already(target, state), 0.0)
		var row: Dictionary = BodyStates.TABLE.get(state, {})
		# while they are held already there is nothing more of theirs to take
		var fresh := maxf(seconds - float(target["held_for"]), 0.0)
		worth += fresh * float(row.get("cast_lost", 0.0)) * theirs
		worth += fresh * float(row.get("move_lost", 0.0)) * ours * misses
		# more harm of what there is left to do
		worth += minf(seconds * ours, float(target["strength"])) * (float(row.get("takes", 1.0)) - 1.0)
	var beside: float = (spell.drawn.get("off", Vector2.ZERO) as Vector2).length()
	worth += maxf(motion_lost(spell, target, beside if from < 0.0 else from, level)
		- float(target["held_for"]), 0.0) * ours * misses
	if (does.has("freezes_after")
			and (target["held"]
			or (target["vel"] as Vector2).length() < BrainPriors.MOVING) and not target["frozen"]):
		worth += maxf(float(does.get("lasts", 0.0)) - float(does["freezes_after"]),
			0.0) * float(BodyStates.TABLE["frozen"]["cast_lost"]) * theirs * (1.0 - misses)
	return worth


## Seconds of a state a body has on it already (as the picture has it: what shows, or was last
## seen).
static func _already(target: Dictionary, state: String) -> float:
	return float((target["left"] as Dictionary).get(state, 0.0))


## Whether it digs the ground away, as a Sinkhole does: that opens in the rock, where every other
## spell put on the ground lands on a bough too.
static func digs(spell: Spell) -> bool:
	return not spell.effect_of("pit").is_empty()


## Whether the spell can reach a rival or a creature (its row of the picture) from where the wizard
## stands, as things are.
func possible(spell_name: String, foe: Dictionary) -> bool:
	var spell: Spell = SpellData.spells[spell_name]
	var does := spell.strikes_at(wizard.ledger.level(spell_name))
	var by: String = does["by"]
	var target: Vector2 = foe["center"]
	var aimed := BrainAim.solve(brain, spell, target)
	var from: Vector2 = aimed["from"]
	var dist: float = foe["dist"] if spell.leaves == "body" else from.distance_to(target)
	# (with "holds" false it would not start where it was pointed from, pointed at them)
	if not aimed["holds"] or _kept_off(spell, does, foe, from, dist):
		return false
	var ok := false
	match by:
		"dash":
			var past := (dist + _half(foe) * 2.0) * signf(target.x - wizard.global_position.x)
			ok = (dist > _half(foe) and wizard.is_on_floor() and brain.ground.over_ground(past).y
					- wizard.global_position.y < brain.ground.jump_rise())
		"front":
			ok = dist < float(does.get("reach", does.get("half", 0.0)))
		"around":
			ok = dist < float(does["half"])
		"sky":
			ok = BrainGround.falls_on(does, brain.ground.overhead(target))
		"roof":
			ok = brain.ground.ceiling_over(target)
		"ground", "world", "roll":
			ok = foe["grounded"] and (not digs(spell) or brain.ground.on_rock(foe["feet"]))
		"body":
			ok = foe["grounded"] and not WizardShow.shifted(wizard)
		"creature":
			if float(does["harm"]) >= Wizard.MAX_STAMINA:  # a hunter that kills at a touch: one at a time
				ok = not brain.notice.known(&"snails").any(
					func(n: Sighting) -> bool: return n.facts.get("caster") == wizard)
			else:
				ok = foe["grounded"]
		"bait":
			ok = foe["grounded"]
		_:
			# a way of attack that is not named above can only be held back by what it costs
			return not (does.has("shares_cost") and Leech.held_by(wizard.get_tree(), wizard) != null)
	return ok


## Whether something keeps what flies or reaches from getting to them at all: they are not seen,
## behind a Barrier, over or under a level flight, behind rock, or past its reach.
func _kept_off(spell: Spell, does: Dictionary, foe: Dictionary, from: Vector2,
	dist: float) -> bool:
	var by: String = does["by"]
	var target: Vector2 = foe["center"]
	if not foe["seen"] and (by in ["shot", "spray", "ray", "front"] or does.get("sight", false)):
		return true
	if foe["shield"] and by in ["shot", "lob"]:
		return true  # nothing thrown gets through a Barrier
	# (what flies level flies at the height it starts at, and takes a body that line crosses)
	if (does.get("level", false) and absf(target.y - from.y)
			> FormBody.height(FormBody.shown(foe)) * 0.5 + float(does.get("half", 0.0))):
		return true
	# rock across the line from where it starts stops what flies straight
	if (spell.leaves != "body" and by in ThreatModel.NEEDS_SIGHT
			and not brain.danger.clear_line(from, target)):
		return true
	return does.has("reach") and dist > float(does["reach"])


## Whether what its last cast of this put down still lies where the rival or creature is, so that
## another would add nothing: looked for, not timed.
func still_there(spell: Spell, foe: Dictionary) -> bool:
	var does := spell.strikes_at(wizard.ledger.level(spell.spell_name))
	if float(does.get("lasts", 0.0)) <= 0.0 or not does["by"] in ON_THE_SPOT:
		return false
	var half := float(does.get("half", 0.0)) + _half(foe)
	var there: Vector2 = foe["center"]
	for thing: Variant in wizard.made.get(spell.spell_name, []):
		if (not is_instance_valid(thing) or not thing is Node2D
				or (thing as Node).is_queued_for_deletion()):
			continue
		# (where it lies, not where its node is: thorns keep theirs at the world's origin. What says how
		# wide it lies is under them as far as it reaches; a thing at one point, out to its half.)
		var box := Elements.harm_box(thing as Node2D)
		var nearest := there.clamp(box.position, box.end)
		if (absf(nearest.x - there.x) <= (_half(foe) if box.size.x > 0.0 else half)
				and wizard.eyes.on_screen(nearest)):
			return true
	return false


## What one cast of this at this rival is worth, in the wizard's own points: {"value", "chance",
## "harm"}. `draw` is how long its stroke takes.
## `threats` gives the rates both ways.
func value(spell_name: String, foe: Dictionary, draw: float, ready: Array) -> Dictionary:
	var none := {"value": 0.0, "chance": 0.0, "harm": 0.0}
	var spell: Spell = SpellData.spells[spell_name]
	if not possible(spell_name, foe) or still_there(spell, foe):
		return none
	var level := wizard.ledger.level(spell_name)
	var does := spell.strikes_at(level)
	var other: Wizard = foe["w"]
	var dist := BrainAim.distance(brain, spell, foe)
	var w: float = brain.threat.worth_of(foe)
	var theirs: float = brain.threat.rate_from(foe, wizard.global_position)
	var ours: float = brain.threat.my_rate * w
	var warned := warning(does, dist, draw)
	var chance := minf(landing(does, warned, foe) * brain.belief.hit_factor(other, does["by"]), 1.0)
	var harm := harm_to(spell, foe, dist, wizard.ledger.level(spell_name))
	if does["by"] == "creature":  # what it has raised already will take some of what they have left
		harm = minf(harm, maxf(float(foe["strength"]) - own_raised() * float(does["harm"]), 0.0))
	var total := harm * w + states_worth(spell, foe, theirs, ours, level)
	if harm >= float(foe["strength"]):  # it would end them: all they would have done is saved
		total += theirs * BrainPriors.num("fight_seconds")
	if does.has("shares_cost"):
		total += brain.stamina_value.price(float(does["shares_cost"]) * minf(wizard.stamina,
			Wizard.STAMINA_REGEN * minf(float(does["lasts"]), BrainPriors.num("fight_seconds"))))
	if does["by"] == "bait":
		# (it is needed only if none of those it has laid takes them in: even odds each, by the principle
		# of indifference, https://en.wikipedia.org/wiki/Principle_of_indifference)
		total += float(does["lasts"]) * ours * pow(0.5, brain.baits.standing(brain.clock))
	total += brain.throws.worth(ThrowPrice.does_of(spell, level), spell.made_of, foe, foe["feet"],
		wizard.global_position,
		brain.throws.on_rival(foe, wizard.global_position, ours, theirs, w))
	total *= chance
	total += _setup(spell_name, foe, ready, w)
	# no more than all they have to lose and all they could do
	total = minf(total, float(foe["strength"]) * w + theirs * BrainPriors.num("fight_seconds"))
	total += _pool(spell, foe, chance, level)
	total -= _self_harm(spell, foe, warned, theirs)
	return {"value": total, "chance": chance, "harm": harm}


## What the pool's shock adds when the one it is cast at is in water: on them when the blow
## itself misses, and on every other rival in that water.
func _pool(spell: Spell, foe: Dictionary, chance: float, level: int) -> float:
	if not spell.strikes_at(level).has("shock"):
		return 0.0
	var total := 0.0
	for other: Dictionary in brain.picture.foes:
		if not PondQueries.shared(wizard.get_tree(), foe, other):
			continue
		var share := 1.0 - chance if other["w"] == foe["w"] else 1.0
		total += (share * minf(shock_to(spell, other, level), float(other["strength"]))
			* brain.threat.worth_of(other))
	return total


## What a soaking or an oil slick adds to the best blow it holds that follows; water on a burning
## body puts the fire out, to its own loss.
func _setup(spell_name: String, foe: Dictionary, ready: Array, w: float) -> float:
	var own_level := wizard.ledger.level(spell_name)
	var states: Dictionary = SpellData.spells[spell_name].strikes_at(own_level).get("states", {})
	var best := 0.0
	for state: String in ["wet", "oiled"]:
		if not states.has(state) or foe[state] or (state == "oiled" and foe["wet"]):
			continue
		var then := foe.duplicate()
		then[state] = true
		# that the state is still on them when it next casts
		var odds := exp(-1.0 / (float(states[state]) * BrainPriors.num("cast_rate")))
		for follow: String in ready:
			if follow != spell_name and possible(follow, foe):
				var does: Dictionary = SpellData.spells[follow].strikes_at(wizard.ledger.level(follow))
				var level := wizard.ledger.level(follow)
				var far := BrainAim.distance(brain, SpellData.spells[follow], foe)
				var more := harm_to(SpellData.spells[follow], then,
					far, level) - harm_to(SpellData.spells[follow], foe, far, level)
				best = maxf(best,
					more * w * landing(does, warning(does, far, brain.draw_time(follow)), foe) * odds)
	if states.has("wet") and foe["burning"]:
		best -= float(foe["burn_left"]) * Substances.BURN_DAMAGE / Substances.BURN_GAP * w
	return best


## What it would do to its caster. It knows the stroke from the start, so it is caught only if it
## cannot walk clear in the warning there is.
func _self_harm(spell: Spell, foe: Dictionary, warned: float, theirs: float) -> float:
	var level := wizard.ledger.level(spell.spell_name)
	var does := spell.strikes_at(level)
	var cost := 0.0
	var mine: float = ((foe["center"] as Vector2).distance_to(wizard.center())
		if does["by"] in ON_THE_SPOT else 0.0)
	var caught := 0.0  # the chance the blow itself finds it
	if does.has("pull") and does.get("hits_caster", false):
		# a pull reaches far past the middle of the thing: its caster is dragged from wherever they are
		var off: Vector2 = spell.drawn.get("off", Vector2.ZERO)
		if spell.drawn.get("flip", false):
			off.x *= signf((foe["center"] as Vector2).x - wizard.center().x)
		var from := ((foe["center"] as Vector2) + off).distance_to(wizard.center())
		cost += states_worth(spell, brain.picture.me, theirs, theirs, level, from)
	elif (does.get("hits_caster", false) and mine < float(does["half"]) + _half(brain.picture.me)
			and (not digs(spell) or brain.ground.on_rock(wizard.global_position))):
		var me: Dictionary = brain.picture.me
		var clear := (float(does["half"]) + _half(me) - mine) / maxf(BrainPicture.pace_of(me), 1.0)
		caught = 1.0 if warned < clear else 0.0
		cost += (harm_to(spell, me, mine, level)
			+ states_worth(spell, me, theirs, theirs, level)) * caught
		if caught > 0.0:  # thrown too, from where it comes down
			cost += brain.threat.thrown_self(ThrowPrice.does_of(spell, level), spell.made_of, foe,
				foe["feet"], theirs) * caught
	# clear of the blow and in the water it comes down in, it has the shock instead
	if does.has("shock") and PondQueries.shared(wizard.get_tree(),
			{"feet": wizard.global_position, "center": wizard.center()}, foe):
		cost += shock_to(spell, brain.picture.me, level) * (1.0 - caught)
	if ("fire" in spell.made_of and wizard.is_oiled() and does["by"] in ON_THE_SPOT
			and mine < float(does.get("half", 0.0)) + _half(brain.picture.me)):
		cost += float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS
	return cost


## How many skeletons this wizard has raised that are still standing.
func own_raised() -> int:
	var count := 0
	for mob: Mob in brain.wizard.get_tree().get_nodes_in_group("mobs"):
		if mob.master == brain.wizard and not mob.is_dead():
			count += 1
	return count
