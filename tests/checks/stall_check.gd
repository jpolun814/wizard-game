extends Node
## A person who joins, takes a seat and touches the book but never finishes loading the world does not hold the match for ever
## (StartHold: dropped after its WAIT_SECONDS). Two copies of the game join a dedicated server: role=good plays on and must see the
## match begin; role=stall says it is not in the world, every frame, and must be dropped by the server.

const WAIT_SECONDS := 80.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"


func _ready() -> void:
	await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_ALWAYS  # (a world held at its start pauses the tree)
	var role := "stall" if "stall" in OS.get_cmdline_user_args() else "good"
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("%s FAILED never reached the waiting room" % role, false)
		return
	lab.call("_on_book_touched", lab.get("player"))
	if role == "stall":
		await _stall()
	else:
		await _play(host)


## The one that plays: its wizard must be in a world, and the match must go on (not stay held).
func _play(host: MatchHost) -> void:
	var our_wizard := func() -> Node:
		var shown: Node = host.current
		if shown == null or shown is Lab:
			return null
		return shown.find_child(WizardNet.name_for(multiplayer.get_unique_id()), true, false)
	var wizard: Node = await _wait_for(our_wizard)
	if wizard == null:
		_end("good FAILED no match began", false)
		return
	# the match is under way once the world is no longer held
	var begun: Variant = await _wait_for(func() -> Variant: return true if not get_tree().paused else null)
	_end("good: the match began" if begun != null else "good FAILED the world stayed held", begun != null)


## The one that never loads: says every frame that it is in no scene, until the server drops it.
func _stall() -> void:
	# (the moment the world says this machine is in it, in the same breath it says it is not: the host reads both together)
	Net.scenes_changed.connect(func() -> void:
		if Net.online() and Net.scene != "":
			Net.rpc(&"_said_scene", ""))
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while Net.online() and limit.time_left > 0.0:
		Net.rpc(&"_said_scene", "")
		await get_tree().process_frame
	_end("stall: dropped by the server" if not Net.online() else "stall FAILED never dropped", not Net.online())


func _wait_for(look: Callable) -> Variant:
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


func _end(what: String, passed: bool) -> void:
	print("stall check: %s" % what)
	print("stall check: %s" % ("PASSED" if passed else "FAILED"))
	get_tree().quit(0 if passed else 1)
