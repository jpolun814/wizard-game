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


## A joiner whose rivals have all fallen has won nothing yet: the host may take everyone on to the
## next world, or the joiner may fall too before the host has counted.
func test_a_joiner_has_won_only_when_the_host_says_so() -> void:
	var world := await _first_world()
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = peer
	for rival in world.living():
		rival.dead = true
	world.match_end.count_wizards(1.0)
	assert_false(world.match_end.won, "won by its own count")
	world._stay_here("")
	assert_false(world.match_end.won, "won a match the host says nobody won")
	assert_false(world.state.stats.recorded)
	world._stay_here(String(world.player.name))
	assert_true(world.match_end.won, "the host's word was not heard")
	assert_eq(world.state.stats.place, 1)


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
	world.casting.told("dowse", "", Color.WHITE, false, 0.9, 0)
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


## Two casts are on their way to the dedicated server, which refuses one of them.
func test_a_refused_cast_takes_back_that_cast_and_no_other() -> void:
	var world := await _first_world()
	var caster := world.player
	for refused in 2:
		caster.casts_made = 0
		_cast_ahead(world, "Berry Bush", 10)
		_cast_ahead(world, "Decoy", 20)
		var tick: int = [11, 20][refused]
		world.casting.told("said", "Not enough stamina", Color.WHITE, false, 0.9, tick)
		world.casting.told("alarm", "", Color.WHITE, false, 0.9, tick)
		assert_eq(_live("food"), refused, "the bush, with cast %d refused" % refused)
		assert_eq(_live("decoys"), 0, "the decoy, with cast %d refused" % refused)
		assert_eq(caster.casts_made, refused)
		if refused == 0:
			# the server made the second: its first
			var luck := world.state.dice.luck_of(String(caster.name), 0)
			var cast: Node = world.casts.call(&"_make", ["Decoy", "positional",
				caster.global_position, 0.0, {"number": 1}, String(caster.name), luck, [], {1: 20}])
			assert_eq(_live("decoys"), 1)
			assert_eq(caster.casts_made, 1)
			cast.free()
		_clear(["food", "decoys"])


## Records are lost round the release of a stroke, so the server ends it on a later tick than the
## player's machine did: its cast takes the place of the one made ahead, under the one name both
## machines know it by.
func test_a_cast_the_server_made_on_another_tick_leaves_no_twin() -> void:
	var world := await _first_world()
	for spell: String in ["Decoy", "Stone Wall", "Glowcap"]:
		world.player.casts_made = 0
		_cast_ahead(world, spell, 20)
		_cast_ahead(world, "Berry Bush", 60)  # (its answer is still to come)
		var cast := _servers_cast(world, spell, 1, 26)
		var group: String = {"Decoy": "decoys", "Stone Wall": "walls", "Glowcap": "glowcaps"}[spell]
		assert_eq(_live(group), 1, spell)
		assert_eq(String(_named(cast.made).name),
			"%s_%s_1" % [spell.replace(" ", ""), world.player.name])
		assert_eq(_live("food"), 1, "the bush made ahead after it")
		assert_eq(world.player.casts_made, 2)
		_clear(["decoys", "walls", "glowcaps", "food"])
		cast.free()
		world.casts.reject_after(0)


## The server read another spell in what it had of the stroke.
func test_a_cast_the_server_read_as_another_spell_takes_the_place_of_the_one_made_ahead() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	var cast := _servers_cast(world, "Glowcap", 1, 26)
	assert_eq(_live("decoys"), 0)
	assert_eq(_live("glowcaps"), 1)
	assert_eq(world.player.casts_made, 1)
	cast.free()


## A whole stroke was lost, so the server's first cast is the one this machine counted second.
func test_a_cast_the_server_never_heard_of_goes_when_a_later_one_is_answered() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Berry Bush", 20)
	_cast_ahead(world, "Decoy", 60)
	var cast := _servers_cast(world, "Decoy", 1, 60)
	assert_eq(_live("food"), 0)
	assert_eq(_live("decoys"), 1)
	assert_eq(String(_named(cast.made).name), "Decoy_%s_1" % world.player.name)
	assert_eq(world.player.casts_made, 1)
	cast.free()


## The server's own cast of this number as it reaches the player's machine: made on this tick of
## the player's records.
func _servers_cast(world: World, spell: String, number: int, tick: int) -> CastNode:
	var caster := world.player
	return world.casts.call(&"_make", [spell, "positional", caster.global_position, 0.0,
		{"number": number}, String(caster.name),
		world.state.dice.luck_of(String(caster.name), number - 1), [], {1: tick}])


func _clear(groups: Array[String]) -> void:
	for group in groups:
		for node: Node in get_tree().get_nodes_in_group(group):
			node.free()


