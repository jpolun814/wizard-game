extends NetworkStage

## What the dedicated server knows and a person's screen has to show as well.

# (holds RpcRecorder, which stands for the network)
const Recorders := preload("res://tests/scene/b/test_creatures_swinging.gd")


## Oil and plants are lit by the server alone: a copy that is not told stands unburnt and goes, and
## the burning ground the oil leaves is not seen by whoever it harms (#333).
func test_the_dedicated_server_says_when_oil_and_plants_catch_fire() -> void:
	var world := await _world_on_the_server([1, 0])
	var made := _oil_and_thorns(world)
	await wait_physics_frames(3)
	var sent := Recorders.RpcRecorder.new()
	get_tree().set_multiplayer(sent, world.get_path())  # (all it says, creatures too)
	Net._scenes[2] = Net.scene  # (someone watches: they are in this world)
	_set_alight(world, made)
	await wait_physics_frames(3)
	Net._scenes.erase(2)
	get_tree().set_multiplayer(null, world.get_path())
	var told := sent.calls.filter(func(call: Array) -> bool: return call[0] == &"_told").map(
		func(call: Array) -> String: return call[1][0])
	told.sort()
	var caster := world.player.name
	assert_eq(told, ["Bramble_%s_1" % caster, "OilSlick_%s_1" % caster])


func test_a_persons_copy_of_oil_and_plants_burns_when_the_server_says() -> void:
	var world := await _first_world()
	_join_the_server()
	var made := _oil_and_thorns(world)
	await wait_physics_frames(3)
	_set_alight(world, made)
	await wait_physics_frames(3)
	var thorns: Bramble = made[1]
	assert_false(made[0].is_queued_for_deletion() or thorns.is_burning(), "lit by its own fire")
	for fire: Node in get_tree().get_nodes_in_group("fires"):
		if fire is Hazard:
			fire.free()  # (burnt out, so that what is seen next is the oil's own)
	made[0].heard([])
	thorns.heard([thorns.peril_box()])
	await wait_physics_frames(2)
	assert_true(thorns.is_burning(), "the thorns stand unburnt")
	assert_gt(_burning_ground(made[2]), 0, "no fire where the oil was")


## Only the machine that decides for a plant puts it out: a copy's stays alight under its own water
## until it is told, and goes out on that word.
func test_a_persons_copy_of_a_plant_goes_out_when_the_server_says() -> void:
	var world := await _first_world()
	_join_the_server()
	var made := _oil_and_thorns(world)
	await wait_physics_frames(3)
	var thorns: Bramble = made[1]
	thorns.heard([thorns.peril_box()])
	assert_false(Elements.burning(get_tree()).has(thorns), "not this machine's to put out")
	thorns.heard([])
	assert_false(thorns.is_burning(), "out")
	assert_false(thorns.is_queued_for_deletion(), "and standing")


## The server has not read a stroke yet when the person draws it (#339): its older word must not
## put the drawing out. A rival's drawing is still the server's to tell.
func test_a_persons_own_drawing_is_not_undone_by_the_servers_older_word() -> void:
	var world := await _first_world()
	_join_the_server()
	var at := world.player.global_position
	var own := ArenaSpawns.add_person(world, multiplayer.get_unique_id(), at + Vector2(40, 0))
	own.set_physics_process(false)
	_hear(own, false, Color.BLUE)  # (the last spell's color)
	own.casting = true
	own.cast_color = Color.RED
	_hear(own, false, Color.BLUE)
	assert_true(own.casting, "the drawing went out")
	assert_eq(own.cast_color, Color.RED, "it took the last spell's color")
	var rival := ArenaSpawns.add_person(world, 2, at + Vector2(80, 0))
	rival.set_physics_process(false)
	_hear(rival, true, Color.RED)
	WizardNet.follow(rival)
	assert_true(rival.casting, "a rival is not seen drawing")
	assert_eq(rival.cast_color, Color.RED)
	# one thrown into a fight has the game draw for them, on the server alone
	_hear(own, true, Color.BLUE)
	own.rage_time = 5.0
	WizardPredict.step(own, 1.0 / 60.0)
	assert_true(own.casting, "the drawing the game does for them is not seen")
	assert_eq(own.cast_color, Color.BLUE, "in the color of an older one")


