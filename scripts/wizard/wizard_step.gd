class_name WizardStep
extends RefCounted

## One tick of a wizard's movement, as one function, so that the body, the server, client
## prediction and replay all run the same steps. Stage 3 of
## docs/handoff/29_authoritative_server.md depends on it: a replay of unacknowledged inputs is
## just this function called again.
##
## Before the tick the body has its record (from a person's keys, a brain, or a replay);
## this function takes the record it is given into the pad, so the caller can pass any record.
## What is NOT in this function, and stays in Wizard._physics_process: the eyes, the hand
## (strokes), the chant box, the brain's thinking and the watch. Those do not move the body's own
## state.
##
## A replay sets `Wizard.replaying`, and then what was seen or heard when the tick was first
## played is skipped: sound, particles and an animation begun (they would come once per replayed
## tick). Whatever shows one asks that flag. Stamina, spending, timers and every other field of the
## body still change, because they are the predicted state.


## Runs one tick of movement with `record` as the wizard's request for it.
static func tick(w: Wizard, record: InputRecord, delta: float) -> void:
	if w.replaying:
		World.count_tick(w.get_tree())  # (the world's clock goes on first, as in a live tick)
		MountainGale.blow_on(w)
		for mover: Node in w.get_tree().get_nodes_in_group("movers"):
			mover.place_at(World.seconds_of(w.get_tree()))
	w.pad.take(record)
	FormBody.settle(w)  # (ended by a blow in a physics callback since the last tick)
	WizardBody.tick_timers(w, delta)
	WizardMotion.fall(w, delta)
	var can_move := (w.movement_enabled and not WizardStatus.is_held_fast(w) and not w.dead
		and not w.fainted)
	w.vine.tick(delta)
	if can_move and w.is_on_floor() and w.pad.drops():
		w.drop_time = 0.3  # the drop lasts 0.3 s: the wizard passes through a wooden platform
	w.drop_time -= delta
	w.set_collision_mask_value(5, w.drop_time <= 0.0)
	if can_move and w.vine.climb():
		w.air_vx = 0.0  # hanging on a vine there is no sideways speed to carry
		w.placed_at = w.global_position  # (the vine moved the wizard itself)
	else:
		WizardMotion.steer(w, delta, can_move)
		WizardMotion.shoved(w, delta, can_move)
		WizardMotion.move_on(w, delta)
		WizardRescue.fall_out(w)
	WizardMotion.turn_with_the_walk(w)
	# (what is round a body reaches it on a vine too)
	if w.replaying:
		# the world's pulls (a black hole) do not run in a replay: they are asked again, each tick, after
		# the step as the node's own turn comes after the wizard's
		# (each node is asked as it was on the tick played over: see Rewind)
		var played := w.input_tick - w.replay_back
		for puller: Node in w.get_tree().get_nodes_in_group("pullers"):
			if Rewind.at(puller, played):
				var force: Vector2 = puller.pull_on(w)
				if force != Vector2.ZERO:
					w.pull(force, delta)
			Rewind.back(puller)
		for toucher: Node in w.get_tree().get_nodes_in_group("touchers"):
			if Rewind.at(toucher, played):
				toucher.touch(w)
			Rewind.back(toucher)
		# (the engine counts the conditions down in its own step, after the wizard's, and a replay
		# takes none: counted here, at the end, the tick sees the same time left as it did live)
		w.status.advance(delta)
	else:
		# the touchers' effects on this body go in the same place on a live tick and on a replayed
		# one: a toucher that did them in its own physics step landed a tick apart from the replay
		# (issue #3).
		for toucher: Node in w.get_tree().get_nodes_in_group("touchers"):
			toucher.touch(w)
	FormBody.settle(w)  # (ended inside this tick)
	w.pad.end_tick()


## After a restore to an earlier state the body's contact with the ground and walls is whatever it
## was before the restore: the engine sets it only in a move, and the first tick of a replay reads
## it before it moves. This runs one slide with no velocity to refresh that contact, then puts the
## velocity back. (A slide can still push the body out of an overlap; the replay's exact bar is
## what shows whether it does.) Believed to be the usual approach in rollback addons (netfox);
## NOT yet checked against its source.
static func refresh_contact(w: Wizard) -> void:
	var was := w.velocity
	var at := w.global_position
	w.velocity = Vector2.ZERO
	w.move_and_slide()
	w.velocity = was
	w.global_position = at  # (the slide's own push and floor snap are not part of the replay)
