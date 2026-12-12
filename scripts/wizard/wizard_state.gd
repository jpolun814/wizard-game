class_name WizardState
extends RefCounted

## The state of a wizard's body that movement reads and changes, as plain data: what the server
## sends a client as the truth of its own wizard, what a client keeps for each tick it predicts, and
## what a replay sets back (Stage 3, Slices 1 and 5 of docs/handoff/29_authoritative_server.md). The
## list is the predicted-state list in that chapter; the movement replay probe checks it.

## The keys of a snapshot that a restore cannot set: contact with the ground and walls comes from
## the body's last move, and the engine gives no way to set it. A restore leaves them as the body
## has them; WizardStep.refresh_contact then refreshes them.
const NOT_SETTABLE := ["on_floor", "on_wall", "floor_normal"]


## The state as a dictionary of plain values (vectors, numbers, flags, arrays).
static func snapshot(w: Wizard) -> Dictionary:
	return {
		"position": w.global_position,
		"velocity": w.velocity,
		"on_floor": w.is_on_floor(),
		"on_wall": w.is_on_wall(),
		"floor_normal": w.get_floor_normal(),
		"air_vx": w.air_vx,
		"shove": w.shove,
		"slide": w.slide,
		"coyote": w.coyote,
		"jump_buffer": w.jump_buffer,
		"jump_strength": w.jump_strength,
		"air_jump_ready": w.air_jump_ready,
		"air_jump_time": w.air_jump_time,
		"stamina": w.stamina,
		"placed_at": w.placed_at,
		"stepping": w.stepping,
		"launched": w.launched,
		"drop_time": w.drop_time,
		"step": w.step,
		"swim_time": w.swim_time,
		"sink_time": w.sink_time,
		"tangle_time": w.tangle_time,
		"surf_time": w.surf_time,
		"grace": w.grace,
		"source_grace": w.source_grace.duplicate(),
		"facing": w.facing,
		"flying": w.flying,
		"fly_box": w.fly_box,
		"fainted": w.fainted,
		"faint_left": w.faint_left,
		"dead": w.dead,
		"drawn": w.drawn,
		"max_stamina": w.max_stamina,
		"infinite_time": w.infinite_time,
		"firm": w.firm,
		"firm_for": w.firm_for,
		"wedged": w.wedged,
		"was_last": w.was_last,
		"since_spend": w.since_spend,
		"veil_cool": w.veil_cool,
		"surf_dir": w.surf_dir,
		"feather_time": w.feather_time,
		"feather_motes": w.feather_motes,
		"rock_about": w.rock_about,
		"rock_look": w.rock_look,
		"rage_time": w.rage_time,
		"shield_time": w.shield_time,
		"rocket_time": w.rocket_time,
		"fear_time": w.fear_time,
		"wind": w.wind,
		# what a spell did to the body, which the server decides (see SpellTargets.decides)
		"frozen_time": w.frozen_time,
		"root_time": w.root_time,
		"wet_time": w.wet_time,
		"burning_time": w.burning_time,
		"oiled_time": w.oiled_time,
		# what slows or quickens the walk (WizardMotion.walking_speed reads them): a pond slows whoever
		# wades in it, and only the server puts that on a person
		"slow_time": w.slow_time,
		"haste_time": w.haste_time,
		"obsidian_time": w.obsidian_time,
		"daze_time": w.daze_time,
		"stuck_time": w.stuck_time,
		"bear_on": w.bear.on,  # (the shape changes the pace and the jump, and a machine that does not
		"world_ticks": World.ticks_of(w.get_tree()),  # (what moves in it moves by this clock)
		"golem_on": w.golem.on,  # follow its own copy has to be told)
		# who the wizard is made to flee from (Fight or Flight), by name: a wizard cannot go in a packet
		"afraid_of": String(w.afraid_of.name) if is_instance_valid(w.afraid_of) else "",
	}


## Sets the body back to a snapshot: every field that can be set, by its name (`position` is the
## body's global position). Contact is left alone (see NOT_SETTABLE).
static func restore(w: Wizard, snap: Dictionary) -> void:
	for key: String in snap:
		if key in NOT_SETTABLE:
			continue
		if key == "position":
			w.global_position = snap[key]
		elif key == "bear_on":
			w.bear.follow(snap[key])
		elif key == "world_ticks":
			World.set_ticks(w.get_tree(), int(snap[key]))
		elif key == "golem_on":
			w.golem.follow(snap[key])
		elif key == "afraid_of":
			var scene := w.get_parent()
			w.afraid_of = (scene.get_node_or_null(NodePath(String(snap[key]))) as Wizard
				if scene != null else null)
		else:
			w.set(key, snap[key])
