class_name NetworkStage
extends GutTest

## A match over a network asked of one machine at a time, with people in the seats who are not
## there: a host of the test's own, its first world, the dedicated server's side or a joiner's, and
## a Library of the test's own.

const LIBRARY := "user://test_network_library.json"

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	Net.netserver = false
	Net.dedicated = false
	Net.leave()
	get_tree().paused = false
	remove_child(_host)
	_host.free()


## An empty Library of the test's own, until _give_back_library.
func _own_library() -> void:
	DirAccess.remove_absolute(LIBRARY)
	Library.open(LIBRARY)


func _give_back_library() -> void:
	Library.open()
	DirAccess.remove_absolute(LIBRARY)


## The one thing of these that was given a name (sparks and puffs have none).
func _named(made: Array) -> Node:
	return made.filter(func(node: Node) -> bool: return not node.name.begins_with("@"))[0]


## The first world of a match as the dedicated server has it, with these people in its seats.
func _world_on_the_server(people: Array[int]) -> World:
	_serve(people)
	return await _first_world()


## Makes this machine the dedicated server, with these people joined.
func _serve(people: Array[int]) -> void:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_server(0), OK)
	multiplayer.multiplayer_peer = peer
	Net.roster = people
	Net.netserver = true
	Net.server_drives = true
	Net.dedicated = true


## Makes this machine one a person joined to the dedicated server with (to a server that is not
## there).
func _join_the_server() -> void:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = peer
	Net.server_drives = true


func _first_world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	assert_not_null(world, "no world was built")
	return world
