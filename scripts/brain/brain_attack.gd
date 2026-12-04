class_name AttackModel
extends RefCounted

## What one cast of an attack does, worked out from what the spell is (`Spell.strikes`), the laws of the world and the state of the body it is aimed at. The same
## sums serve both ways: what its own cast does to a rival (here), and what a rival's would do to it (`ThreatModel`). Everything is in points of maximum stamina.
## Nothing here knows one spell from another, and no figure here weighs one thing against another: see docs/handoff/25_ai_decisions.md.

const HALF_BODY := 24.0
const OUT_OF_HAND := ["shot", "lob", "roll", "spray", "ray", "front", "around", "dash"]  # ways that leave the caster, so that the stroke does not show where they will end
const ON_THE_SPOT := ["ground", "target", "spot", "sky", "roof"]  # ways that are put down where they are drawn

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
	var seconds: float = does.get("after", 0.0) + draw * ((1.0 - BrainSight.READ_SHARE) if does["by"] in OUT_OF_HAND else 1.0)
	if does.has("speed") and does["by"] != "creature" and does["by"] != "body":
		seconds += dist / float(does["speed"])
	return seconds


## The chance that it finds a body that has this much warning of it.
static func landing(does: Dictionary, warned: float, target: Dictionary) -> float:
	var by: String = does["by"]
	if by == "world" or by == "bait" or does.has("shares_cost"):
		return 1.0
	var kind := "busy" if target["drawing"] or target["chanting"] or target["dazed"] else ("still" if (target["vel"] as Vector2).length() < BrainPriors.MOVING else "moving")
	if target["held"] and warned <= float(target["held_for"]):
		return float(BrainPriors.data()["hit"]["still"]["aim"])
	if by == "target":  # put straight onto a body: the share recorded casts of such spells drew blood
		return BrainPriors.num("on_target")
	var pace := maxf(BrainPicture.pace_of(target), 1.0)
	var clear: float = (float(does.get("half", HALF_BODY)) + HALF_BODY) / pace
	if by == "creature" or by == "body":  # what walks after them: it catches whoever is not quicker, and the quicker only while they stop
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
	var out: float = (float(does.get("half", HALF_BODY)) + HALF_BODY) / pace + reaction_median()
	if does.get("steps", false):  # it strikes a footfall: one who cannot step is not struck, one standing is struck when they step off
		if target["held"]:
			return 0.0
		return minf(lasts, float(does["every"]) if (target["vel"] as Vector2).length() < BrainPriors.MOVING else out)
	return minf(lasts, float(target["held_for"]) + out)


## The harm one cast does to a body it finds, with what the laws make of it for the state the body is in.
static func harm_to(spell: Spell, target: Dictionary, dist: float) -> float:
	var does := spell.strikes
	var total: float = does.get("harm", 0.0)
	if total <= 0.0:
		return 0.0
	var kind := Damage.LIGHTNING if "lightning" in spell.made_of else String(Damage.OF_SCHOOL.get(spell.school, ""))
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
	if spell.pellets > 1 and spell.spread > 0.0:  # as many pieces as a body at this distance is wide enough to catch
		var arc := maxf(dist, 1.0) * spell.spread
		blows *= clampf(SpellFacts.BODY / (arc / float(spell.pellets - 1)), 1.0, float(spell.pellets))
	var landed := maxf(blows - float(target["veil"]), 0.0)  # a veil turns the first of them away
	total *= landed
	if landed <= 0.0:
		return 0.0
	if kind == Damage.LIGHTNING:
		total *= Substances.SHOCK if target["wet"] else 1.0
		total += SparkStrike.SHOCK if target["submerged"] else 0.0
	if Damage.shatters(kind) and target["frozen"]:
		total *= Damage.SHATTER
	if kind == Damage.HEAT and not target["wet"]:  # it sets them alight, twice as long over oil; a burn already on them is not had twice
		var burn: float = float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS * (Substances.OILED_BURN if target["oiled"] else 1.0)
		total += maxf(burn - float(target["burn_left"]) * Substances.BURN_DAMAGE / Substances.BURN_GAP, 0.0)
	if target["hexed"]:
		total *= Hex.BONUS
	if target["stone"]:
		total *= 0.5
	if target["bear"]:
		return 1.0  # a bear has one point: any blow turns it back
	return minf(total, float(target["strength"]))


