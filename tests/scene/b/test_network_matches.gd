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


## Nobody of theirs stands in the new world, so nobody falls there.
func test_someone_who_leaves_between_two_worlds_leaves_their_book_in_the_next() -> void:
	var world := await _world_on_the_server([1, 2, 3])
	world.seats[1].ledger = Ledger.of(["Ignite", "Icicles"])
	world.seats[1].ledger.set_familiar("Blood")
	world.ledgers[1] = world.seats[1].ledger
	Net.roster = [1, 0, 3]  # (the world is gone, and the next one is not built)
	var next := await TestWorlds.next(_host, world, 1, "graveyard")
	next.seat_work.watch_falls()  # (the world stands still until peer 3 is in it, who is not there)
	var book := next.get_node_or_null(^"SpoilsSeat1") as PagePickup
	assert_not_null(book, "no book")
	if book != null:
		assert_eq(book.spoils.size(), 2)
		assert_lt(book.global_position.distance_to(next.places()[1]), 200.0)
	assert_not_null(next.get_node_or_null(^"BellSeat1_fallen"), "no bell")
	assert_eq(get_tree().get_nodes_in_group("pages").filter(func(page: Node) -> bool:
		return page.name.begins_with("Spoils")).size(), 1)


## The dedicated server's word that a person's Chant of Dowsing took hold, on that person's machine.
func test_the_way_to_a_page_is_shown_when_the_server_says_the_chant_was_said() -> void:
	var world := await _first_world()
	world.casting.told("dowse", "", Color.WHITE, false, 0.9)
	var shown := get_tree().get_nodes_in_group("dowsings")
	assert_eq(shown.size(), 1, "no arrow")
	assert_eq(shown[0].target, Dowsing.nearest_unread(get_tree(), world.player.center(),
		world.player.ledger))


## A machine that joined late, or was not told of a cast it could not see, has counted fewer.
func test_what_a_cast_makes_has_one_name_whatever_a_machine_has_counted() -> void:
	var world := await _first_world()
	var caster := world.player
	caster.ledger = Ledger.of(["Berry Bush", "Raise Dead", "Stonefall", "Bloodhound", "Eagle"])
	var at := caster.global_position
	var line := PackedVector2Array([at + Vector2(-60, -60), at + Vector2(0, 40),
		at + Vector2(60, -60)])
	for spell: String in caster.ledger.pages:
		caster.max_stamina = 900.0
		caster.stamina = 900.0
		caster.casts_made = 4
		var info := {"scale": 1.0, "accuracy": 0.9, "line": line, "rect": Rect2(at, Vector2(80, 80))}
		world.casting.by(spell, "positional", at + Vector2(90, -20), 0.0, info, caster)
		var made := _named(caster.made[spell])
		var name_here := made.name
		made.free()
		caster.casts_made = 1
		world.spawn_spell(spell, "positional", at + Vector2(90, -20), 0.0, info, caster)
		assert_eq(_named(caster.made[spell]).name, name_here, spell)
		assert_string_ends_with(name_here, "_5")


func test_the_dedicated_server_goes_back_when_everyone_left_during_the_loading() -> void:
	var world := await _world_on_the_server([1, 0])
	assert_not_null(world)
	await wait_seconds(3.5)
	assert_true(_host.current is Lab, "the match plays on with nobody in it")


## The one thing of these that was given a name (sparks and puffs have none).
func _named(made: Array) -> Node:
	return made.filter(func(node: Node) -> bool: return not node.name.begins_with("@"))[0]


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
