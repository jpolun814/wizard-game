class_name BrainHeld
extends RefCounted

## What a wizard has up that lasts only while it holds to something (group "held_up": standing
## still, or casting nothing else), and whoever's blows find it wherever it is (group "stand_ins").
## Told by what these things answer, never by which spell made them: holder(), ends_on_move(),
## punched(), share_left(). The hands and the feet count what a choice would end along with what it
## gains.


## The thing this wizard holds that its punch goes into, or null.
static func stand_in(wizard: Wizard) -> Node:
	for thing: Node in wizard.get_tree().get_nodes_in_group("stand_ins"):
		if thing.holder() == wizard and thing.is_live():
			return thing
	return null


## Who holds a stand-in of this wizard, or null.
static func puncher_of(wizard: Wizard) -> Wizard:
	for thing: Node in wizard.get_tree().get_nodes_in_group("stand_ins"):
		if thing.punched() == wizard and thing.is_live():
			return thing.holder()
	return null


## The harm a second a stand-in can do: a punch each time the fist is rested.
static func punch_rate() -> float:
	return Punch.DAMAGE / Punch.COOLDOWN


## What a punch into the stand-in it holds is worth, in the wizard's own points.
static func punch_worth(brain: WizardBrain, thing: Node) -> float:
	var body: Node2D = thing.punched()
	for foe: Dictionary in brain.picture.foes:
		if foe["w"] == body:
			return Punch.DAMAGE * brain.threat.worth_of(foe)
	for mob: Dictionary in brain.picture.mobs:
		if mob["mob"] == body:
			var threatens: float = brain.threat.mob_rate(mob,
				brain.wizard.global_position) * BrainPriors.num("fight_seconds")
			return threatens * minf(float(Punch.DAMAGE) / maxf(float(mob["hp"]), 1.0), 1.0)
	return Punch.DAMAGE * brain.threat.worth_now() if body is Wizard else 0.0


## What casting anything would give up: the punches it could have gone on throwing into a stand-in,
## plus what a held-up spell that drains someone would still take before the caster would have cast
## again (the same span a kept-up spell's harm is counted over).
static func lost_by_casting(brain: WizardBrain) -> float:
	var total := 0.0
	var thing := stand_in(brain.wizard)
	if thing != null:
		total += punch_worth(brain, thing) / Punch.COOLDOWN / BrainPriors.num("cast_rate")
	for held: Node in brain.wizard.get_tree().get_nodes_in_group("held_up"):
		if held.holder() == brain.wizard and held.has_method("drain_rate"):
			total += _drain_worth(brain, held)
	return total


static func _drain_worth(brain: WizardBrain, held: Node) -> float:
	var body: Node2D = held.drains()
	var left: float = held.time_left()
	if not is_instance_valid(body) or left <= 0.0:
		return 0.0
	var worth := 0.0
	for foe: Dictionary in brain.picture.foes:
		if foe["w"] == body:
			worth = brain.threat.worth_of(foe)
			break
	if worth == 0.0:
		return 0.0
	var span := minf(left, 1.0 / BrainPriors.num("cast_rate"))
	return float(held.drain_rate()) * span * worth


## What moving off the spot would give up: all that is left of what it has raised about itself.
static func lost_by_moving(brain: WizardBrain) -> float:
	var total := 0.0
	for thing: Node in brain.wizard.get_tree().get_nodes_in_group("held_up"):
		if thing.holder() == brain.wizard and thing.ends_on_move():
			total += brain.self_model.kept_value(thing.spell_name()) * thing.share_left()
	return total
