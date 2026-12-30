extends Node

## One run of the network check, on the machine NET_CHECK_ROLE says (tools/test.py, run_net):
## nothing for the person joined to a dedicated server, "host" and "friend" for a game between
## friends. Whoever joins leaves the waiting room as a player does and comes back to it.

const LAB_SCENE := "res://scenes/lab.tscn"

var _host: MatchHost
var _role := OS.get_environment("NET_CHECK_ROLE")


func _ready() -> void:
	Engine.max_fps = 60
	MatchRecorder.silent = true
	_host = MatchHost.new()
	# Match scenes/main.tscn's node path (/root/Main/...) so Godot RPCs resolve identically.
	_host.name = "Main"
	# why a game was lost, for a failure that finds this machine back at the menu
	Net.disconnected.connect(func(reason: String) -> void:
		print("NET_CHECK disconnected: %s" % reason))
	_start.call_deferred()


func _start() -> void:
	get_tree().root.add_child(_host)
	await _run()


func _run() -> void:
	match _role:
		"seat_shift_leave":
			await _run_seat_shift_leave(get_tree())
		"seat_shift_stay":
			await _run_seat_shift_stay(get_tree())
		"world_pair":
			await _run_world_pair(get_tree())
		_:
			await _run_person(get_tree())


## Live 2-client World check (#475 Phase E): both clients enter World 1 together, verify uniform
## Seat<k> naming, Reveal/ask_insight safety (no leaked rival stamina), live telemetry, and clean
## disconnect.
func _run_world_pair(tree: SceneTree) -> void:
	var lab := await _join_the_room(tree)
	if lab == null:
		return
	var other_name := "Seat1" if Net.my_seat == 0 else "Seat0"
	var saw_other := await _wait_until(tree, 900, func() -> bool:
		return lab.get_node_or_null(NodePath(other_name)) is Wizard)
	if not saw_other:
		_finish("world_pair never saw %s in Lab (my_seat=%d)" % [other_name, Net.my_seat])
		return
	print("NET_STEP OK world_pair lab saw %s (my_seat=%d)" % [other_name, Net.my_seat])
	if not await _enter_world(tree, lab):
		return
	var world := _host.current as World
	var reveal := world.get_node_or_null(^"Reveal") as RevealNet
	if reveal == null:
		_finish("world_pair missing Reveal node in World 1")
		return
	reveal.ask_insight.rpc_id(1, other_name, world.player.center())
	var got_tel := await _wait_until(tree, 240, func() -> bool:
		return Net.telemetry_received)
	if not got_tel:
		_finish("world_pair never received _telemetry_ping in World 1")
		return
	for node: Node in world.get_children():
		if String(node.name).begins_with("@Seat"):
			_finish("auto-renamed ghost node found in World 1: %s" % String(node.name))
			return
	print("NET_STEP OK world_pair world1 seat=%d reveal+telemetry OK" % Net.my_seat)
	await _step_disconnect(tree)


## First client of the 2-client seat-shift check: enters Lab as Seat0, waits to see Seat1, leaves.
func _run_seat_shift_leave(tree: SceneTree) -> void:
	var lab := await _join_the_room(tree)
	if lab == null:
		return
	var saw_other := await _wait_until(tree, 900, func() -> bool:
		return lab.get_node_or_null(^"Seat1") is Wizard)
	if not saw_other:
		_finish("seat_shift_leave never saw Seat1 in Lab (my_seat=%d)" % Net.my_seat)
		return
	print("NET_STEP OK seat_shift_leave saw Seat1 (my_seat=%d)" % Net.my_seat)
	await _step_disconnect(tree)


