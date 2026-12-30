extends GutTest

## Leaving and joining a game over a real connection: the host is Net itself, and each friend is a
## second Net under a multiplayer of its own.

var _branches: Array[Node] = []
var _port := 0
var _heard := [0]  # how often the look said last was told to the one listening


func before_each() -> void:
	OS.set_environment("WIZARD_PORT", "0")  # (any free port)
	assert_eq(Net.host(), OK)
	OS.unset_environment("WIZARD_PORT")
	_port = (Net.multiplayer.multiplayer_peer as ENetMultiplayerPeer).host.get_local_port()
	_heard = [0]


func after_each() -> void:
	Net.leave()
	Net.scene = ""
	for branch: Node in _branches:
		(branch.get_child(0) as Node).call("leave")
		get_tree().set_multiplayer(null, branch.get_path())
		branch.free()
	_branches.clear()


## What a friend does in the frame they leave is not lost with the line.
func test_what_a_friend_says_as_they_leave_is_heard() -> void:
	var friend := await _join(1)
	var look := _listen(Net, friend.my_id())
	friend._said_style.rpc(look)
	friend.leave()
	assert_false(friend.online(), "gone at once, as far as this machine goes")
	await wait_until(func() -> bool: return Net.roster.is_empty(), 5.0)
	assert_eq(_heard[0], 1, "the host heard the last of it")


## Nor what the host does.
func test_what_the_host_says_as_it_leaves_is_heard() -> void:
	var friend := await _join(1)
	var look := _listen(friend, 1)
	Net._said_style.rpc(look)
	Net.leave()
	assert_false(Net.online(), "gone at once")
	await wait_until(func() -> bool: return not friend.online(), 5.0)
	assert_eq(_heard[0], 1, "the friend heard the last of it")


## The old game's port is free for the next, though its last words are still on their way.
func test_a_host_that_has_left_can_host_again_at_once() -> void:
	await _join(1)
	OS.set_environment("WIZARD_PORT", str(_port))
	Net.say_style()
	Net.leave()
	assert_eq(Net.host(), OK)
	OS.unset_environment("WIZARD_PORT")


## Two lines that close in the same moment are read together: nothing may be said to the second
## while the first is seen to.
func test_two_who_leave_in_the_same_moment_are_told_nothing() -> void:
	# (the engine's own word to the others that a peer has gone goes before any script hears of it:
	# SceneMultiplayer._del_peer. It is switched off here, so that only the game's is looked at.)
	var api := Net.multiplayer as SceneMultiplayer
	api.server_relay = false
	var friends: Array = []
	for count: int in [1, 2, 3]:
		friends.append(await _join(count))
	Net.enter_scene("lab")
	for friend: Node in friends:
		friend.enter_scene("lab")
	await wait_until(func() -> bool: return Net.peers_here().size() == 3, 5.0)
	# (what a scene does when its people change: it tells those in it)
	var tell := func() -> void: Net.send(Net, &"_telemetry_ping", [1.0, false])
	Net.scenes_changed.connect(tell)
	for friend: Node in friends.slice(0, 2):
		friend.multiplayer.multiplayer_peer.close()
		friend.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	await wait_until(func() -> bool: return Net.roster.size() == 1, 5.0)
	await wait_physics_frames(10)
	var stayed: Node = friends[2]
	assert_eq(stayed.seat_states, Net.seat_states, "who stayed is told which seats remain")
	assert_true(stayed.roster.is_empty(), "clients never receive other humans' peer IDs")
	Net.scenes_changed.disconnect(tell)


## The door shuts after the host has answered a hello and before the joiner is let in: they are
## turned away, so no world is held for someone who was never sent to it.
func test_one_still_being_checked_as_the_door_shuts_is_not_let_in() -> void:
	var friend := _friend(1)
	var reasons := _knock(friend)
	await wait_until(func() -> bool: return Net.connections.size() == 1, 5.0)
	assert_eq(Net.roster.size(), 0, "not yet let in")
	Net.set_open(false)
	await _assert_turned_away(reasons)


## A joiner's side of the handshake is done before the host's, so the door can shut on one that
## counts itself in already.
func test_one_who_is_in_by_its_own_count_only_is_not_let_in() -> void:
	var friend := _friend(1)
	friend.multiplayer.connected_to_server.connect(func() -> void: Net.set_open(false))
	await _assert_turned_away(_knock(friend))


## A joiner who arrives after a match has started is told so (#464).
func test_one_who_joins_after_the_door_shuts_is_told_it_started() -> void:
	Net.set_open(false)
	var friend := _friend(1)
	var reasons := _knock(friend)
	await wait_until(func() -> bool: return not reasons.is_empty(), 5.0)
	assert_eq(reasons, [NetJoin.STARTED])
	assert_eq(Net.roster, [] as Array[int])


## A peer kicked with a shown reason receives that reason (#460).
func test_a_kicked_friend_is_told_why() -> void:
	var friend := await _join(1)
	var reasons: Array = []
	friend.disconnected.connect(func(why: String) -> void: reasons.append(why))
	Net.kick(friend.my_id(), "too slow in test", Net.TOO_SLOW)
	await wait_until(func() -> bool: return not reasons.is_empty(), 5.0)
	assert_eq(reasons, [Net.TOO_SLOW])


