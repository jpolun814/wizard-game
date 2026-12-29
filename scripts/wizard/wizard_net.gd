class_name WizardNet
extends RefCounted

## What another machine sees of a wizard, and the machine that drives it: who plays it, what it is
## called on the network, what it is sent as, and the likeness that follows it on the other
## machines.

## Each function takes the wizard it is about (`w`) first. These were Wizard's own methods; the
## replication rules are unchanged.

const STROKE_STEP := 8.0  # the points of a stroke the other machines are sent are this far apart


## The uniform name a seat's wizard has in a match or room, identical for humans and AI (#475).
static func name_for_seat(seat: int) -> String:
	return "Seat%d" % seat


## The name a person's wizard has in a network game: their uniform `Seat<k>` name.
static func name_for(peer_id: int) -> String:
	return name_for_seat(maxi(Net.seat_of(peer_id), 0))


## True for the wizard this machine's person plays: the keys and the mouse drive it, and the camera,
## book and bar are its.
static func is_person(w: Wizard) -> bool:
	if w.brain != null:
		return false
	# a person's wizard is named by its peer id; the one with no peer id (the arena's own) is this
	# machine's when this machine drives it. Same answer as before --netserver, where the server drives
	# every person's wizard and so cannot be the arena's own one.
	return is_mine(w) if w.peer != 0 else w.is_multiplayer_authority()


## True for the wizard this machine's person plays, whoever drives it: under --netserver the server
## drives it, and this machine predicts it (see WizardPredict).
static func is_mine(w: Wizard) -> bool:
	return w.brain == null and w.peer != 0 and w.peer == Net.my_id()


## True for a person's wizard on the dedicated server, which takes a whole step for each of their
## records that is due: none, one or several in a tick (see `WizardHand.serve`). Their shadow has no
## records: it takes its own ticks.
static func runs_on_records(w: Wizard) -> bool:
	return (Net.dedicated and w.brain == null and w.peer != 0 and w.is_multiplayer_authority()
		and not w is ShadowSelf)


## True on a client when `w` is an out-of-sight likeness whose position is stale (#308).
static func hidden_likeness(w: Wizard) -> bool:
	return w != null and w.is_likeness() and w.out_of_sight


## A wizard's center, or the server's authoritative cast origin when the wizard is hidden (#308).
static func cast_origin(w: Wizard, origin: Vector2) -> Vector2:
	return origin if hidden_likeness(w) else w.center()


## True while the wizard stands on something. A likeness is not moved by physics here, so it says
## what its own machine says.
static func stands(w: Wizard) -> bool:
	return w.marks & Wizard.GROUNDED != 0 if w.is_likeness() else w.is_on_floor()


## What chance does to this wizard (see Dice).
static func dice(w: Wizard) -> RandomNumberGenerator:
	if w.dice_rng == null or w.dice_of != Dice.at(w).begun:
		w.dice_rng = Dice.at(w).of(["wizard", String(w.name)])
		w.dice_of = Dice.at(w).begun
	return w.dice_rng