## Second client of the 2-client seat-shift check: enters Lab as Seat1, shifts to Seat0 when
## Seat0 leaves, verifies no ghost Seat1 / @Seat0@ nodes remain, then enters World 1.
func _run_seat_shift_stay(tree: SceneTree) -> void:
	var lab := await _join_the_room(tree)
	if lab == null:
		return
	var saw_zero := await _wait_until(tree, 900, func() -> bool:
		return lab.get_node_or_null(^"Seat0") is Wizard)
	if not saw_zero:
		_finish("seat_shift_stay never saw Seat0 in Lab (my_seat=%d)" % Net.my_seat)
		return
	print("NET_STEP OK seat_shift_stay saw Seat0 (my_seat=%d)" % Net.my_seat)
	var shifted := await _wait_until(tree, 900, func() -> bool:
		return (Net.my_seat == 0 and lab.player.name == &"Seat0"
			and lab.get_node_or_null(^"Seat1") == null))
	if not shifted:
		_finish("seat_shift_stay failed to shift to Seat0 (my_seat=%d name=%s)" % [
			Net.my_seat, String(lab.player.name)])
		return
	for node: Node in lab.get_children():
		var n := String(node.name)
		if n.begins_with("@Seat"):
			_finish("auto-renamed ghost node found in Lab: %s" % n)
			return
	print("NET_STEP OK seat_shift_stay shifted to Seat0 with no ghosts")
	if not await _enter_world(tree, lab):
		return
	var got_tel := await _wait_until(tree, 240, func() -> bool:
		return Net.telemetry_received)
	if not got_tel:
		_finish("no _telemetry_ping received after entering World 1")
		return
	print("NET_STEP OK telemetry ping=%d tick=%.2f" % [
		Net.telemetry.ping_ms, Net.telemetry.server_tick_ms])
	await _step_disconnect(tree)


## The person joined to a dedicated server: the room, a match's world and its pages.
func _run_person(tree: SceneTree) -> void:
	var lab := await _join_the_room(tree)
	if lab == null or not await _step_move_and_cast(tree, lab):
		return
	lab = await _step_leave_and_return(tree)
	if lab == null or not await _step_world(tree, lab):
		return
	if await _step_sealed_page(tree):
		await _step_disconnect(tree)


## Null (with the check failed) when the waiting room is not reached.
func _join_the_room(tree: SceneTree) -> Lab:
	return await _step_enter_lab(tree) if await _step_connect(tree) else null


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
	print("NET_STEP OK connect seat=%d peer=%d" % [Net.seat_of(Net.my_id()), Net.my_id()])
	return true


## Into the waiting room: the check goes itself, unless the menu is shown, which takes a machine
## that has joined there by its own hand.
func _step_enter_lab(tree: SceneTree, go := true) -> Lab:
	if go:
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

	if not await _cast_ignite(tree, lab, own):
		return false
	print("NET_STEP OK cast")
	return true


## Draws an Ignite flick through real mouse input and verifies the server spawns it (#474).
func _cast_ignite(tree: SceneTree, lab: Lab, own: Wizard) -> bool:
	if not own.ledger.knows_spell("Ignite"):
		own.ledger.learn("Ignite")
	if not await _camera_settled(tree):
		_finish("the camera never came to rest before Ignite")
		return false
	var casts_holder := lab.casts.get_node("Casts")
	var server_spawned := [false]
	var on_cast := func(_node: Node) -> void:
		server_spawned[0] = true
	casts_holder.child_entered_tree.connect(on_cast)
	var from := own.center() + Vector2(18.0, -8.0)
	var to := from + Vector2(90.0, 0.0)
	await _draw(tree, from, to, [MOUSE_BUTTON_LEFT])
	var released := own.input_tick + 1
	var acked_cast := await _wait_until(tree, 600, func() -> bool:
		return Net.acked > released and server_spawned[0])
	casts_holder.child_entered_tree.disconnect(on_cast)
	if not acked_cast:
		_finish("server never spawned Ignite after flick (last='%s', ack=%d, rel=%d)" % [
			own.last_spell, Net.acked, released
		])
		return false
	if own.last_spell != "Ignite":
		_finish("expected client own.last_spell == 'Ignite' (got '%s')" % own.last_spell)
		return false
	for _i in 20:
		await tree.physics_frame
	return true