## A stroke that means nothing, or one this machine refused as well, was never cast here.
func test_a_misfire_takes_back_no_cast() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	world.casting.told("misfire", "", Color.WHITE, false, 0.9, 40)
	assert_eq(_live("decoys"), 1)


## The player's own cast, made on their machine as it goes to the server, on this tick.
func _cast_ahead(world: World, spell: String, tick: int) -> void:
	var caster := world.player
	caster.input_tick = tick
	world.casts.predict(spell, "positional", caster.global_position, 0.0,
		{"number": caster.casts_made + 1}, caster,
		world.state.dice.luck_of(String(caster.name), caster.casts_made))


func _live(group: String) -> int:
	return get_tree().get_nodes_in_group(group).filter(
		func(node: Node) -> bool: return not node.is_queued_for_deletion()).size()


## The server drives their wizards, so it is the server that looks after them.
func test_nothing_ends_a_persons_visit_to_the_dedicated_servers_waiting_room() -> void:
	_serve([1, 2])
	_host.go("res://scenes/lab.tscn")
	for _i in 60:
		await wait_physics_frames(1)
		if _host.current is Lab and Net.scene == "lab":
			break
	var guest := _host.current.get_node(WizardNet.name_for(2)) as Wizard
	guest.take_damage(100000)
	await wait_physics_frames(3)
	assert_false(guest.dead, "they lie where they fell")
	assert_eq(guest.collision_layer, _host.current.player.collision_layer, "nothing touches them")
	assert_true(WizardBody.spend(guest, 1000.0), "their spells cost stamina")
	guest.max_stamina = 100.0
	await wait_seconds(RoomCare.HEAL_AFTER + 1.0)
	assert_gt(guest.max_stamina, 100.0, "their wounds stay")


## They are dressed at random until their choice arrives, and everyone sees what the server says.
func test_the_dedicated_server_dresses_a_person_in_the_look_they_chose() -> void:
	_serve([1, 2])
	_host.go("res://scenes/lab.tscn")
	await wait_until(func() -> bool: return _host.current is Lab and Net.scene == "lab", 5.0)
	var guest := _host.current.get_node(WizardNet.name_for(2)) as Wizard
	for weapon: String in ["tarot_fan", "lightsaber"]:
		var chosen := PartsLook.with_option(PartsLook.DEFAULT_LOOK, "weapon", weapon)
		Net.looks.chose(2, chosen, 0)
		Net.styles_changed.emit()
		assert_eq(guest.look, chosen)
	Net.looks.forget(2)


## On a person's machine: the server's seat is played by a brain, so its fallen wizard fades.
func test_the_dedicated_servers_own_wizard_is_no_person() -> void:
	var world := await _first_world()
	Net.server_drives = true
	assert_true(ArenaSpawns.add_person(world, 2, world.player.global_position).human)
	assert_false(ArenaSpawns.add_person(world, 1, world.player.global_position).human)


func test_a_persons_misfire_shows_the_end_of_the_cast_on_the_dedicated_server() -> void:
	var world := await _world_on_the_server([1, 2])
	var guest := world.get_node(WizardNet.name_for(2)) as Wizard
	guest.look = PartsLook.with_option(PartsLook.DEFAULT_LOOK, "weapon", "tarot_fan")
	guest.ledger = Ledger.new()
	WizardShow.animate(guest, Wizard.SPAWN_TIME + 0.1)  # (it is out of the portal)
	world.casting.by("Ignite", "directional", guest.center(), 0.0, {}, guest)
	WizardShow.animate(guest, 0.01)
	assert_eq(guest.shown_anim, "release_tarot_fan", "the card does not burst")


func test_the_dedicated_server_goes_back_when_everyone_left_during_the_loading() -> void:
	var world := await _world_on_the_server([1, 0])
	assert_not_null(world)
	await wait_seconds(3.5)
	assert_true(_host.current is Lab, "the match plays on with nobody in it")


## Nobody is at the server to watch the others, so its own wizard is simply out, and nobody sees it.
func test_the_dedicated_servers_own_wizard_beaten_in_an_earlier_world_is_not_in_the_next() -> void:
	var first := await _world_on_the_server([1, 2])
	first.player.take_damage(100000)
	assert_true(first.player.dead)
	var world := await TestWorlds.next(_host, first, 1, "mountains")
	await wait_physics_frames(5)
	assert_true(world.player.dead and world.player.passed)
	assert_true(world.player.gone and not world.player.visible, "it lies there for all to see")
	assert_eq(world.player.collision_layer, 0, "it is in the way")
	assert_false(SpellTargets.standing(get_tree()).has(world.player))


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


func _first_world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	assert_not_null(world, "no world was built")
	return world
