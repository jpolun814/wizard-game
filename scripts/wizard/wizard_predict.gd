class_name WizardPredict
extends RefCounted

## A person's own wizard on their own machine, when the server drives it (Stage 3, Slice 5 of
## docs/handoff/29_authoritative_server.md). Each frame the keys become a record. The wizard takes
## its step with that record at once, so the person sees their own move without waiting for the
## server; the record is kept until the server says it has applied it, and the last few are sent in
## every packet. When a snapshot arrives the wizard goes back to the server's state, and replays the
## records the server has not applied yet. This is client-side prediction and server reconciliation
## (Gabriel Gambetta:
## https://www.gabrielgambetta.com/client-side-prediction-server-reconciliation.html).

const KEPT := 64  # records kept unapplied at most (a second of play is 60)
const DELTA := 1.0 / 60.0  # the physics step the server and the client both run at
const SNAP_LOG_PX := 0.01  # a correction smaller than this is not logged
# how far apart (px) the server's place and this machine's may be: half an art pixel
const POSITION_ROOM := 0.5
# how fast apart: what would carry the body POSITION_ROOM before the next snapshot (10 px/s)
const VELOCITY_ROOM := POSITION_ROOM / (float(NetSnapshot.SEND_EVERY) * DELTA)
## A timer may differ by a tick (the node that keeps it up is asked at its own moment in the tick),
## and by the dust of counting a tick off a float.
const TIMER_ROOM := DELTA + 0.001
const STAMINA_ROOM := 1.0  # stamina is drawn as a bar; a pace changes only when it is none
# What turns a blow away is the server's to count, by its own ticks, and no step here reads it: it
# is shown as told and never takes the body back.
const SERVERS_OWN: Array[String] = ["grace", "untouchable", "veil_cool"]


## One frame of the person's own wizard: the keys become a record, the step is taken with it,
## and the record is kept (Net sends the kept records to the server each tick).
static func step(w: Wizard, delta: float) -> void:
	# the server's word comes first, inside the tick: the engine moves a body by the length of the
	# physics tick only inside one, so a replay run when the packet arrived (between ticks) moved it by
	# the length of the frame, and the wizard fell behind by the difference at every snapshot
	if w.input_tick > 0:
		# what the body is in after the last tick AND this frame's world (a hole's pull, the snow's slow
		# come after the wizard's own step, as in the server's snapshot, which is taken before a tick)
		w.predicted[w.input_tick] = WizardState.kept(w)
		w.predicted.erase(w.input_tick - KEPT)
	if not w.correction.is_empty():
		var waiting := w.correction
		w.correction = {}
		reconcile(w, waiting["own"], waiting["ack"])
	Net.input_ticks += 1  # the person's count, kept across the scene change (see Net.input_ticks)
	w.input_tick = Net.input_ticks
	var rec := w.keys.record(w.input_tick)
	# the same steps, in the same order, as the server takes them (use_chant_box, then read_hand):
	# the record that is sent is the one this machine shows, so the two stay the same
	w.pad.take(rec)
	WizardHand.use_chant_box(w)
	WizardHand.read_hand(w)
	if w.rage_time > 0.0:
		# (the game draws for them, on the server: this hand does not)
		w.casting = w.net_casting
		w.cast_color = w.net_cast_color
	w.unacked.append(rec)
	while w.unacked.size() > KEPT:
		w.unacked.pop_front()
	WizardStep.tick(w, rec.duplicate(), delta)
	Rewind.keep(w.get_tree(), w.input_tick)


## Whether what this machine has for the body after a record is what the server says of it, near
## enough that the walk the machine has played since is the walk the server will play. Near enough
## is half an art pixel for the place, the speed that would carry the body that far in the time
## between two snapshots, a tick for each timer, and the same for everything else the step reads.
static func agrees(mine: Dictionary, server: Dictionary) -> bool:
	return differing(mine, server).is_empty()


