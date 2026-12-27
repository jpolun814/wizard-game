class_name WizardRescue
extends RefCounted

## Gets a body back that is somewhere it cannot get out of by itself. Each function takes the
## wizard it is about (`w`) first.


## Squeezed into rock (by a stair swinging shut, say), a body falls or stands there and goes
## nowhere: it is put back where it last stood firmly, in the open.
static func get_out_of_rock(w: Wizard, delta: float, was_at: Vector2) -> void:
	if w.flying or w.drawn or (w.is_likeness() and not WizardNet.is_mine(w)):
		return
	# put somewhere far off (a portal, a Rift): what went before is not where it belongs (a step
	# through the shadows goes less far)
	if was_at.distance_squared_to(w.was_last) > 250000.0:
		w.firm = Vector2.INF
		w.wedged = 0.0
	w.was_last = w.global_position
	var still := w.global_position.distance_squared_to(was_at) < 4.0
	if w.is_on_floor() and Vector2(WizardMotion.own_vx(w), w.velocity.y).length_squared() < 1.0:
		w.firm_for += delta
		if w.firm_for > 0.3 and not in_rock(w):
			w.firm = w.global_position
			w.firm_for = 0.0
			w.wedged = 0.0
	else:
		w.firm_for = 0.0
	w.rock_look -= delta
	if w.rock_look <= 0.0:
		w.rock_look = 0.2
		w.rock_about = in_rock(w)
	w.wedged = (w.wedged + delta if still
			and (w.velocity.y > Wizard.WEDGED_SPEED or (w.rock_about
				and w.velocity.length() > Wizard.STRUGGLES)) else 0.0)
	if w.wedged > Wizard.WEDGED_FOR and w.firm != Vector2.INF:
		w.wedged = 0.0
		w.rock_about = false
		w.global_position = w.firm
		w.velocity = Vector2.ZERO
		w.reset_physics_interpolation()


## The middle of its body is inside rock, as the world has it (its rock is outlines: physics cannot
## say what is inside one).
static func in_rock(w: Wizard) -> bool:
	var world := w.get_tree().get_first_node_in_group(&"world") as World
	# (24 and 40 px up a wizard, and as far up another body)
	var tall := FormBody.height(FormBody.of(w)) / Wizard.BODY_HEIGHT
	return (world != null and world.in_rock(w.global_position + Vector2(0.0, -24.0 * tall))
		and world.in_rock(w.global_position + Vector2(0.0, -40.0 * tall)))


## Out of the bottom of the world (a hole in the bedrock, or a body pushed through it), for every
## wizard alike, in its own tick: one a brain plays is lost, unless a second chance brings it back;
## a person's is put back where they last stood safely.
static func fall_out(w: Wizard) -> void:
	var rows := ArenaGen.of(w).world_size.y
	var bottom := float(rows * ArenaGen.TILE) if rows > 0 else Wizard.FALL_LIMIT
	if w.dead or w.global_position.y <= bottom:
		return
	if w.brain != null:
		# (its own body again before the second chance is asked: a shape ends and is undressed)
		w.bear.end()
		w.golem.end()
		w.max_stamina = 0.0
		WizardBody.check_death(w)
		return
	if w.drawn:
		return  # (drawn up into the portal: the ground has no say)
	var back := w.safe_place.at()
	if back == Vector2.INF:
		back = w.firm
	if back == Vector2.INF:
		return  # (they have stood nowhere yet)
	w.global_position = back
	w.velocity = Vector2.ZERO
	w.reset_physics_interpolation()
