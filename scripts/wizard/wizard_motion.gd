class_name WizardMotion
extends RefCounted

## How a wizard moves its body: walking, jumping, falling, swimming, flying, and what pushes it
## about (a wave, ice, fear, a shove, the wind). Each function takes the wizard it is about (`w`)
## first. These were Wizard's own methods and private helpers; the step itself runs in Wizard's
## physics tick, in the same order as before.


## Walks at a speed, left (negative) or right: the record says how much of the pace the body has
## now, and the body keeps to what it can do.
static func walk(w: Wizard, speed: float) -> void:
	var pace := walking_speed(w)
	w.pad.walk = clampf(speed / pace, -1.0, 1.0) if pace > 0.0 else 0.0


## How fast the wizard walks now: half of it when out of stamina, and each thing that slows, mires,
## tangles, hastens, armors or changes the wizard
## on top of that.
## Whether a wound is bleeding the wizard (a Hemorrhage in the world, found through its group).
static func _bleeding(w: Wizard) -> bool:
	return w.is_inside_tree() and Hemorrhage.on(w.get_tree(), w) != null


static func walking_speed(w: Wizard) -> float:
	# the factors are multiplied in this order, as they always were
	var pace := Wizard.SPEED if w.stamina > 0.0 or w.bear.on else Wizard.SPEED * 0.5
	pace *= BodyStates.pace("slowed") if w.slow_time > 0.0 else 1.0
	pace *= BodyStates.pace("mired") if w.sink_time > 0.0 else 1.0
	pace *= BodyStates.pace("tangled") if w.tangle_time > 0.0 else 1.0
	pace *= BodyStates.pace("hasted") if w.haste_time > 0.0 else 1.0
	pace *= BodyStates.pace("sturdy") if w.obsidian_time > 0.0 else 1.0
	pace *= WildShape.speed if w.bear.on else 1.0
	pace *= GolemForm.speed if w.golem.on else 1.0
	pace *= BodyStates.pace("bleeding") if _bleeding(w) else 1.0
	return pace


## Gives the wizard a sideways speed to carry through the air: a push off a vine, say.
static func carry(w: Wizard, speed: float) -> void:
	w.air_vx = speed


## How much longer, standing still, before stamina begins to come back.
static func regen_wait(w: Wizard) -> float:
	return maxf(Wizard.REGEN_DELAY - w.since_spend, 0.0)


## Whether a body has the stamina to jump. (A bear or a golem jumps for nothing, and what is no
## wizard has none to spend.)
static func can_jump(body: Node2D) -> bool:
	var w := body as Wizard
	return (w == null or w.bear.on or w.golem.on or w.infinite_time > 0.0
			or w.stamina >= Wizard.JUMP_COST)


## Seconds a jump from level ground keeps it in the air.
static func air_time(w: Wizard) -> float:
	return 2.0 * absf(Wizard.JUMP_VELOCITY) / w.gravity


## A giant's stomp sticks the player in the ground: their body sinks down out of sight, and they
## cannot move or jump
## until it lets go.
static func stick_in_ground(w: Wizard, seconds: float) -> void:
	if w.is_likeness() and not WizardNet.is_mine(w):
		return
	w.apply_debuff("root", seconds)
	w.stuck_time = maxf(w.stuck_time, seconds)
	WizardSunk.sink(w, true)


## Anything that moves the body out of the ground (a push, a pull, a blink, a knock) frees it. It
## can be stuck again only
## by the next stomp.
static func free_from_ground(w: Wizard) -> void:
	if w.stuck_time > 0.0:
		w.root_time = 0.0
		unstick(w)


## Lets the player out of the ground, as a throw does.
static func unstick(w: Wizard) -> void:
	w.stuck_time = 0.0
	WizardSunk.sink(w, false)


## The body is drawn this far above where it stands: a wizard riding a wave stands on top of the
## water (Tide Surf). Only how they look moves, not where they are.
static func ride_lift(w: Wizard, height: float) -> void:
	w.ride_height = height
	w.sprite.position.y = -height if w.stuck_time <= 0.0 else WizardSunk.depth(w)
	if w.magic != null:
		w.magic.position.y = -height