## A wall is raised, the game is left and the same server or host is joined again: the newcomer
## finds the one wall where it stood (#350). Gives the room come back to, or null.
func _step_leave_and_return(tree: SceneTree) -> Lab:
	var stood_at := await _raise_wall(tree)
	if not stood_at.is_finite():
		return null
	var lab := await _rejoin(tree)
	if lab == null:
		return null
	await _wait_until(tree, 300, func() -> bool:
		return not tree.get_nodes_in_group("walls").is_empty())
	for _i in 30:
		await tree.physics_frame
	var walls := tree.get_nodes_in_group("walls")
	if walls.size() != 1 or (walls[0] as Node2D).global_position.distance_to(stood_at) > 1.0:
		_finish("expected the one wall at %s on coming back, found %d" % [stood_at, walls.size()])
		return null
	print("NET_STEP OK leave_and_return wall=%s" % stood_at)
	return lab


## Draws a Stone Wall beside the wizard and gives where it stands, or Vector2.INF.
func _raise_wall(tree: SceneTree) -> Vector2:
	var own := _own_wizard()
	# drawn with the mouse, as a dedicated server casts only the strokes on a person's records: a
	# line up out of the ground, with the Terramancy buttons
	var foot := own.global_position + Vector2(80.0, 4.0)
	# the stroke is given in the window's coordinates, which hold for a place only while the camera
	# is still
	if not await _camera_settled(tree):
		_finish("the camera never came to rest")
		return Vector2.INF
	# what this machine drew, and what it took it for: the server says the same of its own copy in
	# its log (net_server.log), so the two can be set side by side
	var caster := (_host.current as Lab).caster
	var read_as: Array[String] = []
	var note := func(mask: int, points: PackedVector2Array, gesture: String, score: float) -> void:
		read_as.append("buttons %d, %d points from %s to %s, %s %.2f" % [
			mask, points.size(), points[0], points[points.size() - 1], gesture, score])
	var short := func(mask: int, points: PackedVector2Array) -> void:
		read_as.append("buttons %d, %d points from %s: too short" % [mask, points.size(), points[0]])
	caster.stroke_read.connect(note)
	caster.stroke_short.connect(short)
	var stood_before := own.global_position
	var began := own.input_tick
	await _draw(tree, foot, foot + Vector2(20.0, -94.0), [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT])
	var released := own.input_tick + 1  # (the release is in the next record)
	# A dedicated server casts when it has had the record of the release, so that is what is waited
	# for, however long it takes to get there (the 600 frames only end a wait on a dead server). The
	# wall made here ahead of it is not the one that stays: one the server never answers is gone
	# PREDICTION_TICKS after it was made, so the wall is looked for after that.
	var words: Array[String] = []  # what was said over the world meanwhile ("Misfire")
	var had_release := await _wait_until(tree, 600, func() -> bool:
		_hear(words)
		return (Net.acked > released
			and Net.input_ticks > released + CastSpawn.PREDICTION_TICKS))
	var stands := func() -> bool:
		_hear(words)
		return not tree.get_nodes_in_group("walls").is_empty()
	if not had_release or not await _wait_until(tree, 120, stands):
		_finish(("%s (acked %d, drawn from tick %d, released %d, online %s, read here as %s, "
			+ "words %s, wizard carried %.1f px)") % [
			"no wall was raised in the waiting room" if had_release
				else "the server never had the release of the wall's stroke",
			Net.acked, began, released, Net.online(), read_as, words,
			own.global_position.distance_to(stood_before)])
		return Vector2.INF
	var stood_at: Vector2 = (tree.get_first_node_in_group("walls") as Node2D).global_position
	return stood_at


## Adds the words now floating over the world to those already heard.
func _hear(words: Array[String]) -> void:
	for node: Node in _host.current.get_children():
		if node is FloatText and not words.has((node as FloatText).text):
			words.append((node as FloatText).text)


## Leaves as the pause menu does and joins again, under a new peer number. Gives the waiting room,
## or null.
func _rejoin(tree: SceneTree) -> Lab:
	var was := Net.my_id()
	Net.leave()
	_host.go(Net.MENU)
	for _i in 60:
		await tree.physics_frame
	if not await _step_connect(tree):
		return null
	if Net.my_id() == was:
		_finish("came back with the same peer number, %d" % was)
		return null
	print("NET_STEP OK rejoin peer=%d->%d" % [was, Net.my_id()])
	return await _step_enter_lab(tree, false)


