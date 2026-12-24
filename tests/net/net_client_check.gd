extends Node

const LAB_SCENE := "res://scenes/lab.tscn"

var _host: MatchHost


func _ready() -> void:
	Engine.max_fps = 60
	MatchRecorder.silent = true
	_host = MatchHost.new()
	# Match scenes/main.tscn's node path (/root/Main/...) so Godot RPCs resolve identically.
	_host.name = "Main"
	_start.call_deferred()


func _start() -> void:
	get_tree().root.add_child(_host)
	await _run()


func _run() -> void:
	var tree := get_tree()
	if not await _step_connect(tree):
		return
	var lab := await _step_enter_lab(tree)
	if lab == null:
		return
	if not await _step_move_and_cast(tree, lab):
		return
	if not await _step_world(tree, lab):
		return
	if not await _step_sealed_page(tree):
		return
	await _step_disconnect(tree)


func _step_connect(tree: SceneTree) -> bool:
	var err := Net.join("127.0.0.1")
	if err != OK:
		_finish("Net.join failed with error %d" % err)
		return false
	var joined := await _wait_until(tree, 600, func() -> bool:
		return Net.online() and Net.seat_of(Net.my_id()) >= 0)
	if not joined:
		_finish("timed out waiting for auth and seat assignment")
		return false
	if not Net.server_drives:
		_finish("expected Net.server_drives == true on --netserver connection")
		return false
	print("NET_STEP OK connect seat=%d peer=%d" % [Net.seat_of(Net.my_id()), Net.my_id()])
	return true


func _step_enter_lab(tree: SceneTree) -> Lab:
	_host.go(LAB_SCENE)
	var in_lab := await _wait_until(tree, 600, func() -> bool:
		return _host.current is Lab and _own_wizard() != null)
	if not in_lab:
		_finish("timed out entering Lab or spawning client wizard")
		return null
	var began := Time.get_ticks_msec()
	var frames := Engine.get_process_frames()
	var got_snap := await _wait_until(tree, 300, func() -> bool:
		return Net.acked > 0)
	if not got_snap:
		_finish("no snapshot ack received in Lab " + _ack_report(began, frames))
		return null
	var own := _own_wizard()
	print("NET_STEP OK lab start_x=%.1f ack=%d" % [own.global_position.x, Net.acked])
	return _host.current as Lab


func _step_move_and_cast(tree: SceneTree, lab: Lab) -> bool:
	var own := _own_wizard()
	var start_x := own.global_position.x
	var start_ack := Net.acked
	Input.action_press("move_right")
	for _i in 30:
		await tree.physics_frame
	Input.action_release("move_right")
	for _i in 20:
		await tree.physics_frame
	own = _own_wizard()
	if own == null or not own.global_position.is_finite():
		_finish("client wizard invalid after movement")
		return false
	if own.global_position.x <= start_x + 20.0:
		_finish("client wizard did not move right (%.1f -> %.1f)" % [
			start_x, own.global_position.x
		])
		return false
	var acked_move := await _wait_until(tree, 120, func() -> bool:
		return Net.acked > start_ack)
	if not acked_move:
		_finish("Net.acked did not advance (%d -> %d)" % [start_ack, Net.acked])
		return false
	print("NET_STEP OK move x=%.1f->%.1f ack=%d->%d" % [
		start_x, own.global_position.x, start_ack, Net.acked
	])

	if not own.ledger.knows_spell("Ignite"):
		own.ledger.learn("Ignite")
	var cast_info := {
		"scale": 1.0,
		"accuracy": 0.96,
		"gem": own.center() + Vector2(16.0, -8.0),
	}
	lab.casting.by_person("Ignite", "directional", own.center(), 0.0, cast_info)
	if own.last_spell != "Ignite":
		_finish("expected client own.last_spell == 'Ignite' (got '%s')" % own.last_spell)
		return false
	for _i in 20:
		await tree.physics_frame
	print("NET_STEP OK cast")
	return true


func _step_world(tree: SceneTree, lab: Lab) -> bool:
	var ack_before_world := Net.acked
	lab.rpc_id(1, &"_tune", 7)
	lab.rpc_id(1, &"_stepped_in", 1.0)
	var entered_world := await _wait_for_world(tree, 2400)
	if not entered_world:
		_finish("timed out waiting for World after _stepped_in (current=%s)" % str(_host.current))
		return false
	for _i in 30:
		await tree.physics_frame
	var world_own := _own_wizard()
	if world_own == null or not world_own.global_position.is_finite():
		_finish("client wizard missing or non-finite in World")
		return false
	var world_start_x := world_own.global_position.x
	Input.action_press("move_right")
	for _i in 20:
		await tree.physics_frame
	Input.action_release("move_right")
	for _i in 15:
		await tree.physics_frame
	world_own = _own_wizard()
	if world_own == null or not world_own.global_position.is_finite():
		_finish("client wizard invalid after moving in World")
		return false
	if world_own.global_position.x <= world_start_x + 5.0:
		_finish("client wizard did not move in World (%.1f -> %.1f)" % [
			world_start_x, world_own.global_position.x
		])
		return false
	if Net.acked <= ack_before_world:
		_finish("Net.acked did not advance in World (%d -> %d)" % [ack_before_world, Net.acked])
		return false
	print("NET_STEP OK world ack=%d->%d x=%.1f->%.1f" % [
		ack_before_world, Net.acked, world_start_x, world_own.global_position.x
	])
	return true