## What the server's synchronizer brings a wizard about its drawing, as the engine sets it.
func _hear(wizard: Wizard, drawing: bool, color: Color) -> void:
	var sync := wizard.get_node(^"Sync") as MultiplayerSynchronizer
	for path: NodePath in sync.replication_config.get_properties():
		var property := String(path.get_concatenated_subnames())
		if property.ends_with("casting"):
			wizard.set(property, drawing)
		elif property.ends_with("cast_color"):
			wizard.set(property, color)


## A stroke that is right and costs too much is a miss, as it is for a person alone (#339).
func test_a_cast_too_dear_for_a_person_on_the_dedicated_server_is_a_miss() -> void:
	var world := await _first_world()
	_join_the_server()
	var before := world.state.stats.misses
	world.casting.told("alarm", "", Color.WHITE, false, 0.9, 0, 1)
	assert_eq(world.state.stats.misses, before + 1)


## Lightning lifts the dark on a person's screen, so what it shows there is seen by the judgment
## too, wherever the server's own wizard stands (#339).
func test_lightning_lifts_an_eclipse_for_whoever_it_strikes_near() -> void:
	var world := await _world_on_the_server([1, 0])
	var from := world.player.global_position + Vector2(3000, -40)
	var looker := ArenaSpawns.add_wizard(world, PartsLook.DEFAULT_LOOK, from)
	var other := ArenaSpawns.add_wizard(world, PartsLook.DEFAULT_LOOK, from + Vector2(300, 0))
	for wizard: Wizard in [looker, other]:
		wizard.set_physics_process(false)
	var dark := Eclipse.new()
	world.add_child(dark)
	dark._age = Eclipse.DEEPEN  # (the dark has settled: a server left alone soon leaves the world)
	assert_false(_is_told_of(world, looker, other), "no dark to lift")
	ScreenFlash.strike(get_tree(), looker.center())
	var seen := false
	for tick in 8:
		await wait_physics_frames(1)
		seen = seen or _is_told_of(world, looker, other)
	assert_true(seen, "nothing is made out by the flash")
	await wait_seconds(0.8)
	assert_false(_is_told_of(world, looker, other), "the dark does not come back")


## Whether the dedicated server would tell this wizard's person of the other.
func _is_told_of(world: World, looker: Wizard, other: Wizard) -> bool:
	return Net.interest.shows(looker, Eyes.new(looker), Net.interest.view_of(world, looker), other)


## A slick of oil and a thicket beside the person's wizard, as a cast makes them, and the spot the
## oil lies on.
func _oil_and_thorns(world: World) -> Array:
	var at := world.player.global_position
	var made := []
	for spell: String in ["Oil Slick", "Bramble"]:
		var across := 90.0 if spell == "Oil Slick" else -90.0
		var line := PackedVector2Array([at + Vector2(across - 40.0, -10.0),
			at + Vector2(across + 40.0, -10.0)])
		world.player.made.erase(spell)
		world.spawn_spell(spell, "positional", at, 0.0, {"number": 1, "line": line}, world.player)
		made.append(_named(world.player.made[spell]))
	made.append((made[0] as Node2D).global_position)
	return made


func _set_alight(world: World, made: Array) -> void:
	Hazard.place(world, made[2], 40.0, 3.0)
	var box: Rect2 = made[1].peril_box()
	Hazard.place(world, Vector2(box.get_center().x, box.end.y - 14.0), 40.0, 3.0)


## The patches of burning ground over a spot.
func _burning_ground(spot: Vector2) -> int:
	return get_tree().get_nodes_in_group("fires").filter(func(fire: Node) -> bool:
		return fire is Hazard and fire.global_position.distance_to(spot) < 80.0).size()