## Two clients join, Seat0 leaves, Seat1 shifts to Seat0 cleanly, and valid _said_scene transitions
## ahead of the server's Net.scene are accepted rather than dropped (#475 checklist).
func test_two_clients_seat_shift_and_fast_scene_transition() -> void:
	var api := Net.multiplayer as SceneMultiplayer
	api.server_relay = false
	var first := await _join(1)
	var second := await _join(2)
	var first_id: int = first.my_id()
	assert_eq(first.my_seat, 0)
	assert_eq(second.my_seat, 1)
	assert_eq(WizardNet.name_for(first_id), "Seat0")
	assert_eq(WizardNet.name_for(second.my_id()), "Seat1")

	# Seat0 leaves; Seat1 must shift to Seat0 and departed peer must return "" (not "Seat0").
	first.leave()
	await wait_until(func() -> bool:
		return Net.roster.size() == 1 and second.my_seat == 0, 5.0)
	assert_eq(WizardNet.name_for(first_id), "")
	assert_eq(WizardNet.name_for(second.my_id()), "Seat0")
	assert_eq(second.seat_states, [1] as Array[int])

	# Fast client announces world0 while dedicated server is still on lab.
	Net.dedicated = true
	Net.scene = "lab"
	var saw_scene := [false]
	var on_scene := func() -> void: saw_scene[0] = true
	Net.scenes_changed.connect(on_scene)
	second.enter_scene("world0")
	await wait_until(func() -> bool: return saw_scene[0], 5.0)
	Net.scenes_changed.disconnect(on_scene)
	Net.scene = "world0"
	assert_true(Net.is_here(second.my_id()),
		"server accepts valid world0 transition ahead of its own Net.scene")
	Net.dedicated = false


## Real World 1 -> World 2 carryover on the dedicated server when Seat 7 died in World 1:
## my_seat() is -1, so _place_player(), _stay_out(), and pages.lay() must never index [-1].
func test_dedicated_server_world2_with_dead_seat7() -> void:
	var host := TestWorlds.host(self)
	host.go(TestWorlds.WORLD_SCENE)
	var world1 := await TestWorlds.built(host)
	assert_not_null(world1, "World 1 built")
	# Kill Seat 7 in World 1 so state.vitals[7] is {"alive": false} (no "max"/"stamina" keys).
	var seat7 := world1.seats[World.WIZARDS - 1]
	seat7.take_damage(100000)
	assert_true(seat7.dead, "Seat 7 died in World 1")
	Net.dedicated = true
	var world2 := await TestWorlds.next(host, world1, 1, "graveyard")
	assert_not_null(world2, "World 2 built on dedicated server with dead Seat 7")
	assert_eq(world2.my_seat(), -1)
	assert_true(world2.player.dead, "dedicated server anchor stays fallen in World 2")
	Net.dedicated = false
	remove_child(host)
	host.free()


## Turned away: told what a join that failed is told, and nowhere in the host's books.
func _assert_turned_away(reasons: Array) -> void:
	await wait_until(func() -> bool: return not reasons.is_empty(), 5.0)
	await wait_physics_frames(5)  # (whatever was on its way has arrived)
	assert_eq(reasons, ["Check the address and try again."])
	assert_eq(Net.roster, [] as Array[int], "a match waits for nobody else")
	assert_eq(Net.connections.size(), 0)
	var hold := StartHold.new()  # (what holds a match's world for everyone on the roster)
	add_child(hold)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(get_tree().paused, "the world starts without waiting for them")
	hold.free()


## Counts the times `net` hears that `peer` wears a look nobody has worn yet, and gives the look.
func _listen(net: Node, peer: int) -> String:
	var look: String = Net.looks.rival_look(WorldGraph.PLAYERS - 1)
	net.styles_changed.connect(func() -> void:
		if net.looks.look_of(peer) == look:
			_heard[0] += 1)
	return look


## A friend who has joined, when `count` of them have.
func _join(count: int) -> Node:
	var net := _friend(count)
	net.join("127.0.0.1:%d" % _port)
	await wait_until(func() -> bool:
		return Net.roster.size() == count and net.seat_states.size() == count, 5.0)
	await wait_physics_frames(5)  # (their looks have been said)
	return net


## Joins the host, and gives the list that gets the reason if the game is lost to them.
func _knock(friend: Node) -> Array:
	var reasons: Array = []
	friend.disconnected.connect(func(why: String) -> void: reasons.append(why))
	friend.join("127.0.0.1:%d" % _port)
	return reasons


## A game of its own that has not joined yet.
func _friend(count: int) -> Node:
	var branch := Node.new()
	branch.name = "Friend%d" % count
	add_child(branch)
	_branches.append(branch)
	get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var net: Node = (Net.get_script() as GDScript).new()
	net.name = "Net"
	branch.add_child(net)
	return net
