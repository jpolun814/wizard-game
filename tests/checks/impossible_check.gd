extends Node
## A check of a running dedicated server against a modified client (Stage 3, step 3 of the plan in
## docs/handoff/29_authoritative_server.md). This machine joins like a person, goes into the waiting room, touches the
## book and waits for the match. Then it sends the server packets no honest client could send:
## 1. impossible values (a walk of 5, where the most is 1), 20 a second for two seconds. The server must refuse
##    each packet (it logs "ignored a malformed input packet") and the wizard must not move.
## 2. a flood of 200 packets in one frame, past the limit of 90 a second. The server must disconnect this client.
## Run as a scene with WIZARD_PORT set to the server's port.

const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const WAIT_ROOM_SECONDS := 60.0
const BAD_SECONDS := 2.0
const BAD_PER_SECOND := 20  # with this machine's own 60 honest packets a second, that stays under the 90 limit
const FLOOD := 200
const DISCONNECT_SECONDS := 3.0
const MAX_DRIFT_PX := 4.0  # a refused packet must not move the wizard; at rest the view stays within this


func _ready() -> void:
	await get_tree().process_frame
	var failures := 0
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null, WAIT_ROOM_SECONDS)
	if lab == null:
		print("impossible check: FAILED never reached the waiting room")
		get_tree().quit(1)
		return
	lab.call("_on_book_touched", lab.get("player"))
	var our_wizard := func() -> Node:
		var shown: Node = host.current
		if shown == null or shown is Lab:
			return null
		return shown.find_child(WizardNet.name_for(multiplayer.get_unique_id()), true, false)
	var wizard: Node = await _wait_for(our_wizard, WAIT_ROOM_SECONDS)
	if wizard == null:
		print("impossible check: FAILED no match began")
		get_tree().quit(1)
		return
	# what the rest of this check rests on: the server is applying this machine's records in the match
	var lab_ack: int = Net.acked
	var applying := func() -> Variant: return true if Net.acked > lab_ack else null
	if await _wait_for(applying, WAIT_ROOM_SECONDS) == null:
		print("impossible check: FAILED the server never applied a record of ours in the match")
		get_tree().quit(1)
		return
	var unsettled := await CheckWait.still(get_tree(), wizard)  # the wizard may still be settling onto the ground after the match begins
	if unsettled != "":
		print("impossible check: FAILED %s" % unsettled)
		get_tree().quit(1)
		return
	var before: Vector2 = Net.own_position  # the server's position, not the screen's: a late correction moves the screen
	var view_before: Vector2 = wizard.global_position
	var sent := 0
	for second in range(int(BAD_SECONDS)):
		var ack_before: int = Net.acked
		for i in range(BAD_PER_SECOND):
			if not Net.online() or not is_instance_valid(wizard):
				_give_up("the server dropped this machine during the refusal phase")
				return
			Net.rpc_id(1, &"_receive_records", _impossible())
			sent += 1
			await get_tree().create_timer(1.0 / BAD_PER_SECOND).timeout
		if Net.acked == ack_before:
			_give_up("the server stopped taking this machine's records (input %d)" % Net.acked)
			return
	var drift: float = (Net.own_position - before).length()
	var view_drift: float = (wizard.global_position - view_before).length()
	print("impossible check: sent %d impossible packets, the server's wizard moved %.1f px (the screen moved %.1f px)" % [sent, drift, view_drift])
	if drift > MAX_DRIFT_PX:
		failures += 1
		print("impossible check: FAILED the wizard moved on impossible input")
	if not Net.online():
		failures += 1
		print("impossible check: FAILED disconnected after impossible values alone (they should only be refused)")
	else:
		print("impossible check: still connected after the refused packets (a refusal is not a kick)")
	if Net.online() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:  # (a steady run's line has no ENet)
		var link := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
		print("impossible check: before the flood: throttle %d, round trip %d ms"
			% [link.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE),
				link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)])
	for i in range(FLOOD):
		Net.rpc_id(1, &"_receive_records", _impossible())
	var limit := get_tree().create_timer(DISCONNECT_SECONDS)
	while Net.online() and limit.time_left > 0.0:
		await get_tree().process_frame
	if Net.online():
		failures += 1
		print("impossible check: FAILED the server did not disconnect a flood of %d packets" % FLOOD)
	else:
		print("impossible check: the server disconnected the flood")
	print("impossible check: " + ("PASSED" if failures == 0 else "FAILED (%d)" % failures))
	get_tree().quit(0 if failures == 0 else 1)


## Polls `look` every frame until it gives something, or the seconds run out. Returns what it gave, or null.
func _wait_for(look: Callable, seconds: float) -> Variant:
	# game time, not the clock's: the same number of frames every time in a steady run
	var limit := get_tree().create_timer(seconds)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


func _give_up(why: String) -> void:
	print("impossible check: FAILED %s" % why)
	get_tree().quit(1)


## A packet shaped like this machine's next real one (the ticks the server has yet to apply), asking
## for a walk no keyboard can: were the range not checked, the server would walk the wizard by it.
func _impossible() -> PackedByteArray:
	var records: Array = []
	for ahead in range(1, NetInput.RECORDS_PER_PACKET + 1):
		records.append({"tick": Net.input_ticks + ahead, "walk": 5.0})
	return var_to_bytes(records)

