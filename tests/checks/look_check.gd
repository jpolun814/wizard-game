extends Node
## A joined person's wizard in the waiting room wears the look they chose, on every other machine (issue #30). Three copies
## (tools/run_checks.py): the server (`netserver`), `join chooser` and `join watcher`. The chooser sets a look that is not the
## default, then joins. The watcher waits until the chooser's likeness is standing in the room, then waits for it to settle and
## checks its look is the one chosen. A likeness made before the chooser's look reached the watcher used to keep a random look.
## Waits are by condition with a cap, never a fixed time.

const WAIT_SECONDS := 90.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const SETTLE_FRAMES := 120  # frames a likeness must keep the same look before the watcher judges it
const CHOSEN_SEED := 4242  # the look the chooser picks: a valid look made of parts, not the default


func _ready() -> void:
	await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var chooser := "chooser" in args
	var chosen := PartsLook.seeded_look(CHOSEN_SEED)
	if chooser:
		GameSettings.set_value("look", chosen)
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED never reached the waiting room")
		return
	if chooser:
		_end("PASSED chooser stood in the room; the watcher judges")
		return
	# (held by peer id, not by node: the room is built again when the roster changes, and a node kept from before is freed)
	var chooser_peer: Variant = await _wait_for(func() -> Variant: return _other_person(lab))
	if chooser_peer == null:
		_end("FAILED the chooser's likeness never stood in the waiting room")
		return
	var seen := ""
	var still := 0
	for frame in SETTLE_FRAMES:
		await get_tree().process_frame
		var likeness := _likeness_of(chooser_peer)
		if likeness == null:
			continue
		if likeness.look != seen:
			seen = likeness.look
			still = 0
		else:
			still += 1
	if seen != chosen:
		_end("FAILED the chooser's likeness wears a look other than the one chosen (it is not %s)" % chosen.left(24))
		return
	_end("PASSED the chooser's likeness wears the look chosen")


## The peer id of a likeness of a person other than this one and the server (peer 1), standing in the room.
func _other_person(lab: Node) -> Variant:
	for node: Node in get_tree().get_nodes_in_group(&"wizards"):
		var wizard := node as Wizard
		if (wizard != null and wizard.get_parent() == lab and wizard.human and wizard.is_likeness()
				and wizard.peer > 1 and wizard.peer != multiplayer.get_unique_id()):
			return wizard.peer
	return null


## The likeness of a peer standing in the room now, or null while there is none.
func _likeness_of(peer: int) -> Wizard:
	for node: Node in get_tree().get_nodes_in_group(&"wizards"):
		var wizard := node as Wizard
		if wizard != null and wizard.peer == peer and wizard.is_inside_tree():
			return wizard
	return null


func _wait_for(look: Callable) -> Variant:
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


func _end(what: String) -> void:
	print("look check: %s" % what)
	get_tree().quit(0 if what.begins_with("PASSED") else 1)