## A page is read by standing under it and pressing Tab, which the server reads in the record of the
## tick. A client that names a page itself, wherever its wizard stands, is given nothing (#266).
func _step_sealed_page(tree: SceneTree) -> bool:
	var world_own := _own_wizard()
	var ver_before := world_own.ledger.version
	for pickup: PagePickup in _pages_by_distance(tree):
		if not pickup.is_under(world_own):
			(_host.current as World).rpc_id(1, &"_ask_to_read", String(pickup.name))
	await _wait_until(tree, 60, func() -> bool: return _own_wizard().ledger.version > ver_before)
	if _own_wizard().ledger.version > ver_before:
		_finish("the server gave a client pages its wizard does not stand under")
		return false
	if not await _walk_and_read(tree, ver_before):
		_finish("client ledger did not update after walking to a page and pressing Tab")
		return false
	print("NET_STEP OK sealed_page ledger_v=%d->%d" % [ver_before, _own_wizard().ledger.version])
	return true


## The sealed pages this client's wizard has not read, the nearest first.
func _pages_by_distance(tree: SceneTree) -> Array[PagePickup]:
	var own := _own_wizard()
	var out: Array[PagePickup] = []
	for pickup: PagePickup in tree.get_nodes_in_group("pages"):
		if not pickup is FamiliarBell and pickup.sealed != "" and pickup.gives(own.ledger):
			out.append(pickup)
	out.sort_custom(func(a: PagePickup, b: PagePickup) -> bool:
		return (a.global_position.distance_squared_to(own.global_position)
			< b.global_position.distance_squared_to(own.global_position)))
	return out


## Walks with the keys to the nearest page, jumping where the ground is in the way, and presses Tab
## under it. (A rival may read it first, so the nearest is asked for again as it goes.)
func _walk_and_read(tree: SceneTree, ver_before: int) -> bool:
	var read := false
	for tick in 900:
		var own := _own_wizard()
		var pages := _pages_by_distance(tree)
		read = own.ledger.version > ver_before
		if read or pages.is_empty() or own.dead:
			break
		var under := pages[0].is_under(own)
		var off := pages[0].global_position.x - own.global_position.x
		for way: Array in [["move_right", off > 0.0 and not under],
				["move_left", off < 0.0 and not under],
				["jump", own.is_on_wall() and tick % 30 < 15], ["book", under and tick % 30 < 15]]:
			if way[1]:
				Input.action_press(way[0])
			else:
				Input.action_release(way[0])
		await tree.physics_frame
	for action: String in ["move_right", "move_left", "jump", "book"]:
		Input.action_release(action)
	return read


func _step_disconnect(tree: SceneTree) -> void:
	Net.leave()
	for _i in 10:
		await tree.physics_frame
	if Net.online():
		_finish("Net.online() stayed true after Net.leave()")
		return
	print("NET_CHECK PASS")
	tree.quit(0)


func _wait_for_world(tree: SceneTree, max_ticks: int) -> bool:
	for _i in max_ticks:
		await tree.physics_frame
		# (the world is the current screen from the first frame of its building: see WorldBuild.done)
		var world := _host.current as World
		if world != null and world.building.done and not tree.paused:
			return true
	return false


func _own_wizard() -> Wizard:
	if _host.current == null:
		return null
	return _host.current.get_node_or_null(NodePath(WizardNet.name_for(Net.my_id()))) as Wizard


func _wait_until(tree: SceneTree, max_ticks: int, pred: Callable) -> bool:
	for _i in max_ticks:
		if pred.call():
			return true
		await tree.physics_frame
	return bool(pred.call())


## What the client saw while no ack came: how long it really waited, whether it is still connected,
## and whether any snapshot reached it. It tells a client that was dropped or starved from a server
## that never answered.
func _ack_report(began_msec: int, began_frame: int) -> String:
	var own := _own_wizard()
	return "(%d ms, %d frames, online %s, snapshots %s, %s records unapplied)" % [
		Time.get_ticks_msec() - began_msec, Engine.get_process_frames() - began_frame,
		Net.online(), not Net.snaps.at_delay().is_empty(),
		str(own.unacked.size()) if own != null else "no wizard, so unknown"]


func _finish(error_msg: String) -> void:
	push_error("NET_CHECK FAIL: " + error_msg)
	print("NET_CHECK FAIL: " + error_msg)
	if Net.online():
		Net.leave()
	get_tree().quit(1)