## What the wizard does with its legs: jumps, and runs or walks (or stands, when it cannot move).
static func steer(w: Wizard, delta: float, can_move: bool) -> void:
	if w.global_position.distance_squared_to(w.placed_at) > 4.0:
		# put somewhere else by a step, a teleport or a portal: the speed it had does not come along
		w.air_vx = 0.0
	if can_move and w.bear.reared():
		# Up on its hind legs: it stands where it is. In the air the speed it had carries it on, and it
		# cannot steer it.
		if not in_free_air(w):
			w.air_vx = 0.0
		w.velocity.x = w.air_vx
		w.stepping = false
		w.jump_buffer = 0.0
	elif can_move:
		if w.pad.jump_pressed():
			w.jump_buffer = Wizard.JUMP_BUFFER
			w.jump_strength = w.pad.jump_strength()
		if w.flying:
			w.jump_buffer = 0.0  # there is nothing to jump from: the wizard steers
		if w.swim_time > 0.0 and w.jump_buffer > 0.0:
			w.velocity.y = -Wizard.SWIM_STROKE  # a stroke of the arms: it costs nothing
			w.jump_buffer = 0.0
		elif (w.jump_buffer > 0.0 and w.coyote > 0.0 and w.sink_time <= 0.0 and w.tangle_time <= 0.0
				and (w.bear.on or w.golem.on or WizardBody.spend(w, Wizard.JUMP_COST, false))):
			# a golem jumps low and comes down hard
			w.velocity.y = Wizard.JUMP_VELOCITY * w.jump_strength * (GolemForm.jump if w.golem.on else 1.0)
			w.jump_buffer = 0.0
			w.coyote = 0.0
			if not w.replaying:  # (a replay plays no sound or particles)
				Sfx.speak(w, WizardLook.jump_sound(w.look), w.global_position)
		elif (w.jump_buffer > 0.0 and w.air_jump_time > 0.0 and w.air_jump_ready and w.sink_time <= 0.0
				and w.tangle_time <= 0.0 and not w.golem.on and not w.is_on_floor()):
			# The second leap: a jump in the air, free of stamina, once per landing.
			w.velocity.y = Wizard.JUMP_VELOCITY * float(BodyStates.TABLE["extra_jump"]["air_jump"])
			w.jump_buffer = 0.0
			w.air_jump_ready = false
			if not w.replaying:  # (a replay plays no sound or particles)
				Sfx.speak(w, WizardLook.jump_sound(w.look), w.global_position)
				ArcaneFx.burst_sparks(w.get_parent(), w.global_position + Vector2(0, -4),
					Color(0.82, 0.92, 1.0), 10, 58.0, 0.44, 4.6, 12.0, 7)
				Fx.pop(w.get_parent(), w.global_position + Vector2(0, -2), "magic_02",
					Color(1.0, 0.94, 0.72), 46.0, 0.35, 1.0, 1.5)
		# Letting go of jump early cuts the jump short, so small hops are easy.
		if (w.pad.jump_released() and w.velocity.y < Wizard.JUMP_VELOCITY * 0.4
				and w.swim_time <= 0.0 and not w.flying):
			w.velocity.y = Wizard.JUMP_VELOCITY * 0.4
		# Walking is free; running drains stamina. With none left you still walk, at half speed.
		var speed := walking_speed(w)
		var wanted := w.pad.walking(speed)
		if w.is_on_floor() and absf(w.shove.x) < 20.0 and w.shove.y > -20.0:
			w.launched = false  # back on the ground and the throw spent: the next jump is their own
		if in_free_air(w):
			# Nothing to push against: the keys only add to the speed the wizard already has, up to half a
			# walking pace, and can turn it slowly.
			# They never brake a speed already beyond it (a blow's), and letting go of them changes nothing.
			# (a jump they chose: they steer, brake and turn as freely as on the ground)
			w.air_vx = Motion.steered(w.air_vx, wanted, w.launched and not w.golem.on, delta)
			w.velocity.x = w.air_vx
		else:
			w.velocity.x = wanted
			w.air_vx = wanted
		# (flying is not a body's work: the stamina comes back all the while)
		w.stepping = absf(w.velocity.x) > 10.0 and not w.flying
		if w.is_on_floor() and absf(w.velocity.x) > 10.0 and w.stamina > 0.0 and not w.bear.on:
			WizardBody.drain(w, Wizard.RUN_COST * delta, false)
	else:
		w.velocity.x = 0.0
		w.air_vx = 0.0
		w.stepping = false


