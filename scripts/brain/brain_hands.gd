class_name HandOptions
extends RefCounted

## Everything the hands could do now, each scored the same way, and the best done:
## score = what it does (points) - the price of its stamina - the time it takes (at what a second is
## worth) - what standing still for it costs
## Attacks on every rival and creature it knows of, every spell for itself, every chant it can say,
## a punch, a bear's or a golem's blow, a shot turned back or
## slipped away from, and doing nothing (0). There is no order among them and no rule for any: see
## docs/handoff/25_ai_decisions.md.

var brain: WizardBrain
var wizard: Wizard
var scores := {}        # name -> score, as last weighed (what the drills and the recorder read)
var chose := ""         # the last spell or chant begun
var _stroke_cache := {} # [name, way, errand] -> cached _stroke_cost for one weigh() pass


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Weighs everything and does the best. True when it has begun something.
func choose() -> bool:
	var options := weigh()
	var best := {}
	var best_score := 0.0
	for option: Dictionary in options:
		if option["score"] > best_score:
			best = option
			best_score = option["score"]
	brain.recharging = best.is_empty() and options.any(func(o: Dictionary) -> bool:
		return o.get("worth", 0.0) > 0.0)
	var foe: Dictionary = best.get("foe", {})
	MatchRecorder.decision(wizard, best.get("name", ""), scores,
		absf((foe["center"] as Vector2).x - wizard.global_position.x) if not foe.is_empty() else 0.0,
		not foe.is_empty() and foe["seen"])
	if best.is_empty():
		return false
	return _do(best)


## Every option with its score.
func weigh() -> Array[Dictionary]:
	brain.threat.refresh()
	var out: Array[Dictionary] = []
	scores = {}
	_stroke_cache.clear()
	if WizardShow.shifted(wizard):
		_shape_blows(out)
		return out
	var ready := []
	for name: String in SpellData.that_strike():
		if brain.ready_to_cast(name):
			ready.append(name)
	_attacks(out, ready)
	_note_rate(out)
	_creatures(out, ready)
	_for_itself(out)
	_defences(out)
	_chants(out)
	_punch(out)
	_note_what_casting_ends(out)
	_note_chances(out)
	if not brain.picture.foes.is_empty():
		brain.goals.sample_casting()
	return out


## What a stroke begun now costs besides its stamina: the seconds it must give it, what standing
## still for it costs when the screen would drag a stroke drawn on the move, and under water, where
## it takes no swimming stroke meanwhile, the breath. INF when no stop would let it be drawn. `way`
## is the way the stroke would run.
func _stroke_cost(spell_name: String, way: Vector2, on_errand := false) -> float:
	var key := [spell_name, roundi(way.angle() / BrainShapes.AIM_STEP), way.x < 0.0, on_errand]
	if _stroke_cache.has(key):
		return _stroke_cache[key]
	var draw := brain.draw_time(spell_name)
	var dragged := not brain.hand.drag_ok(spell_name, draw, way)
	var stopped := draw + (brain.hand.wait_for(spell_name, draw, way) if dragged else 0.0)
	var cost := INF
	if stopped != INF:
		# (the seconds are lost to its errand, unless the stroke is the errand: a blow at a rival it
		# set out to fight)
		cost = 0.0 if on_errand and brain.goal == "foe" else brain.goals.rate * draw
		cost += _standing_cost(stopped) if dragged else 0.0
		cost += brain.breath.lost_by_stopping(stopped) if brain.places.stops_for(dragged) else 0.0
	_stroke_cache[key] = cost
	return cost


## What standing where it is for so long gives up, and lets come at it.
func _standing_cost(seconds: float) -> float:
	var exposed := maxf(brain.threat.rate_at(wizard.global_position, 0.0)
		- brain.threat.rate_at(wizard.global_position), 0.0)
	return (exposed * seconds
		+ brain.places.lost_by_standing() * minf(seconds * BrainPriors.num("cast_rate"), 1.0))


## What casting a spell costs it: its stamina, and the time of the stroke. At the level it is
## held, or at `level` when that is asked. This is what a spell is worth to it over many casts
## (BrainWorth), so where it happens to be and how much breath it has just now have no part in it.
func cost_of(spell_name: String, level := 0) -> float:
	return (_price(SpellData.spells[spell_name], 0.0, level)
		+ brain.goals.rate * brain.draw_time(spell_name))


