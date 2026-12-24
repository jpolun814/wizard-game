extends GutTest

## What a match over a network does when people leave, are hurt or are still reading, asked of one
## machine at a time: the host's or the dedicated server's side, with people in the seats who are
## not there.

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


## The host's word that it is over reaches a person who is reading their stats.
func test_the_end_from_another_machine_waits_for_this_persons_stats() -> void:
	for ending: Array in [[&"_end_with_epilogue", ["wizard", 0]], [&"_back_to_room", []]]:
		var world := await _first_world()
		world.player.take_damage(100000)
		world.callv(ending[0], ending[1])
		await wait_physics_frames(90)
		assert_true(_host.current == world and not world.leaving, "%s cut in" % ending[0])
		world.match_end.stats.visible = false  # the person puts the stats away
		await wait_physics_frames(120)
		assert_false(_host.current is World, "%s never came" % ending[0])
		_host.state.next_seed = 11


func test_someone_who_leaves_a_match_on_the_dedicated_server_falls() -> void:
	var world := await _world_on_the_server([1, 2, 3])
	Net.roster = [1, 0, 3]
	Net.roster_changed.emit()
	assert_true(world.seats[1].dead, "the one who left still stands")
	assert_false(world.seats[2].dead, "the one who stays fell")


func test_a_hurt_person_stays_hurt_in_the_next_world_of_the_dedicated_server() -> void:
	var world := await _world_on_the_server([1, 2])
	world.seats[1].max_stamina = 60.0
	world.seats[1].stamina = 25.0
	var next := await TestWorlds.next(_host, world, 1, "graveyard")
	assert_eq(next.seats[1].max_stamina, 60.0)
	assert_eq(next.seats[1].stamina, 25.0)


## The dedicated server's word that a person's Chant of Dowsing took hold, on that person's machine.
func test_the_way_to_a_page_is_shown_when_the_server_says_the_chant_was_said() -> void:
	var world := await _first_world()
	world.casting.told("dowse", "", Color.WHITE, false, 0.9)
	var shown := get_tree().get_nodes_in_group("dowsings")
	assert_eq(shown.size(), 1, "no arrow")
	assert_eq(shown[0].target, Dowsing.nearest_unread(get_tree(), world.player.center(),
		world.player.ledger))


func test_the_dedicated_server_goes_back_when_everyone_left_during_the_loading() -> void:
	var world := await _world_on_the_server([1, 0])
	assert_not_null(world)
	await wait_seconds(3.5)
	assert_true(_host.current is Lab, "the match plays on with nobody in it")


## The first world of a match as the dedicated server has it, with these people in its seats.
func _world_on_the_server(people: Array[int]) -> World:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_server(0), OK)
	multiplayer.multiplayer_peer = peer
	Net.roster = people
	Net.netserver = true
	Net.server_drives = true
	Net.dedicated = true
	return await _first_world()


func _first_world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	assert_not_null(world, "no world was built")
	return world
