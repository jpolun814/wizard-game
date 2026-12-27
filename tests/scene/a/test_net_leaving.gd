extends GutTest

## Leaving a game over a real connection: the host is Net itself, and each friend is a second Net
## under a multiplayer of its own.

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
	await wait_until(func() -> bool: return Net.roster.size() == 1, 5.0)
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
	var tell := func() -> void: Net.send(Net, &"_play_log_kept", ["none"])
	Net.scenes_changed.connect(tell)
	for friend: Node in friends.slice(0, 2):
		friend.multiplayer.multiplayer_peer.close()
		friend.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	await wait_until(func() -> bool: return Net.roster.size() == 2, 5.0)
	await wait_physics_frames(10)
	var stayed: Node = friends[2]
	assert_eq(stayed.roster, Net.roster, "who stayed is told who is left")
	Net.scenes_changed.disconnect(tell)
	api.server_relay = true


## Counts the times `net` hears that `peer` wears a look nobody has worn yet, and gives the look.
func _listen(net: Node, peer: int) -> String:
	var look: String = Net.looks.rival_look(WorldGraph.PLAYERS - 1)
	net.styles_changed.connect(func() -> void:
		if net.looks.look_of(peer) == look:
			_heard[0] += 1)
	return look


## A friend who has joined, when `count` of them have.
func _join(count: int) -> Node:
	var branch := Node.new()
	branch.name = "Friend%d" % count
	add_child(branch)
	_branches.append(branch)
	get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var net: Node = (Net.get_script() as GDScript).new()
	net.name = "Net"
	branch.add_child(net)
	net.join("127.0.0.1:%d" % _port)
	await wait_until(func() -> bool:
		return Net.roster.size() == count + 1 and net.roster.size() == count + 1, 5.0)
	await wait_physics_frames(5)  # (their looks have been said)
	return net