## The price of paying for it now, at the level it is held, or at `level` when that is asked.
func _price(spell: Spell, dist: float, level := 0) -> float:
	if level < 1:  # the cost falls with the caster's level
		level = wizard.ledger.level(spell.spell_name)
	if spell.size_from == Spell.Size.STEP_LENGTH:  # it costs by how far it carries
		return price_at(spell, level, {"length": dist + AttackModel.HALF_BODY * 2.0})
	return price_at(spell, level)


## The price of a cast at a level: stamina by what it would have brought later; blood is the
## wizard's own strength, point for point.
func price_at(spell: Spell, level: int, info := {}) -> float:
	var cost := spell.cost_at(info, level)
	return cost if spell.pays_max() else brain.stamina_value.price(cost)


func _add(out: Array[Dictionary], option: Dictionary) -> void:
	out.append(option)
	var name: String = option["name"]
	if not scores.has(name) or option["score"] > scores[name]:
		scores[name] = option["score"]


## The harm a second its best attack can do, from the rival it can do the most to.
func _note_rate(out: Array[Dictionary]) -> void:
	var rate := 0.0
	for option: Dictionary in out:
		if option["kind"] == "attack":
			rate = maxf(rate, float(option["harm"]) * float(option["chance"]) * BrainPriors.num("cast_rate"))
	if rate > 0.0 or not brain.picture.foes.is_empty():
		brain.threat.my_rate = rate


## Every use of stamina there is just now is remembered as one of the chances it is kept for: blows
## at any rival, creatures, spells for itself, defences.
## For a blow it is the harm, which can be done again; a curse or a hold is not had twice over.
func _note_chances(out: Array[Dictionary]) -> void:
	var offer := []
	for option: Dictionary in out:
		var spell: Spell = SpellData.spells.get(option["name"])
		if spell == null or spell.pays_max():
			continue
		var later: float = float(option["worth"])
		if option["kind"] == "attack":
			later = float(option["harm"]) * float(option["chance"]) * brain.threat.worth_of(option["foe"])
		if later > 0.0:
			offer.append([spell.cost_at({}, wizard.ledger.level(spell.spell_name)), later])
	# getting somewhere is a use of stamina too: by its spells, by a leap
	offer.append_array(brain.uses.values())
	if not offer.is_empty():
		brain.stamina_value.note(offer)


func _attacks(out: Array[Dictionary], ready: Array) -> void:
	for foe: Dictionary in brain.picture.foes:
		var target: Wizard = foe["w"]
		if target.dead and wizard.eyes.sees_node(target):  # (a death is learned by seeing it)
			continue
		for name: String in ready:
			var by: String = SpellData.spells[name].strikes.get("by", "")
			if not foe["seen"] and by in ThreatModel.NEEDS_SIGHT:
				continue
			var meant := brain.hand.meant_attack(name, foe)
			if meant.is_empty():
				continue
			var draw := brain.draw_time(name)
			var found: Dictionary = brain.attack.value(name, foe, draw, ready)
			if found["value"] <= 0.0:
				continue
			# (all it does, it does only if its hand draws the spell it means)
			var spell: Spell = SpellData.spells[name]
			var comes_out := brain.hand.slips.chance_read(spell, meant,
				brain.hand.slips.aim_spread(spell))
			var worth: float = found["value"] * comes_out
			# (a bear and a golem reach farther past their middle: so much farther to get by them)
			var beyond := FormBody.wider(FormBody.shown(foe))
			var score := worth - _price(spell, float(foe["dist"]) + beyond) - _stroke_cost(name,
				(foe["center"] as Vector2) - BrainAim.start(brain, spell, foe["center"]), true)
			# it sets down past them: what lies there is part of the price
			if spell.strikes["by"] == "dash":
				var past: float = ((float(foe["dist"]) + AttackModel.HALF_BODY * 2.0 + beyond)
						* signf((foe["center"] as Vector2).x - wizard.global_position.x))
				score -= brain.threat.hazard_at(wizard.global_position + Vector2(past,
					0.0)) * AttackModel.reaction_median() * comes_out
			_add(out,
				{"kind": "attack", "name": name, "score": score, "worth": worth,
				"harm": minf(float(found["harm"]), float(foe["strength"])),
				"chance": float(found["chance"]) * comes_out,
				"foe": foe, "time": draw})


