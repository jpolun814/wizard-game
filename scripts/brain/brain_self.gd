class_name SelfModel
extends RefCounted

## What a spell or a chant cast for oneself is worth just now, in points of maximum stamina, worked
## out from what it does (`Spell.helps`, `heal`, `lasts`,
## `absorbs`, `blows`, `covers`; a chant's `helps` in `RitualInput.RITUALS`) and from the same
## threats and attacks every other choice is scored by. A protection
## is worth the harm it keeps off, a heal what it gives back before something ends it, a gift what
## it adds to what the wizard can do. Nothing here names a spell
## or a chant.

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The harm a second coming at it: what the model expects, or what has in fact been coming of late,
## whichever is more. A breath run out is not coming at it: no shield or hiding keeps that off.
func incoming() -> float:
	return maxf(brain.threat.rate_at(wizard.global_position),
		wizard.mending.recent_blows() / Mending.RECOVERY_WINDOW)


## How often a blow lands on it (a second).
func _hit_rate() -> float:
	return incoming() / brain.threat.mean_blow()


## The mean time, up to `seconds`, before a blow lands: how much of a thing that a blow ends is had.
func _unbroken(seconds: float) -> float:
	var rate := _hit_rate()
	return seconds if rate <= 0.0001 else (1.0 - exp(-rate * seconds)) / rate


func _horizon(seconds: float) -> float:
	return minf(seconds, BrainPriors.num("fight_seconds"))


## What casting it is worth, at the level it is held at, or at `level` when that is asked.
func spell_value(spell_name: String, level := 0) -> float:
	if still_stands(SpellData.spells[spell_name]):
		return 0.0
	return kept_value(spell_name, level)


## What having it up is worth, whether or not it is up already (see BrainHeld), at the level it is
## held at, or at `level` when that is asked.
func kept_value(spell_name: String, level := 0) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	if level < 1:
		level = maxi(wizard.ledger.level(spell_name), 1)
	var helps := spell.helps_at(level)
	var cover_lasts := _stands_for(spell, spell.cover_lasts, level)
	var lasts := _stands_for(spell, spell.lasts, level)
	var total := 0.0
	var deficit := Wizard.MAX_STAMINA - wizard.max_stamina
	var w: float = brain.threat.worth_now()
	var feet := wizard.global_position
	if spell.heals():
		total += _spell_heal(spell, deficit, level)
	if helps.has("fetches"):
		total += _fetched_page()
	if helps.has("echoes"):
		total += _echoed(lasts, helps)
	if "featherlight" == spell.effect_of("state").get("state", ""):
		total += _soft_landing()
	if spell.covers == "shield" and not WizardStatus.has_shield(wizard):
		total += (brain.threat.rate_at(feet) - brain.threat.rate_at(feet, -1.0,
			ThreatModel.SHIELDED)) * _horizon(cover_lasts)
		total += brain.threat.still_hit(feet, INF) if not brain.picture.shots.is_empty() else 0.0
	if spell.covers == "screen":
		var lasting := _horizon(cover_lasts)
		total += (brain.threat.rate_at(feet) - brain.threat.rate_at(feet, -1.0,
			ThreatModel.NEEDS_SIGHT)) * lasting
		# it cannot be seen out of either
		total -= brain.threat.my_rate * w * lasting * float(BrainPriors.data()["hit"]["all"]["aim"])
	if spell.covers == "lure":
		total += incoming() * _horizon(lasts) * spell.absorbs
	elif spell.blows > 0:
		if wizard.veil <= 0:
			var turns := float(spell.grown_int("blows", spell.blows, level))
			var blows := minf(_hit_rate() * BrainPriors.num("fight_seconds"), turns)
			total += blows * brain.threat.mean_blow() * spell.absorbs
	elif spell.absorbs > 0.0 and not ("sturdy" in spell.applies and wizard.obsidian_time > 0.0):
		total += incoming() * _horizon(lasts if lasts > 0.0 else float(helps.get("slows_near",
			0.0))) * spell.absorbs
	if helps.has("wall") and not brain.picture.foes.is_empty():
		total += (brain.threat.rate_at(feet) - brain.threat.rate_at(feet, -1.0,
			ThreatModel.STRAIGHT)) * _horizon(INF)
	if helps.get("rooted", false):  # while it holds to the spot it cannot get out of a blow's way
		total -= maxf(brain.threat.rate_at(feet, 0.0) - brain.threat.rate_at(feet), 0.0) * _horizon(
			lasts)
	return total + gifts_value(helps)