## What the states it puts on a body are worth to the caster, in the caster's reckoning: `theirs` is the harm a second that body could do the caster (kept from it
## while it cannot cast), `ours` the harm a second the caster could do it (more of which lands while it cannot get away), both already in the caster's points.
static func states_worth(spell: Spell, target: Dictionary, theirs: float, ours: float) -> float:
	var does := spell.strikes
	var worth := 0.0
	var states: Dictionary = does.get("states", {})
	var misses := 1.0 - float(BrainPriors.data()["hit"]["all"]["aim"])
	for state: String in states:
		var seconds: float = states[state]
		if does.has("lasts") and does["by"] in ["spot", "sky", "ground", "spray", "world"]:  # a state a place gives is had while they are in it, and a little after
			seconds = minf(float(does["lasts"]), time_in(does, target) + seconds)
		seconds = maxf(seconds - _already(target, state), 0.0)
		var row: Dictionary = BodyStates.TABLE.get(state, {})
		var fresh := maxf(seconds - float(target["held_for"]), 0.0)  # while they are held already there is nothing more of theirs to take
		worth += fresh * float(row.get("cast_lost", 0.0)) * theirs
		worth += fresh * float(row.get("move_lost", 0.0)) * ours * misses
		worth += minf(seconds * ours, float(target["strength"])) * (float(row.get("takes", 1.0)) - 1.0)  # more harm of what there is left to do
	if does.has("freezes_after") and (target["held"] or (target["vel"] as Vector2).length() < BrainPriors.MOVING) and not target["frozen"]:
		worth += maxf(float(does.get("lasts", 0.0)) - float(does["freezes_after"]), 0.0) * float(BodyStates.TABLE["frozen"]["cast_lost"]) * theirs * (1.0 - misses)
	return worth


## Seconds of a state a body has on it already (as the picture has it: what shows, or was last seen).
static func _already(target: Dictionary, state: String) -> float:
	return float((target["left"] as Dictionary).get(state, 0.0))


## Whether the spell can reach a rival from where the wizard stands, as things are.
func possible(spell_name: String, foe: Dictionary) -> bool:
	var spell: Spell = SpellData.SPELLS[spell_name]
	var does := spell.strikes
	var by: String = does["by"]
	var dist: float = foe["dist"]
	var target: Vector2 = foe["center"]
	if not foe["seen"] and (by in ["shot", "spray", "ray", "front"] or does.get("sight", false)):
		return false
	if foe["shield"] and by in ["shot", "lob"]:
		return false  # nothing thrown gets through a Barrier
	if does.get("level", false) and absf(target.y - wizard.center().y) > (wizard.global_position.y - wizard.center().y) + float(does.get("half", 0.0)):
		return false
	if does.has("reach") and dist > float(does["reach"]):
		return false
	match by:
		"dash":
			var past := (dist + HALF_BODY * 2.0) * signf(target.x - wizard.global_position.x)
			return dist > HALF_BODY and wizard.is_on_floor() and brain.ground.over_ground(past).y - wizard.global_position.y < brain.ground.jump_rise()
		"front":
			return dist < float(does.get("reach", does.get("half", 0.0)))
		"around":
			return dist < float(does["half"])
		"sky":
			return not brain.ground.covered_at(target)
		"roof":
			return brain.ground.ceiling_over(target)
		"ground", "world", "roll":
			return foe["grounded"]
		"body":
			return foe["grounded"] and not wizard.shifted()
		"creature":
			if float(does["harm"]) >= Wizard.MAX_STAMINA:  # a hunter that kills at a touch: one at a time
				return not brain.notice.known(&"snails").any(func(n: Node) -> bool: return n.caster == wizard)
			return foe["grounded"]
		"bait":
			return foe["grounded"]
	return not (does.has("shares_cost") and Leech.held_by(wizard.get_tree(), wizard) != null)