## A creature is struck for the harm it would otherwise go on doing, as far as this blow goes toward
## ending it.
func _creatures(out: Array[Dictionary], ready: Array) -> void:
	for mob: Dictionary in brain.picture.mobs:
		var threatens: float = brain.threat.mob_rate(mob,
			wizard.global_position) * BrainPriors.num("fight_seconds")
		if threatens <= 0.0:
			continue
		for name: String in ready:
			var spell: Spell = SpellData.spells[name]
			var does := spell.strikes_at(wizard.ledger.level(name))
			var harm: float = does.get("harm", 0.0)
			var burn := 0.0
			if ("burning" in spell.applies and Damage.kind_of(spell.school) == Damage.HEAT
					and not mob.get("wet", false)):
				burn = (float(Substances.BURN_DAMAGE) / Substances.BURN_GAP
						* Damage.burn_seconds_for(name))
			var states: Dictionary = does.get("states", {})
			var downs := 1.0 if states.has("unconscious") or states.has("frozen") else 0.0
			if harm <= 0.0 and burn <= 0.0 and downs <= 0.0:
				continue
			# (what cannot work there, or lies there already, is no option, as with a rival)
			var from := BrainAim.start(brain, spell, mob["center"])
			if (not brain.attack.possible(name, mob) or brain.attack.still_there(spell, mob)
					or not brain.danger.clear_line(from, mob["center"])):
				continue
			if not BrainStrokes.points_at(spell, from, mob["center"]):
				continue
			var blows := maxf(float(does.get("lasts", 0.0)) / float(does["every"]),
				1.0) if does.has("every") else 1.0
			var share := maxf(clampf((harm * blows + burn) / float(mob["hp"]), 0.0, 1.0), downs)
			var lands := float(BrainPriors.data()["hit"]["still"]["aim"])
			var worth: float = threatens * share * lands * _comes_out_at(spell, mob["center"])
			var score := (worth - _price(spell, mob["dist"])
					- _stroke_cost(name, (mob["center"] as Vector2) - from))
			_add(out,
				{"kind": "mob", "name": name, "score": score, "worth": worth, "mob": mob["mob"],
				"time": brain.draw_time(name)})


## The chance that the stroke at a creature is read as the spell (see `BrainSlips`): the hand has an
## error in the way it points only a cone there.
func _comes_out_at(spell: Spell, point: Vector2) -> float:
	var slips := brain.hand.slips
	return slips.chance_read(spell, brain.hand.strike_stroke(spell.spell_name, point, true),
		slips.aim_spread(spell) if spell.targeting == "cone" else 0.0)


## The same of a stroke drawn with care, as all but those at a rival or a creature are: no aiming
## error and no wander (see `_do`).
func _careful(spell: Spell, way: Vector2) -> float:
	return brain.hand.slips.chance(spell, way.angle(), 0.0, 0.0, true)


func _for_itself(out: Array[Dictionary]) -> void:
	var pool: Array = (SpellData.spells.keys() if wizard.ledger.everything
		else wizard.ledger.pages.keys())
	for name: String in pool:
		if not SpellData.spells.has(name):
			continue
		var spell: Spell = SpellData.spells[name]
		var slows_fall: bool = spell.effect_of("state").get("state", "") == "featherlight"
		if ((spell.helps.is_empty() and not spell.heals() and spell.covers != "shield" and not slows_fall)
				or not brain.ready_to_cast(name)):
			continue
		# (drawn with care, so only a shape its hand never gets right is worth less)
		var worth: float = (brain.self_model.spell_value(name)
				* _careful(spell, Vector2(wizard.facing, 0.0)))
		if worth <= 0.0:
			continue
		var score := worth - _price(spell, 0.0) - _stroke_cost(name, Vector2(wizard.facing, 0.0))
		_add(out,
			{"kind": "self", "name": name, "score": score, "worth": worth, "time": brain.draw_time(name)})