## Seconds that what a spell raises stands at `level`, when it stands `seconds` at level 1 (its
## `lasts` or `cover_lasts`): grown by the step the game grows it by, "seconds" or its state's own
## "state.for" (a spell has one or neither).
static func _stands_for(spell: Spell, seconds: float, level: int) -> float:
	return spell.grown("state.for", spell.grown("seconds", seconds, level), level)


## What saying it is worth.
func chant_value(id: String) -> float:
	var helps: Dictionary = RitualInput.RITUALS[id].get("helps", {})
	if helps.is_empty():
		var states: Array = []
		for part: Dictionary in RitualInput.RITUALS[id].get("parts", []):
			for one: Dictionary in part["does"]:
				if one.get("state", "") == "extra_jump" and wizard.air_jump_time <= 0.0:
					states.append(part["for"])
		# one more jump in the air is one more way out of a blow's path
		return (incoming() * _horizon(float(states[0]))
				* float(BodyStates.TABLE["extra_jump"]["air_jump"])
				* (1.0 - float(BrainPriors.data()["hit"]["all"]["aim"])) if not states.is_empty() else 0.0)
	return gifts_value(helps)


## What the gifts named in a `helps` are worth just now.
func gifts_value(helps: Dictionary) -> float:
	var total := 0.0
	var deficit := Wizard.MAX_STAMINA - wizard.max_stamina
	var w: float = brain.threat.worth_now()
	var fight := BrainPriors.num("fight_seconds")
	var aim := float(BrainPriors.data()["hit"]["all"]["aim"])
	if helps.has("heal"):
		total += minf(float(helps["heal"]), deficit)
	if helps.has("heal_rate") and wizard.mending.kind == "":
		var rate: float = helps["heal_rate"]
		var wanted := minf(deficit / rate, float(helps["heal_for"]))
		var had := _unbroken(wanted) if helps.get("still", false) or helps.get("sleeps",
			false) else wanted
		total += rate * had
		if helps.get("sleeps", false):  # asleep it cannot get out of the way of anything
			total -= incoming() * had * (1.0 - aim)
		if helps.get("still", false):
			total -= (brain.threat.rate_at(wizard.global_position,
				0.0) - brain.threat.rate_at(wizard.global_position)) * had
	if helps.has("gives_back"):
		total += minf(minf(wizard.mending.recent_loss(), float(helps["gives_back"])), deficit)
	if helps.has("per_hit"):
		total += minf(
			float(helps["per_hit"]) * BrainPriors.num("cast_rate") * aim * float(helps["for"])
			* (1.0 if not brain.picture.foes.is_empty() else 0.0),
			deficit
		)
	if helps.has("stake"):
		var odds: float = helps["odds"]
		total += odds * minf(float(helps["stake"]), deficit) - (1.0 - odds) * minf(float(helps["stake"]),
			wizard.max_stamina)
	if helps.has("rescue") and not wizard.mending.is_armed():
		var dies := 1.0 - exp(-incoming() * fight / maxf(wizard.max_stamina, 1.0))
		total += dies * float(helps["rescue"]) * Wizard.MAX_STAMINA
	if helps.has("endless") and wizard.infinite_time <= 0.0:
		total += (
			brain.stamina_value.value(wizard.max_stamina) - brain.stamina_value.value(wizard.stamina)
		) + _more_harm(
			brain.threat.my_rate * w * float(helps["endless"])
			* (1.0 - clampf(wizard.stamina / maxf(wizard.max_stamina, 1.0), 0.0, 1.0))
		)
	if helps.has("washes"):
		total += _wash()
	if helps.has("light"):
		total += _light(helps)
	if helps.has("haste") and wizard.haste_time <= 0.0:
		var seconds := _horizon(float(helps["haste"]))
		var now := brain.picture.paces().at()
		total += (brain.threat.rate_at(wizard.global_position, now)
			- brain.threat.rate_at(wizard.global_position, now * BodyStates.pace("hasted"))) * seconds
		total += (brain.goals.rate * float(helps["haste"]) * (1.0 - 1.0 / BodyStates.pace("hasted"))
				if brain.goal != "" else 0.0)
	# less of every blow gets through, for as long as it is hurried
	if helps.has("takes") and wizard.adrenaline_time <= 0.0:
		total += incoming() * _horizon(float(helps["haste"])) * (1.0 - float(helps["takes"]))
	if helps.has("deals") and wizard.adrenaline_time <= 0.0:  # and its own land harder
		total += _more_harm(
			brain.threat.my_rate * w * _horizon(float(helps["haste"])) * (float(helps["deals"]) - 1.0)
		)
	if helps.has("hides") and wizard.fade_time <= 0.0:
		total += incoming() * _horizon(float(helps["hides"]))
		if not brain.picture.foes.is_empty():
			# one blow they have no warning of
			total += brain.threat.my_rate * w / BrainPriors.num("cast_rate") * (1.0 - aim)
	if helps.has("claws") and not WizardShow.shifted(wizard) and not brain.picture.foes.is_empty():
		var near := 0.0
		# as the bear it would be, with whatever slows or hurries it now
		var as_bear := brain.picture.me.duplicate()
		as_bear["bear"] = true
		var paces := BrainPace.of(as_bear)
		for foe: Dictionary in brain.picture.foes:
			near = maxf(near, BrainPriors.lands("moving", paces.seconds(float(foe["dist"])), 0.0))
		var shape := _unbroken(fight)
		total += (float(helps["claws"]) * w * near * aim * shape / WildShape.CLAW_COOLDOWN
			- brain.threat.my_rate * w * shape + brain.threat.mean_blow())
	return total


