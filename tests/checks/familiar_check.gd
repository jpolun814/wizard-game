extends Node
## A person's Tab over a familiar's bottle, in the waiting room, goes through the dedicated server: the Tab is
## a recorded read on the input tape (NetInput.read), the server's tick takes it, and the bond is decided there
## and sent back to every machine (Arena.bond, _bonded). This machine joins, stands over a bottle, plays one Tab
## from the tape, and waits for its own ledger to show the familiar. Run as two copies: `netserver` and `join`
## (tools/run_checks.py). A wait is by condition with a cap, never a fixed time.

const WAIT_SECONDS := 80.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const AFTER_TICKS := 120  # ticks after the bond, for a second bond to arrive
# The late-joiner pair (tools/run_checks.py, familiar_check:late): the bonder writes its bond into the run's shared
# folder (WIZARD_SHARED, set by tools/steady.py), and the late copy joins only after it has seen that file written
# after it launched (an older file is from an earlier run). Each copy's own save folder is its own, so it cannot be used.
const BOND_FLAG := "familiar_bonded.txt"
const LATE_DONE := "familiar_late_done.txt"


func _shared(name: String) -> String:
	return OS.get_environment("WIZARD_SHARED").path_join(name)
const WALK_TICKS := 900  # a cap on the walk: a walk that does not arrive fails, it is not waited out


func _ready() -> void:
	await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var launched := Time.get_unix_time_from_system()
	var late := "late" in OS.get_cmdline_user_args()
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	if late:
		await _late_copy(host, launched)
		return
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED never reached the waiting room")
		return
	var wizard := lab.get("player") as Wizard
	var bottle: FamiliarBottle = null
	for node: Node in get_tree().get_nodes_in_group(&"bottles"):
		if node is FamiliarBottle and node.get_parent() == lab:
			bottle = node as FamiliarBottle
			break
	if bottle == null:
		_end("FAILED the waiting room has no familiar bottle to stand over")
		return
	var unsettled := await CheckWait.still(get_tree(), wizard)
	if unsettled != "":
		_end("FAILED %s" % unsettled)
		return
	if wizard.ledger.familiar != "":
		_end("FAILED the wizard already has a familiar before the Tab: '%s'" % wizard.ledger.familiar)
		return
	# walk to the bottle on the tape, as a person does: the server decides the bond from its own copy of the
	# wizard, so a position set here would not be the one it sees. Walks until this wizard's own position
	# (sent back by the server) is over the bottle, with a cap.
	var walked := false
	var still_for := 0  # ticks the wizard has not moved: a wall or a pit in the way, which a jump clears
	var last_x := wizard.global_position.x
	for tick in WALK_TICKS:
		var dx := bottle.global_position.x - wizard.global_position.x
		if absf(dx) < 24.0:
			walked = true
			break
		var step := InputRecord.new()
		step.walk = signf(dx)
		still_for = still_for + 1 if absf(wizard.global_position.x - last_x) < 0.5 else 0
		last_x = wizard.global_position.x
		if still_for >= 20:
			step.jump = true
			still_for = 0
		await _play(wizard, [step])
	if not walked:
		_end("FAILED the wizard did not walk to the bottle in %d ticks: it is at %.0f, the bottle at %.0f"
			% [WALK_TICKS, wizard.global_position.x, bottle.global_position.x])
		return
	var tab := InputRecord.new()
	tab.read = true
	await _play(wizard, [tab, InputRecord.new()])
	var bonded: Variant = await _wait_for(func() -> Variant:
		return true if wizard.ledger.familiar != "" else null)
	if bonded == null:
		_end("FAILED the Tab over a %s bottle did not bond the wizard within %d seconds: the familiar is '%s'"
			% [bottle.school, int(WAIT_SECONDS), wizard.ledger.familiar])
		return
	# one Tab is one bond. A second bond can land after the first (the client's own read and the server's tick
	# both reach the bottle), and an endless lab bottle would hide it, so count what arrived, after a fixed wait.
	for tick in AFTER_TICKS:
		await get_tree().physics_frame
	var bonds := (lab.get("_bonds_done") as Array).size()
	if wizard.ledger.familiar != bottle.school:
		_end("FAILED bonded to '%s', the bottle is '%s'" % [wizard.ledger.familiar, bottle.school])
		return
	if bonds != 1:
		_end("FAILED one Tab bonded %d times on this client (expected 1)" % bonds)
		return
	# the bond, for the late copy to join after; this copy stays until that copy has seen it (or its cap runs out)
	if "with_late" in OS.get_cmdline_user_args():
		_write(_shared(BOND_FLAG), "%s %f" % [bottle.school, Time.get_unix_time_from_system()])
		var heard: Variant = await _wait_file(_shared(LATE_DONE), launched)
		if heard == null:
			_end("FAILED the late copy never reported that it saw the bond")
			return
	_end("PASSED bonds=%d" % bonds)


## The copy that joins after the bond: it waits for the bonder's file, joins, and must find the bonder's
## wizard already holding the familiar (the server's replay to a new machine, Arena._bonds_gone).
func _late_copy(host: MatchHost, launched: float) -> void:
	var said: Variant = await _wait_file(_shared(BOND_FLAG), launched)
	if said == null:
		_end("FAILED the bonder never wrote its bond")
		return
	var school := String(said).split(" ")[0]
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED the late copy never reached the waiting room")
		return
	var seen: Variant = await _wait_for(func() -> Variant:
		for w: Node in get_tree().get_nodes_in_group(&"wizards"):
			if w is Wizard and w != lab.get("player") and (w as Wizard).ledger.familiar == school:
				return true
		return null)
	_write(_shared(LATE_DONE), "saw %s %f" % [school, Time.get_unix_time_from_system()])
	if seen == null:
		_end("FAILED the late joiner does not see the bonder's familiar (%s): the replay did not reach it" % school)
		return
	_end("PASSED late joiner sees %s" % school)


## Waits for a file written after `since` (an older one is from an earlier run). Returns its first word, or null at the cap.
func _wait_file(path: String, since: float) -> Variant:
	var found: Variant = await _wait_for(func() -> Variant:
		if not FileAccess.file_exists(path):
			return null
		var parts := FileAccess.get_file_as_string(path).split(" ")
		if parts.size() < 2 or float(parts[parts.size() - 1]) < since:
			return null
		return parts[0])
	return found


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)


## Plays the records as the wizard's own keys, one a tick, and waits for them to be taken.
func _play(wizard: Wizard, records: Array[InputRecord]) -> void:
	wizard.tape_in = records
	wizard.tape_at = 0
	while wizard.tape_at < records.size():
		await get_tree().physics_frame


func _wait_for(look: Callable) -> Variant:
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


func _end(what: String) -> void:
	print("familiar check: %s" % what)
	get_tree().quit(0 if what.begins_with("PASSED") else 1)