## Gravity, as the wizard is placed: flying, swimming or falling (a feather, a rocket), and the
## grace for a jump just after leaving the ground.
static func fall(w: Wizard, delta: float) -> void:
	if w.flying:
		fly(w, delta)  # no gravity: the air is steered through (see fly)
	elif w.swim_time > 0.0:
		# in deep water it sinks slowly, or dives
		w.velocity.y = move_toward(w.velocity.y, Wizard.DIVE_SPEED if w.pad.dives()
			else Wizard.SINK_SPEED,
			Wizard.SWIM_GRAVITY * delta)
	elif not w.is_on_floor():
		var light := w.feather_time > 0.0
		w.velocity.y = Motion.fallen(w.velocity.y, w.gravity, delta, Wizard.feather_fall if light
			else INF)
		if light and w.velocity.y >= Wizard.feather_fall:  # as light as a feather
			w.feather_motes -= delta
			if w.feather_motes <= 0.0:
				w.feather_motes = 0.35
				if not w.replaying:  # (a replay plays no sound or particles)
					Fx.burst(w.get_parent(), w.center() + Vector2(0, -20), Color(0.92, 0.95, 1.0), 2, 25.0, 0.8,
					false,
					"star_04")
	if w.rocket_time > 0.0:
		# a rocket: barely off the ground at first, then quicker and quicker
		var drive := w.rocket_drive
		w.velocity.y = -Motion.drive_speed(drive, float(drive["for"]) - w.rocket_time)
		if w.is_on_ceiling():
			w.rocket_time = 0.0
	w.coyote = Wizard.COYOTE_TIME if w.is_on_floor() else w.coyote - delta
	w.jump_buffer -= delta


## What moves the wizard that it did not choose: a wave, ice, fear, a shove and the wind.
static func shoved(w: Wizard, delta: float, can_move: bool) -> void:
	if w.surf_time > 0.0 and not w.dead and not w.fainted:
		# a wave does not wait for the wizard
		w.velocity.x = w.surf_dir * Motion.drive_speed(Wizard.surf, 0.0)
	var grip := Wizard.OIL_GRIP if OilSlick.under(w.get_tree(),
		w.global_position) else (Wizard.ICE_GRIP if IceSheet.under(w.get_tree(),
			w.global_position) else 0.0)
	if w.is_on_floor() and can_move and grip > 0.0:
		# on ice a wizard cannot stop or turn quickly
		w.slide = move_toward(w.slide, w.velocity.x, grip * delta)
		w.velocity.x = w.slide
	else:
		w.slide = w.velocity.x
	if (w.fear_time > 0.0 and is_instance_valid(w.afraid_of)
			and signf(w.velocity.x) == signf(w.afraid_of.global_position.x - w.global_position.x)):
		w.velocity.x = 0.0  # they will not go toward the one they flee
		w.slide = 0.0
		w.air_vx = 0.0
	w.velocity.x += w.shove.x + w.wind
	if w.shove.y < 0.0:
		w.velocity.y = minf(w.velocity.y, w.shove.y)
	# On the ground a shove dies away at once; in the air there is nothing to stop it, so a blow
	# carries the wizard on and the keys cannot cancel it.
	w.shove = Motion.shed(w.shove, in_free_air(w), delta)


