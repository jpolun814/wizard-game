class_name WizardState
extends RefCounted

## The state of a wizard's body that movement reads and changes, as plain data: what the server
## sends a client as the truth of its own wizard, what a client keeps for each tick it predicts, and
## what a replay sets back (Stage 3, Slices 1 and 5 of docs/handoff/29_authoritative_server.md). The
## list is the predicted-state list in that chapter; no test checks it now.

## The keys of a snapshot that a restore cannot set: contact with the ground and walls comes from
## the body's last move, and the engine gives no way to set it. A restore leaves them as the body
## has them; WizardStep.refresh_contact then refreshes them.
const NOT_SETTABLE := ["on_floor", "on_wall", "floor_normal"]

## The parts of the body that keep timers of their own (each part's timers() and set_timers()).
## They are not in the packet (snapshot): a correction sets them back from the record each tick
## kept (kept()), so the server's packet and the comparison stay as they are.
const PARTS := {
	"lungs": "lungs",
	"safe_place": "safe_place",
	"mending": "mending",
	"punch": "punch",
	"wild_shape": "bear",
	"golem": "golem",
	"coating": "coat",
	"vine_hold": "vine",
}


## The state as a dictionary of plain values (vectors, numbers, flags, arrays).
static func snapshot(w: Wizard) -> Dictionary:
	# (a shape ended since its last tick has its wizard put where they fit before anyone is told)
	FormBody.settle(w)
	var mend := w.mending.timers()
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
		"untouchable": w.untouchable,
		"facing": w.facing,
		"flying": w.flying,
		"fly_box": w.fly_box,
		"fainted": w.fainted,
		"asleep": w.asleep,
		# a heal over time, which a chant or a drawing begins on the server alone
		"mend_kind": w.mending.kind,
		"mend_left": mend["left"],
		"mend_rate": mend["rate"],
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
		"rocket_level": w.rocket_level,  # (the drive the time is read with)
		"deep_breath_time": w.deep_breath_time,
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


## What is kept for one tick: the snapshot, plus each part's timers as "part.field" keys (the
## replay and the correction use it).
static func kept(w: Wizard) -> Dictionary:
	var out := snapshot(w)
	out["casting"] = w.casting  # (the hand's, this machine's own: not in the packet; see reconcile)
	for part: String in PARTS:
		var timers: Dictionary = w.get(PARTS[part]).timers()
		for field: String in timers:
			out["%s.%s" % [part, field]] = timers[field]
	return out


## Sets the body back to a snapshot: every field that can be set, by its name (`position` is the
## body's global position). Contact is left alone (see NOT_SETTABLE). Arrays and dictionaries are
## copied, so a later tick never writes into the snapshot's own containers.
static func restore(w: Wizard, snap: Dictionary) -> void:
	for key: String in snap:
		if key in NOT_SETTABLE or "." in key:
			continue
		if key == "position":
			w.global_position = snap[key]
		elif key == "bear_on":
			w.bear.follow(snap[key])
		elif key == "world_ticks":
			World.set_ticks(w.get_tree(), int(snap[key]))
		elif key == "golem_on":
			w.golem.follow(snap[key])
		elif key == "mend_kind":
			w.mending.follow(snap[key], snap["mend_left"], snap["mend_rate"])
		elif key in ["mend_left", "mend_rate"]:
			pass  # (read with mend_kind)
		elif key == "afraid_of":
			var scene := w.get_parent()
			w.afraid_of = (scene.get_node_or_null(NodePath(String(snap[key]))) as Wizard
				if scene != null else null)
		else:
			var value: Variant = snap[key]
			if value is Array or value is Dictionary:
				value = value.duplicate(true)
			w.set(key, value)
	restore_parts(w, snap)


## Sets back the parts' timers that a kept record has (its "part.field" keys). A packet has
## none, so this leaves them alone.
static func restore_parts(w: Wizard, snap: Dictionary) -> void:
	var parts := {}
	for key: String in snap:
		if "." in key:
			var bits := key.split(".")
			if not parts.has(bits[0]):
				parts[bits[0]] = {}
			parts[bits[0]][bits[1]] = snap[key]
	for part: String in parts:
		w.get(PARTS[part]).set_timers(parts[part])
