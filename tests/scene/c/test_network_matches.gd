extends NetworkStage

## What a match over a network does when people leave, are hurt or are still reading, asked of one
## machine at a time: the host's or the dedicated server's side, with people in the seats who are
## not there.


## The host's word that it is over reaches a person who is reading their stats.
func test_the_end_from_another_machine_waits_for_this_persons_stats() -> void:
	for ending: Array in [[&"_end_with_epilogue", ["wizard"]], [&"_back_to_room", []]]:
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
	world.casting.told("dowse", "", Color.WHITE, false, 0.9, 0, 1)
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


## Among friends the host may name a joiner who has just fallen on their own machine as the winner:
## the host's word decides, and the fall is not also kept as a match lost.
func test_a_joiner_who_falls_as_the_host_names_them_has_the_win_alone() -> void:
	for rivals_left in [0, 1]:
		var world := await _first_world()
		_own_library()
		_join(world)
		var rivals := world.living()
		for k in rivals.size() - rivals_left:
			rivals[k].dead = true
		var before := Library.stats()
		var wins := int(before["wins"])
		var played := (before["history"] as Array).size()
		var clean := Library.rating_after(float(before["rating"]), int(before["rated"]), 1,
			world.rivals.size() + 1, world.state.current_level())
		world.player.take_damage(100000)
		assert_true(world.player.dead, "the joiner did not fall")
		world._stay_here(String(world.player.name))
		assert_false(world.match_end.stats.visible, "the fall's figures cover the win")
		world._stay_here(String(world.player.name))
		var now := Library.stats()
		assert_eq(int(now["wins"]), wins + 1, "%d left" % rivals_left)
		assert_eq((now["history"] as Array).size(), played + 1, "%d left" % rivals_left)
		assert_eq(int(now["history"][-1]["place"]), 1, "%d left" % rivals_left)
		assert_almost_eq(float(now["rating"]), clean, 0.0001, "%d left" % rivals_left)
		assert_eq(int(now["rated"]), played + 1)
		assert_false(world.match_end.spectating)
		assert_false(world.hud.is_game_over(), "the end of a run covers the win")
		_give_back_library()
		Net.leave()


## A joiner who fell and is not named keeps the loss.
func test_a_joiner_who_fell_and_is_not_named_has_no_win() -> void:
	var world := await _first_world()
	_own_library()
	_join(world)
	var wins := int(Library.stats()["wins"])
	world.player.take_damage(100000)
	var played := (Library.stats()["history"] as Array).size()
	world._stay_here("Rival1")
	world._stay_here("")
	assert_eq(int(Library.stats()["wins"]), wins)
	assert_eq((Library.stats()["history"] as Array).size(), played)
	assert_false(world.match_end.won)
	_give_back_library()


## Makes this machine a joiner among friends, who drives its own person.
func _join(world: World) -> void:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = peer
	world.player.set_multiplayer_authority(multiplayer.get_unique_id())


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
		Net.looks.chose(2, chosen)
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


## #419: a --server game has nobody at it either, and tells whoever joins: its wizard, which a
## brain plays, is no person of theirs to write down as one.
func test_a_joiner_of_a_server_nobody_is_at_takes_its_wizard_for_a_brains() -> void:
	var world := await _first_world()
	assert_true(ArenaSpawns.add_person(world, 1, world.player.global_position).human,
		"a friend who hosts is a person")
	Net._take_welcome(NetJoin.welcome(false, true))
	world.get_node(WizardNet.name_for(1)).free()
	assert_false(Net.server_drives, "the joiner drives their own wizard there")
	assert_false(ArenaSpawns.add_person(world, 1, world.player.global_position).human)
	Net.leave()
	assert_false(Net.nobody_at(1), "the next game is told anew")


## #419: a book and a bell laid while someone is still loading are told to them when they come.
func test_a_fallen_wizards_book_and_bell_are_told_to_one_who_comes_late() -> void:
	var world := await _world_on_the_server([1, 2])
	var fallen := world.get_node(WizardNet.name_for(2)) as Wizard
	fallen.ledger.learn("Ignite")
	fallen.ledger.set_familiar("Fire")
	var name := String(fallen.name)
	world.pages.drop(fallen)
	var told: Array = bytes_to_var(var_to_bytes(world.pages.laid()))
	var spot: Vector2 = (world.get_node("Spoils" + name) as Node2D).global_position
	# the newcomer's world: nothing lies, and the fallen one has their familiar still
	for node_name: String in ["Spoils" + name, "Bell" + name + "_fallen"]:
		world.get_node(node_name).free()
	fallen.ledger.set_familiar("Fire")
	world._laid_before(told[0], told[1])
	var book := world.get_node_or_null("Spoils" + name) as PagePickup
	assert_not_null(book, "no book lies there")
	assert_eq(fallen.ledger.familiar, "", "the fallen one has their familiar still")
	assert_not_null(world.get_node_or_null("Bell" + name + "_fallen"), "no bell lies there")
	if book != null:
		assert_eq(book.global_position, spot)
		assert_true(book.spoils.has("Ignite"))


## And what has been taken since is not laid again, though the bond its wizard lost is still told.
func test_a_bell_taken_before_they_came_is_not_laid_again() -> void:
	var world := await _world_on_the_server([1, 2])
	var fallen := world.get_node(WizardNet.name_for(2)) as Wizard
	fallen.ledger.set_familiar("Fire")
	var bell_name := "Bell" + String(fallen.name) + "_fallen"
	world.pages.drop(fallen)
	world.get_node(bell_name).free()  # (someone bonded with it)
	var told: Array = bytes_to_var(var_to_bytes(world.pages.laid()))
	fallen.ledger.set_familiar("Fire")
	world._laid_before(told[0], told[1])
	assert_null(world.get_node_or_null(bell_name), "a bell that was taken lies there again")
	assert_eq(fallen.ledger.familiar, "")