## What its spells cast again would add: as much harm as it does itself, for as long as the copies
## come, which the harm coming at it cuts short.
func _echoed(seconds: float, helps: Dictionary) -> float:
	var rate := incoming()
	if rate > 0.0:
		seconds = minf(seconds, float(helps["breaks_at"]) / rate)
	return _more_harm(brain.threat.my_rate * brain.threat.worth_now() * _horizon(seconds))


## A page brought to it: worth a page as pages go, while there may be one to bring (on ground it
## knows of or has yet to look over) and no hound of its own is out fetching.
func _fetched_page() -> float:
	var out := wizard.get_tree().get_nodes_in_group("hounds").any(
		func(hound: Hound) -> bool: return hound.caster == wizard)
	if out or not (brain.explore.ground_left()
			or brain.notice.known(&"pages").any(func(seen: SeenPage) -> bool:
				return seen.gives(wizard.ledger))):
		return 0.0
	return brain.goals.worth.mean_page_value()


## Harm it would add to what it does, which is never more than all the rivals it knows of have left
## to lose.
func _more_harm(points: float) -> float:
	return minf(points, brain.picture.to_be_had())


func _spell_heal(spell: Spell, deficit: float, level: int) -> float:
	var helps := spell.helps_at(level)
	var wet := wizard.is_wet()
	if "burning" in spell.applies and (wet or wizard.burning_time > 0.0):
		return 0.0  # a sear does nothing on a wet body, and nothing more on a burning one
	var net := SpellFacts.net_heal(spell.spell_name, wet, deficit, wizard.is_oiled(), level)
	if helps.has("servings"):  # food left to be eaten: worth what no food it knows of would mend
		var all := float(helps["servings"]) * spell.heal_at(level)
		return clampf(deficit - brain.notice.food_held(), 0.0, all)
	if helps.get("stays", false):  # a thing left in the world: had for as long as it stays by it
		if HealingSpring.of(wizard.get_tree(), wizard) != null:
			return 0.0
		var rate := spell.heal_at(level)  # (what a spring gives is so much a second)
		return minf(rate * _unbroken(deficit / maxf(rate, 0.1)), deficit)
	if helps.get("hit_ends", false) and spell.span > 0.0:
		return net * _unbroken(spell.span) / spell.span
	return net