## Against what is on its way: blown back at whoever sent it, or slipped away from. (A shield is
## weighed with the spells for itself; a step or a leap with the feet.)
func _defences(out: Array[Dictionary]) -> void:
	if (brain.picture.shots.is_empty() and brain.picture.foes.is_empty()
			and brain.picture.strokes.is_empty() and brain.picture.stones.is_empty()):
		return
	var here: float = brain.threat.still_hit(wizard.global_position, 0.0)
	for name: String in SpellData.that_turn_shots():
		if not brain.ready_to_cast(name):
			continue
		var draw := brain.draw_time(name)
		for shot: Dictionary in brain.picture.shots:
			if shot["eta"] <= draw:
				continue
			# not taken, and sent back
			var worth: float = (float(shot["harm"])
					* (1.0 + float(BrainPriors.data()["hit"]["all"]["aim"]) * brain.threat.worth_now())
					* _careful(SpellData.spells[name], -(shot["dir"] as Vector2)))
			_add(out,
				{"kind": "turn", "name": name,
				"score": worth - _price(SpellData.spells[name], 0.0)
				- _stroke_cost(name, -(shot["dir"] as Vector2)), "worth": worth,
				"dir": shot["dir"], "time": draw})
	var here_rate: float = brain.threat.rate_at(wizard.global_position)
	var here_hazard: float = brain.threat.hazard_at(wizard.global_position)
	for name: String in SpellData.that_carry():
		if not brain.ready_to_cast(name):
			continue
		var far := Motion.number_level(name, "carry", "most", wizard.ledger.level(name))
		var draw := brain.draw_time(name)
		for side: float in [-1.0, 1.0]:
			var there: Vector2 = brain.ground.over_ground(side * far) + Vector2(0.0, 10.0)
			if there.y - wizard.global_position.y > brain.ground.jump_rise():
				continue
			var worth: float = ((here_rate - brain.threat.rate_at(there))
					/ BrainPriors.num("cast_rate") + here - brain.threat.still_hit(there, draw))
			worth += ((here_hazard - brain.threat.hazard_at(there))
					* AttackModel.reaction_median())
			worth *= _careful(SpellData.spells[name], Vector2(side * far, -12.0))
			_add(out,
				{"kind": "carry", "name": name,
				"score": worth - _price(SpellData.spells[name], far) - _stroke_cost(name, Vector2(side, 0.0)),
				"worth": worth,
				"side": side, "far": far, "time": draw})


## A chant is stood and typed: it cannot walk, leap or draw meanwhile.
func _chants(out: Array[Dictionary]) -> void:
	if (not wizard.is_on_floor() or wizard.lungs.holding() or wizard.lungs.submerged()
			or wizard.silenced() or brain.chant.is_typing() or brain.go.committed()):
		return
	var exposed: float = brain.threat.rate_at(wizard.global_position,
		0.0) + brain.threat.hazard_at(wizard.global_position)
	for id: String in RitualInput.RITUALS:
		if (not wizard.ledger.knows_chant(id) or wizard.ledger.is_settled(id)
				or brain.chant.said_failed.has(id)):
			continue
		var worth: float = brain.self_model.chant_value(id)
		if worth <= 0.0:
			continue
		var seconds := brain.chant.typing_time(id) + BrainChant.STOPPING
		# a blow while typing loses the words
		var broken := 1.0 - exp(-exposed / BrainPriors.num("harm_per_cast") * seconds)
		var score: float = worth * (1.0 - broken) - exposed * seconds - brain.goals.rate * seconds
		_add(out, {"kind": "chant", "name": id, "score": score, "worth": worth, "time": seconds})


## A cast lets go of a stand-in (see BrainHeld), so every cast is that much dearer while one is
## held.
func _note_what_casting_ends(out: Array[Dictionary]) -> void:
	var lost := BrainHeld.lost_by_casting(brain)
	if lost <= 0.0:
		return
	scores = {}
	for option: Dictionary in out:
		if option["kind"] in ["attack", "mob", "self", "turn", "carry"]:
			option["score"] -= lost
		var name: String = option["name"]
		scores[name] = maxf(option["score"], scores.get(name, -INF))


func _punch(out: Array[Dictionary]) -> void:
	if not wizard.punch.rested():
		return
	var held := BrainHeld.stand_in(wizard)
	if held != null:  # (its punch goes into what it holds, wherever it looks)
		var through := BrainHeld.punch_worth(brain, held)
		_add(out,
			{"kind": "punch", "name": "punch", "score": through, "worth": through, "time": 0.0})
		return
	for foe: Dictionary in brain.picture.foes:
		if foe["seen"] and _meets(foe, Punch.blow(wizard.look, WizardStance.turned(wizard))):
			var worth: float = Punch.DAMAGE * brain.threat.worth_of(foe)
			_add(out,
				{"kind": "punch", "name": "punch", "score": worth, "worth": worth, "foe": foe, "time": 0.0})


## A bear or a golem has no spells: only its blows.
func _shape_blows(out: Array[Dictionary]) -> void:
	var stone := wizard.golem.on
	for foe: Dictionary in brain.picture.foes:
		# (a blow lands in front: it has to be turned to its rival, which it does with a step)
		if not foe["seen"]:
			continue
		var w: float = brain.threat.worth_of(foe)
		if stone:
			# (a blow it has not got back yet is no option)
			if wizard.golem.slam_ready() and _meets(foe, GolemForm.blow("release", wizard.facing)):
				_add(out, {"kind": "slam", "name": "slam", "foe": foe, "time": 0.0,
					"score": GolemForm.SLAM_DAMAGE * w * _warned_blow(GolemForm.SLAM_DELAY)})
			if wizard.golem.smash_ready() and _meets(foe, GolemForm.blow("smash", wizard.facing)):
				_add(out, {"kind": "smash", "name": "smash", "foe": foe, "time": 0.0,
					"score": GolemForm.SMASH_DAMAGE * w * _warned_blow(GolemForm.SMASH_DELAY)})
		elif _meets(foe, WildShape.swing(wizard.facing)):
			_add(out,
				{"kind": "claw", "name": "claw", "score": WildShape.CLAW_DAMAGE * w, "foe": foe, "time": 0.0})