## The step itself: the AI's hop up a ledge, the move, the map's edges and the sound of the steps.
static func move_on(w: Wizard, delta: float) -> void:
	# Walking into a ledge one tile high: a small hop lifts the AI wizards up it. A person jumps for
	# themselves.
	if (w.brain != null and w.is_on_floor() and w.is_on_wall() and absf(w.velocity.x) > 10.0
		and not w.dead
			and w.sink_time <= 0.0 and w.tangle_time <= 0.0):
		w.velocity.y = minf(w.velocity.y, -330.0)
	if w.drawn:
		w.velocity = Vector2.ZERO
	# how fast they were falling as they reached the ground, if they did
	var fell_at := w.velocity.y if not w.is_on_floor() else 0.0
	var was_at := w.global_position
	w.move_and_slide()
	get_out_of_rock(w, delta, was_at)
	if (w.is_on_floor() and fell_at > Wizard.LAND_SPEED and not w.flying and w.swim_time <= 0.0
			and w.surf_time <= 0.0):
		if not w.replaying:  # (a replay plays no sound or particles)
			Sfx.cue("wizard", "land_mud" if w.sink_time > 0.0 else ground_sound(w, "land"),
				w.global_position,
			minf((fell_at - Wizard.LAND_SPEED) / 400.0, 1.0) * 4.0)
	if w.is_on_wall():
		w.air_vx = 0.0  # a wall stops the sideways speed it was carrying
		w.shove.x = 0.0
	# A character pushed out of the map's sides is put back inside.
	w.global_position.x = clampf(w.global_position.x, ArenaGen.of(w).left_edge() + 12.0,
		ArenaGen.of(w).right_edge() - 12.0)
	# the sky has no walls, but a wizard that reaches the end of it simply stops
	w.edge_touch = Vector2.ZERO
	if w.flying and w.fly_box.size != Vector2.ZERO:
		var held := w.global_position.clamp(w.fly_box.position, w.fly_box.end)
		w.edge_touch = Vector2(signf(w.global_position.x - held.x), signf(w.global_position.y - held.y))
		if not is_equal_approx(held.y, w.global_position.y):
			w.velocity.y = 0.0
		w.global_position = held
	w.placed_at = w.global_position
	# A step is a foot set down by a wizard walking or running on the ground under their own power: not
	# a ride on a wave, a slide on a shove,
	# a swim, a fall or a flight (the keys must be held, and the wizard must actually be moving).
	if (w.is_on_floor() and w.stepping and absf(w.velocity.x) > 10.0 and w.surf_time <= 0.0
			and w.swim_time <= 0.0 and absf(w.shove.x) < 20.0):
		w.step -= delta
		if w.step <= 0.0:
			w.step = Wizard.STEP_EVERY
			# in mud, a squelch
			if not w.replaying:  # (a replay plays no sound or particles)
				Sfx.cue("wizard", "step_mud" if w.sink_time > 0.0 else ground_sound(w, "step"),
				w.global_position)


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
	if w.is_on_floor() and w.velocity.length_squared() < 1.0:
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
	return (world != null and world.in_rock(w.global_position + Vector2(0.0, -24.0))
		and world.in_rock(w.global_position + Vector2(0.0, -40.0)))


## The name of the sound a wizard makes on the ground under them: kind is "step" or "land".
static func ground_sound(w: Wizard, kind: String) -> String:
	return kind + Wizard.STEP_SOUNDS.get(ArenaGen.of(w).biome_name_at(w.global_position.x),
		"step_dirt").trim_prefix("step")


## Flying, in a world with no ground: steered up and down by the keys (or by a brain, through the
## pad), and drifting down at its own pace when nothing is asked.
static func fly(w: Wizard, delta: float) -> void:
	var free := (w.movement_enabled and not WizardStatus.is_held_fast(w) and not w.dead
			and not w.fainted and not w.drawn)
	var ask := 0.0
	if free:
		ask = w.pad.flying_ask()
	var pace := (Wizard.FLY_SPEED * (BodyStates.pace("slowed") if w.slow_time > 0.0 else 1.0)
			* (BodyStates.pace("tangled") if w.tangle_time > 0.0 else 1.0) * (BodyStates.pace("hasted")
			if w.haste_time > 0.0 else 1.0))
	w.velocity.y = move_toward(w.velocity.y, ask * pace if ask != 0.0 else Wizard.FLY_DRIFT,
		Wizard.FLY_ACCEL * delta)


## In the air with nothing under the wizard to push off, and nothing carrying them (not flying, not
## swimming, not riding a wave):
## the sideways speed is then the wizard's own momentum.
static func in_free_air(w: Wizard) -> bool:
	return not w.is_on_floor() and not w.flying and w.swim_time <= 0.0 and w.surf_time <= 0.0


## A wizard faces the way it goes, a person's and a brain's alike, whatever turned it: nobody runs
## backwards. To face a rival it takes a step toward them (it has no other
## way to turn). In the physics tick, so that a record played back turns the wizard on the same
## tick.
static func turn_with_the_walk(w: Wizard) -> void:
	if w.dead:
		return
	if absf(w.velocity.x) > 10.0:
		w.facing = signf(w.velocity.x)
	if in_free_air(w) and not w.casting and not w.bear.reared() and absf(w.pad.sideways()) > 0.3:
		# trying to go the other way in the air: the wizard turns to face it, though the carried speed has
		# not turned yet
		w.facing = signf(w.pad.sideways())