## Whether what its last cast of this put down still lies where the rival is, so that another would add nothing: looked for, not timed.
func still_there(spell: Spell, foe: Dictionary) -> bool:
	if float(spell.strikes.get("lasts", 0.0)) <= 0.0 or not spell.strikes["by"] in ON_THE_SPOT:
		return false
	var half := float(spell.strikes.get("half", 0.0)) + HALF_BODY
	for thing: Variant in wizard.made.get(spell.spell_name, []):
		if is_instance_valid(thing) and thing is Node2D and not (thing as Node).is_queued_for_deletion() and absf((thing as Node2D).global_position.x - (foe["center"] as Vector2).x) <= half and wizard.eyes.on_screen((thing as Node2D).global_position):
			return true
	return false


## What one cast of this at this rival is worth, in the wizard's own points: {"value", "chance", "harm"}. `draw` is how long its stroke takes.
## `threats` gives the rates both ways.
func value(spell_name: String, foe: Dictionary, draw: float, ready: Array) -> Dictionary:
	var none := {"value": 0.0, "chance": 0.0, "harm": 0.0}
	var spell: Spell = SpellData.SPELLS[spell_name]
	if not possible(spell_name, foe) or still_there(spell, foe):
		return none
	var does := spell.strikes
	var other: Wizard = foe["w"]
	var dist: float = foe["dist"]
	var w: float = brain.threat.worth_of(foe)
	var theirs: float = brain.threat.rate_from(foe, wizard.global_position)
	var ours: float = brain.threat.my_rate * w
	var warned := warning(does, dist, draw)
	var chance := minf(landing(does, warned, foe) * brain.belief.hit_factor(other, does["by"]), 1.0)
	var harm := harm_to(spell, foe, dist)
	if does["by"] == "creature":  # what it has raised already will take some of what they have left
		harm = minf(harm, maxf(float(foe["strength"]) - brain.own_raised() * float(does["harm"]), 0.0))
	var total := harm * w + states_worth(spell, foe, theirs, ours)
	if harm >= float(foe["strength"]):  # it would end them: all they would have done is saved
		total += theirs * BrainPriors.num("fight_seconds")
	if does.has("shares_cost"):
		total += brain.stamina_value.price(float(does["shares_cost"]) * minf(wizard.stamina, Wizard.STAMINA_REGEN * minf(float(does["lasts"]), BrainPriors.num("fight_seconds"))))
	if does["by"] == "bait":
		total += float(does["lasts"]) * ours * pow(0.5, brain.baits_standing())  # (it is needed only if none of those it has laid takes them in: even odds each, by the principle of indifference, https://en.wikipedia.org/wiki/Principle_of_indifference)
	total += _thrown(spell, foe, theirs, ours, w)
	total *= chance
	total += _setup(spell_name, foe, ready, w)
	total = minf(total, float(foe["strength"]) * w + theirs * BrainPriors.num("fight_seconds"))  # no more than all they have to lose and all they could do
	total -= _self_harm(spell, foe, warned, theirs)
	return {"value": total, "chance": chance, "harm": harm}