## Whether a blow struck now, the way its body is turned, meets a rival where the picture has them.
func _meets(foe: Dictionary, blow: Drawn) -> bool:
	return Fist.meets(wizard.get_world_2d(), wizard.global_position, WizardStance.turned(wizard),
		blow, SupposedWizard.wizard_at(foe["feet"], FormBody.shown(foe)), FormBody.of(wizard))


## The chance that a blow lands which shows itself this long before it does: it is on the mark, and
## a reaction takes longer than that.
static func _warned_blow(warning: float) -> float:
	var reaction: Dictionary = BrainPriors.data()["reaction"]
	return (float(BrainPriors.data()["hit"]["all"]["aim"])
			* BrainPriors.longer_than(warning, float(reaction["mu"]), float(reaction["sigma"])))


func _do(option: Dictionary) -> bool:
	var name: String = option["name"]
	match option["kind"]:
		"punch":
			wizard.pad.punch()
			return true
		"claw", "slam":
			wizard.pad.press(SpellData.LEFT)
			return true
		"smash":
			wizard.pad.press(SpellData.RIGHT)
			return true
		"chant":
			brain.chant.open(name)
			chose = name
			return brain.chant.is_typing()
	var spell: Spell = SpellData.spells[name]
	var draw: float = option["time"]
	var stroke: PackedVector2Array
	match option["kind"]:
		"attack":
			brain.opponent = option["foe"]["w"]
			stroke = brain.hand.attack_stroke(name)
		"mob":
			stroke = brain.hand.strike_stroke(name, (option["mob"] as Mob).center())
		"turn":
			var start: Vector2 = wizard.center() - (option["dir"] as Vector2) * 20.0
			stroke = BrainStrokes.line(start, start - (option["dir"] as Vector2) * BrainShapes.FLICK)
		"carry":
			var from := wizard.center()
			stroke = BrainStrokes.line(from,
				from + Vector2(float(option["side"]) * float(option["far"]), -12.0))
		"self":
			# what it does for itself is aimed at the one who could do it the most harm
			var worst := _most_dangerous()
			if not worst.is_empty():
				brain.opponent = worst["w"]
			stroke = brain.hand.stroke_for(name,
				1.0) if spell.covers == "shield" else brain.hand.tend_stroke(name,
				(worst["center"] - wizard.center()) if not worst.is_empty() else Vector2.ZERO)
			draw = maxf(draw, float(spell.helps_at(wizard.ledger.level(name)).get("draw", 0.0)))
	return brain.hand.begin_cast(name, stroke, draw, option["kind"] in ["attack", "mob"], option)


## The stroke of what it chose is begun (it may have had to stop first): it goes down as cast.
func begun(option: Dictionary) -> void:
	var name: String = option["name"]
	var spell: Spell = SpellData.spells[name]
	chose = name
	if spell.strikes.get("by", "") == "bait":
		brain.baits.laid(brain.clock)
	# (whoever it was for may be gone by the time it has stopped)
	if option["kind"] == "attack" and is_instance_valid(option["foe"]["w"]):
		brain.goals.progress.came_up_with((option["foe"]["w"] as Wizard).get_instance_id())
		var does: Dictionary = spell.strikes_at(wizard.ledger.level(spell.spell_name))
		var flies := (BrainAim.distance(brain, spell, option["foe"]) / float(does["speed"])
			if float(does.get("speed", 0.0)) > 0.0 else 0.0)
		brain.belief.note_my_cast(option["foe"]["w"], option.get("chance", 0.0),
			float(option["time"]) + float(does.get("after", 0.0)) + flies
			+ maxf(float(does.get("lasts", 0.0)), spell.span) + brain.reaction_time(), does["by"])


## The rival who could do it the most harm a second where it stands, or nothing with none known.
func _most_dangerous() -> Dictionary:
	var worst := {}
	var most := -1.0
	for foe: Dictionary in brain.picture.foes:
		var rate := brain.threat.rate_from(foe, wizard.global_position)
		if rate > most:
			most = rate
			worst = foe
	return worst