## Shows this wizard to the other machines in the same scene: a MultiplayerSynchronizer sends what
## they need to draw it from the
## machine that drives it, many times a second. Things that change now and then are sent only when
## they change.
static func share(w: Wizard) -> void:
	var config := SceneReplicationConfig.new()
	# (under the dedicated server a rival's stamina is private: Insight asks, see RevealNet)
	var always := ["net_position", "net_velocity", "net_facing", "stamina", "max_stamina",
		"net_cast_color", "net_casting"]
	if Net.online():
		always.erase("stamina")
		always.erase("max_stamina")
	for property: String in always:
		config.add_property(NodePath(".:" + property))
		config.property_set_replication_mode(NodePath(".:" + property),
			SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	for property in ["dead", "fainted", "shown_anim", "shown_stroke", "marks", "shown_states",
		"gone", "modulate", "look", "shown_words", "look_dir", "veil"]:
		config.add_property(NodePath(".:" + property))
		config.property_set_replication_mode(NodePath(".:" + property),
			SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.root_path = NodePath("..")
	sync.replication_config = config
	# nothing is sent to a machine that has not got this scene yet, and under the dedicated server
	# nothing of a wizard that machine's person could not see (see Interest)
	# (a person's own wizard stays in the sync: the rpcs to their machine go through the node)
	sync.visibility_update_mode = MultiplayerSynchronizer.VISIBILITY_PROCESS_PHYSICS
	sync.add_visibility_filter(
		func(peer: int) -> bool: return Net.is_here(peer) and Net.interest.tells(peer, w))
	Net.scenes_changed.connect(sync.update_visibility)
	# a node added later does not take its parent's driver by itself
	sync.set_multiplayer_authority(w.get_multiplayer_authority())
	w.add_child(sync)
	sync.update_visibility()


## Re-evaluates every shared wizard's synchronizer visibility filter right after Interest.refresh()
## so Godot's replication matches snap["shown"] on the same physics tick (#308).
static func update_visibility(arena: Arena) -> void:
	for node in arena.get_tree().get_nodes_in_group("wizards"):
		var w := node as Wizard
		if w == null:
			continue
		var sync := w.get_node_or_null("Sync") as MultiplayerSynchronizer
		if sync != null:
			sync.update_visibility()


## On the machine that drives the wizard: what the others are sent (see share).
static func tell_others(w: Wizard) -> void:
	w.net_position = w.global_position
	w.net_velocity = w.velocity
	w.net_facing = w.facing
	w.net_casting = w.casting
	w.net_cast_color = w.cast_color
	w.marks = (
		(Wizard.FROZEN if w.is_frozen() else 0)
		| (Wizard.SHIELDED if WizardStatus.has_shield(w) else 0)
		| (Wizard.OBSIDIAN if w.obsidian_time > 0.0 else 0)
		| (Wizard.STUCK if w.stuck_time > 0.0 else 0)
		| (Wizard.GROUNDED if w.is_on_floor() else 0)
		| (Wizard.ROOTED if WizardStatus.is_rooted(w) else 0)
		| (Wizard.SLOWED if WizardStatus.is_slowed(w) else 0)
		| (Wizard.FADED if w.fade_time > 0.0 else 0)
		| (Wizard.VEILED if w.veil > 0 else 0)
		| (Wizard.WILD if w.bear.on else 0)
		| (Wizard.GOLEM if w.golem.shown else 0)
		| (Wizard.WET if w.wet_time > 0.0 else 0)
		| (Wizard.BURNING if w.burning_time > 0.0 else 0)
		| (Wizard.OILED if w.oiled_time > 0.0 else 0)
		| SelfMending.marks_of(w))
	# (only a likeness reads these, and writing them out looks through everything a wizard can be in,
	# so it is not done while there is no other machine to have one)
	if Net.online():
		w.shown_states = shown_states_of(w)
	if w.brain != null:
		w.shown_stroke = w.pen.so_far()
	elif Net.dedicated:
		# a person's stroke, read here by the server, is shown to everyone who sees them draw it
		var hand := WizardHand.hand_of(w)
		w.shown_stroke = thinned(hand.stroke()) if hand != null else PackedVector2Array()


## What the other machines are sent of this wizard's status bubbles: every state it is in, with its
## seconds left rounded to a tenth (so a clock is sent when it moves a tenth, not every frame). A
## curse is left out: it is drawn only for its caster and the hexed one (see StatusBubbles), and a
## synchronizer cannot pick who gets a key.
static func shown_states_of(w: Wizard) -> Dictionary:
	var out := {}
	var now := w.bubbles.states()
	for name: String in now:
		if name == "hexed":
			continue
		var seconds := float(now[name])
		out[name] = snappedf(seconds, 0.1) if seconds > 0.0 and seconds < 1.0e8 else -1.0
	return out


## A stroke with its points at least STROKE_STEP apart, which is all a likeness needs to draw it: a
## long stroke is sent every few ticks, and its end is where the pointer is now.
static func thinned(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in points:
		if out.is_empty() or point.distance_to(out[out.size() - 1]) >= STROKE_STEP:
			out.append(point)
	if not points.is_empty() and out[out.size() - 1] != points[points.size() - 1]:
		out.append(points[points.size() - 1])
	return out


## A likeness glides to where its wizard is, or jumps there when it went far at once, and falls when
## its wizard does.
static func follow(w: Wizard) -> void:
	w.bear.follow(w.marks & Wizard.WILD != 0)
	w.golem.follow(w.marks & Wizard.GOLEM != 0)
	w.velocity = w.net_velocity  # (what its animation reads)
	w.facing = w.net_facing
	w.casting = w.net_casting
	if w.global_position.distance_to(w.net_position) > Wizard.SNAP:
		w.global_position = w.net_position
		w.reset_physics_interpolation()
	else:
		w.global_position = w.global_position.lerp(w.net_position, Wizard.GLIDE)
	if w.dead:
		WizardBody.pass_away(w)
	w.queue_redraw()
	w.barrier.show_for(1.0 if WizardStatus.has_shield(w) else 0.0)
	SelfMending.follow(w)
