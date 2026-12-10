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


## One frame of the person's own wizard: the keys become a record, the step is taken with it,
## and the record is kept (Net sends the kept records to the server each tick).
static func step(w: Wizard, delta: float) -> void:
	Net.input_ticks += 1  # the person's count, kept across the scene change (see Net.input_ticks)
	w.input_tick = Net.input_ticks
	var rec := WizardHand.tape_record(w)  # (a check plays a tape; a person plays their keys)
	if rec == null:
		rec = w.keys.record(w.input_tick)
	# the same steps, in the same order, as the server takes them (use_chant_box, then read_hand):
	# the record that is sent is the one this machine shows, so the two stay the same
	w.pad.take(rec)
	WizardHand.use_chant_box(w)
	WizardHand.read_hand(w)
	w.unacked.append(rec)
	while w.unacked.size() > KEPT:
		w.unacked.pop_front()
	WizardStep.tick(w, rec.duplicate(), delta)


## The server's state of this wizard after its record `ack` (WizardState.snapshot): the wizard
## goes back to it, the contact is refreshed (the engine sets contact only in a move), and the
## records the server has not applied are replayed with no sound or particles (Wizard.replaying).
## A correction that moved the body is logged.
static func reconcile(w: Wizard, own: Dictionary, ack: int) -> void:
	while not w.unacked.is_empty() and w.unacked[0].tick <= ack:
		w.unacked.pop_front()
	var before := w.global_position
	WizardState.restore(w, own)
	WizardStep.refresh_contact(w)
	w.replaying = true
	for rec: InputRecord in w.unacked:
		WizardStep.tick(w, rec.duplicate(), DELTA)
	w.replaying = false
	w.reset_physics_interpolation()
	var gap := before.distance_to(w.global_position)
	if gap > SNAP_LOG_PX:
		print("client: snapped %.2f px at input %d" % [gap, ack])
