class_name Blows
extends RefCounted

## Lands a blow struck by a body (a creature, or a wizard in another shape) on whatever it hits, on
## the machine that can feel it. In a network game each body is driven by one machine and the others
## only show it, so a blow on a body driven elsewhere is sent there and does nothing here.


## Strikes a body. `throw` and `stick` are for a wizard: how it is thrown, and how many seconds it
## is stuck in the ground. A blow with both sticks a wizard who can walk, and throws one who is held
## fast.
static func land(body: Node, amount: int, by: Node, school := "", throw := Vector2.ZERO,
	stick := 0.0) -> void:
	if body is Wizard and body.is_likeness():
		body.rpc_id(body.get_multiplayer_authority(), &"_struck_elsewhere", amount, school, throw, stick,
			String(by.name))
	elif body is Mob and body.puppet:
		Net.send(body, &"_struck_by_the_dead", [amount])
	elif body is Wizard:
		strike_wizard(body, amount, by, school, throw, stick)
	elif body is Decoy:
		body.take_damage(amount, school, by)
	else:
		body.take_damage(amount, school, false, by)


## The blow on a wizard this machine drives, wherever it was struck.
static func strike_wizard(wizard: Wizard, amount: int, by: Node, school: String, throw: Vector2,
	stick: float) -> void:
	if by is Mob:
		wizard.take_damage(amount, true, false, null, by)
	else:
		# a wizard's own blow goes through the laws of its school, and is counted as theirs
		SpellTargets.hurt(wizard, amount, school, false, false, by)
	if stick > 0.0 and not WizardStatus.is_held_fast(wizard):
		wizard.stick_in_ground(stick)
	elif throw != Vector2.ZERO:
		wizard.push(throw)