## The names of what differs between this machine's state and the server's by more than the rooms
## above (agrees is none of them). A correction logs them, so a log says what was being taken back.
static func differing(mine: Dictionary, server: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: String in server:
		if not mine.has(key) or key in WizardState.NOT_SETTABLE or key == "world_ticks":
			continue  # (the world's clock is set at a restore: the tick a record runs on moves)
		if key in SERVERS_OWN:
			continue
		var told: Variant = server[key]
		var kept: Variant = mine[key]
		match typeof(told):
			TYPE_FLOAT, TYPE_INT:
				var room := TIMER_ROOM
				if key == "stamina" or key == "max_stamina":
					room = STAMINA_ROOM
				elif key == "wind":
					room = VELOCITY_ROOM  # (a speed, and a slope of the wind in the body's height)
				if absf(float(told) - float(kept)) > room:
					out.append(key)
			TYPE_VECTOR2:
				var room := VELOCITY_ROOM if key == "velocity" else POSITION_ROOM
				if (told as Vector2).distance_to(kept) > room:
					out.append(key)
			_:
				if told != kept:
					out.append(key)
	return out


## The server's state of this wizard after its record `ack` (WizardState.snapshot): the wizard
## goes back to it, the contact is refreshed (the engine sets contact only in a move), and the
## records the server has not applied are replayed with no sound or particles (Wizard.replaying).
## A correction that moved the body is logged (nothing is logged when the body was left alone).
static func reconcile(w: Wizard, own: Dictionary, ack: int) -> void:
	# a fall is the server's word alone, on the wizard's reliable line, which the word of the blow that
	# did it is ahead of (#446): a snapshot can overtake both, and the person's log closes as they fall
	own = own.duplicate()
	own.erase("dead")
	while not w.unacked.is_empty() and w.unacked[0].tick <= ack:
		w.unacked.pop_front()
	for key: String in SERVERS_OWN:
		if own.has(key):
			w.set(key, own[key])  # (the blink after a hit: see WizardShow)
	var before := w.global_position
	if w.predicted.has(ack) and agrees(w.predicted[ack], own):
		# the server and this machine agree about the body after that record, so nothing is taken
		# back and played again (Rocket League does the same: "compare server physics to recorded
		# history", and only a "large difference requires correction", Jared Cone, GDC 2018 slides,
		# https://media.gdcvault.com/gdc2018/presentations/Cone_Jared_It_Is_Rocket.pdf)
		return  # (nothing moved: a gap inside the room is not logged again at every snapshot)
	var differed: Array = differing(w.predicted[ack], own) if w.predicted.has(ack) else ["(none kept)"]
	# the parts' timers come from the record kept for this tick (the packet has none); then the packet
	if w.predicted.has(ack):
		WizardState.restore_parts(w, w.predicted[ack])
	WizardState.restore(w, own)
	WizardStep.refresh_contact(w)
	w.replaying = true
	var casting_now := w.casting
	for index in w.unacked.size():
		var rec: InputRecord = w.unacked[index]
		w.replay_back = w.unacked.size() - 1 - index  # (how far back from now this tick is)
		# (the hand is not played over: each tick is run with whether a stroke was held on it)
		w.casting = w.predicted.get(rec.tick, {}).get("casting", casting_now)
		WizardStep.tick(w, rec.duplicate(), DELTA)
		w.predicted[rec.tick] = WizardState.kept(w)  # (what was kept for these ticks is no longer so)
	w.replaying = false
	w.casting = casting_now
	w.replay_back = 0
	var gap := before.distance_to(w.global_position)
	if gap > SNAP_LOG_PX:
		# (only a body that was moved jumps: resetting at every snapshot threw away a tick of the
		# engine's smoothing 20 times a second)
		w.reset_physics_interpolation()
		print("client: snapped %.2f px at input %d, differed: %s" % [gap, ack,
			", ".join(PackedStringArray(differed))])
		if Net.online() and not Net.is_host() and gap >= POSITION_ROOM:
			Net.rpc_id(1, &"_report_snap", ack, gap,
				", ".join(PackedStringArray(differed)).left(128))