## What being thrown does: into lava; off their stroke or chant; into the air, where they cannot get away; nearer or farther, by what they could do from there.
func _thrown(spell: Spell, foe: Dictionary, theirs: float, ours: float, w: float) -> float:
	var does := spell.strikes
	var worth := 0.0
	var thrown: float = does.get("throw", 0.0)
	var way: String = does.get("way", "")
	var carry := maxf(thrown * thrown / (2.0 * Wizard.SHOVE_SHED), thrown * float(does.get("lasts", 0.0)))  # a shove dies away; a thing that lasts goes on shoving
	var side := signf((foe["center"] as Vector2).x - wizard.global_position.x)
	if thrown > 0.0 and (way == "away" or way == "toward"):
		if way == "away":
			if brain.ground.lava_beyond(foe["feet"], carry):
				worth += minf(float(Pond.LAVA_DAMAGE) * (1.0 + reaction_median() / Pond.TICK), float(foe["strength"])) * w
		var moved := carry if way == "away" else -minf(carry, float(foe["dist"]))
		var from: Vector2 = foe["feet"] + Vector2(side * moved, 0.0)
		worth += (theirs - brain.threat.rate_from(foe, wizard.global_position, from)) * (absf(moved) / Wizard.SPEED)  # what they cannot do while they walk back
	if way == "up":  # in the air they can only nudge themselves about until they come down
		worth += 2.0 * thrown / wizard.gravity * (1.0 - Wizard.AIR_STEER) * ours * (1.0 - float(BrainPriors.data()["hit"]["all"]["aim"]))
	if float(does.get("harm", 0.0)) >= WizardBrain.INTERRUPT_DAMAGE:  # a hit this big breaks a stroke or a chant
		if foe["drawing"]:
			worth += BrainPriors.num("harm_per_cast")
		if foe["chanting"]:
			var said := brain.belief.chant_of(foe["w"])  # what the words would have given them is kept from them too
			var gives: Dictionary = RitualInput.RITUALS[said].get("helps", {}) if said != "" else {}
			worth += theirs / maxf(brain.belief.cast_rate(foe["w"]), 0.01) + float(gives.get("heal", gives.get("gives_back", 0.0))) * w
	if "fire" in spell.made_of:  # fire takes what they stand on, or sets what stands round them alight
		if brain.ground.thicket_at(foe["center"]):
			worth += float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS * w
		if brain.ground.on_a_bridge(foe["w"]):
			worth += theirs * BrainPriors.num("fight_seconds") * (1.0 - float(BrainPriors.data()["hit"]["all"]["aim"]))  # in the water, where they swim and cannot fight well
	return worth


## What a soaking or an oil slick adds to the best blow it holds that follows; water on a burning body puts the fire out, to its own loss.
func _setup(spell_name: String, foe: Dictionary, ready: Array, w: float) -> float:
	var states: Dictionary = SpellData.SPELLS[spell_name].strikes.get("states", {})
	var best := 0.0
	for state: String in ["wet", "oiled"]:
		if not states.has(state) or foe[state] or (state == "oiled" and foe["wet"]):
			continue
		var then := foe.duplicate()
		then[state] = true
		var odds := exp(-1.0 / (float(states[state]) * BrainPriors.num("cast_rate")))  # that the state is still on them when it next casts
		for follow: String in ready:
			if follow != spell_name and possible(follow, foe):
				var does: Dictionary = SpellData.SPELLS[follow].strikes
				var more := harm_to(SpellData.SPELLS[follow], then, foe["dist"]) - harm_to(SpellData.SPELLS[follow], foe, foe["dist"])
				best = maxf(best, more * w * landing(does, warning(does, foe["dist"], brain.draw_time(follow)), foe) * odds)
	if states.has("wet") and foe["burning"]:
		best -= float(foe["burn_left"]) * Substances.BURN_DAMAGE / Substances.BURN_GAP * w
	return best


## What it would do to its caster. It knows the stroke from the start, so it is caught only if it cannot walk clear in the warning there is.
func _self_harm(spell: Spell, foe: Dictionary, warned: float, theirs: float) -> float:
	var does := spell.strikes
	var cost := 0.0
	var mine: float = (foe["center"] as Vector2).distance_to(wizard.center()) if does["by"] in ON_THE_SPOT else 0.0
	if does.get("hits_caster", false) and mine < float(does["half"]) + HALF_BODY:
		var me: Dictionary = brain.picture.me
		var clear := (float(does["half"]) + HALF_BODY - mine) / maxf(BrainPicture.pace_of(me), 1.0)
		var caught := 1.0 if warned < clear else 0.0
		cost += (harm_to(spell, me, mine) + states_worth(spell, me, theirs, theirs)) * caught
	if "fire" in spell.made_of and wizard.is_oiled() and does["by"] in ON_THE_SPOT and mine < float(does.get("half", 0.0)) + HALF_BODY:
		cost += float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS
	return cost