## True once the view has stopped moving, watched from one frame drawn to the next but one (several
## ticks may run between two frames, with the view as it was).
func _camera_settled(tree: SceneTree) -> bool:
	for _i in 300:
		var was := get_viewport().canvas_transform.origin
		await tree.process_frame
		await tree.process_frame
		if get_viewport().canvas_transform.origin.distance_to(was) < 0.5:
			return true
	return false


## A stroke drawn with the mouse, from one point of the world to another, with these buttons held.
## An event is given to the engine in the window's coordinates.
func _draw(tree: SceneTree, from: Vector2, to: Vector2, buttons: Array[int]) -> void:
	_mouse_to(from)
	await tree.physics_frame
	for button in buttons:
		_press(from, button, true)
	for step in 20:
		await tree.physics_frame
		_mouse_to(from.lerp(to, float(step + 1) / 20.0))
	await tree.physics_frame
	for button in buttons:
		_press(to, button, false)


func _in_window(at: Vector2) -> Vector2:
	return get_viewport().get_screen_transform() * (get_viewport().canvas_transform * at)


func _mouse_to(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _in_window(at)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	Input.flush_buffered_events()  # (no window is there to hand them on)


func _press(at: Vector2, button: int, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = down
	click.position = _in_window(at)
	click.global_position = click.position
	Input.parse_input_event(click)
	Input.flush_buffered_events()


func _enter_world(tree: SceneTree, lab: Lab) -> bool:
	# Attempt a forbidden client _tune RPC; server must ignore it and use --seed=7 (#474).
	lab.rpc_id(1, &"_tune", 999)
	# Verify remote _stepped_in from far away is ignored (#475).
	lab.rpc_id(1, &"_stepped_in", 1.0)
	for _i in 20:
		await tree.physics_frame
	if _host.current is World:
		_finish("server accepted _stepped_in from far away")
		return false
	await _walk_to_lectern(tree, lab)
	if not await _wait_for_world(tree, 2400):
		_finish("timed out waiting for World after _stepped_in (current=%s)" % str(_host.current))
		return false
	for _i in 30:
		await tree.physics_frame
	var world := _host.current as World
	if world.seed_value != 7:
		_finish("expected world.seed_value == 7 (got %d; _tune or --seed failed)" % [
			world.seed_value
		])
		return false
	return true


## Walks the client wizard across the waiting room until it reaches the lectern (so _on_book_touched
## fires naturally and the server's proximity check passes).
func _walk_to_lectern(tree: SceneTree, lab: Lab) -> void:
	var lectern: Node2D = null
	for node: Node in tree.get_nodes_in_group("exit_points"):
		if node is Lectern:
			lectern = node as Node2D
			break
	if lectern == null:
		return
	var start_x := _own_wizard().global_position.x
	var action := "move_right" if lectern.global_position.x > start_x else "move_left"
	Input.action_press(action)
	var last_x := start_x
	for i in 1200:
		var own := _own_wizard()
		if _host.current != lab or own == null:
			break
		if absf(own.global_position.x - lectern.global_position.x) < 40.0:
			break
		# Hop over pits and out of the dry gap / lava pit along the lab floor.
		if i % 30 == 1 or absf(own.global_position.x - last_x) < 0.5:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
		last_x = own.global_position.x
		await tree.physics_frame
	Input.action_release("jump")
	Input.action_release(action)


func _step_world(tree: SceneTree, lab: Lab) -> bool:
	var ack_before_world := Net.acked
	if not await _enter_world(tree, lab):
		return false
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
	if (_host.current as World).has_method(&"_ask_to_read"):
		_finish("_ask_to_read RPC still exists on World (#475)")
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
	var skipped_intro := false
	for _i in max_ticks:
		await tree.physics_frame
		if not skipped_intro and _host.current is Intro:
			skipped_intro = true
			var skip := InputEventKey.new()
			skip.keycode = KEY_SPACE
			skip.pressed = true
			Input.parse_input_event(skip)
			Input.flush_buffered_events()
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
		Net.online(), not Net._held.snaps.is_empty(),
		str(own.unacked.size()) if own != null else "no wizard, so unknown"]


func _finish(error_msg: String) -> void:
	push_error("NET_CHECK FAIL: " + error_msg)
	print("NET_CHECK FAIL: " + error_msg)
	if Net.online():
		Net.leave()
	get_tree().quit(1)
