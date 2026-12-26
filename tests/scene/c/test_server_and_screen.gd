extends ServerStage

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
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = peer
	Net.server_drives = true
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