## Slowing a fall is worth what the fall would bring it down into.
func _soft_landing() -> float:
	if wizard.is_on_floor() or wizard.velocity.y <= 0.0 or wizard.feather_time > 0.0:
		return 0.0
	var drop: float = brain.ground.drop_below()
	var down := wizard.global_position + Vector2(0.0, drop)  # where its feet will come down
	# (a danger is asked of a point over the feet, as hazard_at asks its own)
	return (brain.threat.hazard_at(down) * AttackModel.reaction_median()
			if brain.danger.hurts_at(down + Vector2(0.0, -SupposedWizard.ASKED_HIGH)) else 0.0)


## What of what is on it water takes off, in what it would otherwise cost.
func _wash() -> float:
	var total := wizard.burning_time * Substances.BURN_DAMAGE / Substances.BURN_GAP
	var curse := Hex.on(wizard.get_tree(), wizard)
	if curse != null:
		total += curse.left() * incoming() * (Hex.BONUS - 1.0)
	if Hemorrhage.on(wizard.get_tree(), wizard) != null:
		total += Hemorrhage.SECONDS * 0.5 * Hemorrhage.HARM / Hemorrhage.TICK
	for snail: Sighting in brain.notice.known(&"snails"):
		if snail.facts.get("target") == wizard:
			total += wizard.max_stamina  # a snail on its heels is death
	return total


## A light in the dark is worth what the dark keeps it from doing, for as long as the light shows it
## the way.
func _light(helps: Dictionary) -> float:
	if not brain.picture.dark:
		return 0.0
	var at_them: bool = helps.get("at_them", false)
	if at_them and brain.picture.foes.is_empty():
		return 0.0
	var places: Array = (brain.picture.foes.map(func(foe: Dictionary) -> Vector2:
			return foe["center"]) if at_them else [wizard.center()])
	if places.all(func(where: Vector2) -> bool: return wizard.eyes.lit(where)):
		return 0.0
	var seconds := float(helps["light"])
	var speed := wizard.velocity.length()
	if helps.has("reach") and not at_them and speed > 0.0 and not helps.get("follows", false):
		seconds = minf(seconds, float(helps["reach"]) * SpellTargets.LIT_SHARE / speed)
	var blind := 1.0 - wizard.eyes.light_level()
	return (blind
			* (brain.goals.fight_rate() + brain.threat.hazard_at(wizard.global_position)
			+ brain.goals.rate) * minf(seconds, BrainPriors.num("fight_seconds")))


## Whether what its last cast of this put into the world is still doing its work, so that another
## would add nothing: it is looked for, not timed.
func still_stands(spell: Spell) -> bool:
	if spell.helps.has("light") and not spell.helps.get("follows", false):
		return false
	for thing: Variant in wizard.made.get(spell.spell_name, []):
		if not is_instance_valid(thing) or (thing as Node).is_queued_for_deletion():
			continue
		if spell.helps.get("everywhere", false):
			return true
		if not thing is Node2D or not (thing as Node2D).visible:
			continue  # (one that is hidden has done its work)
		var at: Vector2 = (thing as Node2D).global_position
		if spell.helps.has("wall"):
			if (brain.picture.foes.any(func(foe: Dictionary) -> bool: return (at.x
					- wizard.global_position.x) * (at.x - (foe["center"] as Vector2).x) < 0.0)):
				return true
		elif wizard.eyes.on_screen(at):
			return true
	return false
