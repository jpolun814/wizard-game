class_name Blows
extends RefCounted

## Lands a blow struck by a body (a creature, or a wizard in another shape) on whatever it hits, on
## the machine that can feel it. In a network game each body is driven by one machine and the others
## only show it, so a blow on a body driven elsewhere is sent there and does nothing here.


## Strikes a body. `throw` is how it is thrown (a creature is thrown only by a wizard's blow), and
## `stick` how many seconds a wizard is stuck in the ground. A blow with both sticks a wizard who
## can walk, and throws one who is held fast.
static func land(body: Node, amount: int, by: Node, school := "", throw := Vector2.ZERO,
	stick := 0.0) -> void:
	if body is Wizard and body.is_likeness():
		body.rpc_id(body.get_multiplayer_authority(), &"_struck_elsewhere", amount, school, throw, stick,
			String(by.name))
	elif body is Mob and body.puppet:
		Net.send(body, &"_struck_elsewhere", [amount, school, throw, String(by.name)])
	elif body is Wizard:
		strike_wizard(body, amount, by, school, throw, stick)
	elif body is Decoy:
		ThingNet.strike(body, amount, body.center())
	else:
		strike_creature(body, amount, by, school, throw)


## The blow on a wizard this machine drives, wherever it was struck.
static func strike_wizard(wizard: Wizard, amount: int, by: Node, school: String, throw: Vector2,
	stick: float) -> void:
	if by is Mob:
		# a raised skeleton's blow is its master's (see `MatchStats.owner_of`): it is credited to them,
		# and to no one when it has no master
		MatchStats.of(wizard).strike(by)
		wizard.take_damage(amount, true, false, null, by)
		MatchStats.of(wizard).strike(null)  # (a blow that was turned away is no longer waiting)
	else:
		# a wizard's own blow goes through the laws of its school, and is counted as theirs
		SpellTargets.hurt(wizard, amount, school, false, false, by)
	if stick > 0.0 and not WizardStatus.is_held_fast(wizard):
		WizardMotion.stick_in_ground(wizard, stick)
	elif throw != Vector2.ZERO:
		wizard.push(throw)


## The blow on a creature this machine drives, wherever it was struck.
static func strike_creature(creature: Node, amount: int, by: Node, school: String,
	throw: Vector2) -> void:
	if not by is Wizard:
		# (a raised skeleton's blow on a creature is credited to its master, as on a wizard)
		MatchStats.of(creature).strike(by)
		creature.take_damage(amount, school, false, by)
		MatchStats.of(creature).strike(null)
		return
	SpellTargets.hurt(creature, amount, school, false, false, by)
	if throw != Vector2.ZERO and creature.has_method("knock_back"):
		creature.knock_back(throw)


## True for a body that is one and the same on every machine, driven by one of them. (A dummy of the
## waiting room is not: each machine has its own.)
static func is_everyones(body: Node) -> bool:
	return body is Wizard or body is Mob and (body.roams or body.shared or body.guards)


## Who struck a blow told of by another machine (or whom it struck), by name: a body in the same
## scene. Null when there is none of that name here, or when it is not the machine at `sender` that
## drives it (it is not who they mean).
static func striker_named(struck: Node, name: String, sender: int) -> Node:
	var from := struck.get_parent().get_node_or_null(NodePath(name))
	return from if from != null and from.get_multiplayer_authority() == sender else null
