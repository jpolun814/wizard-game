extends GutTest

## What an AI wizard does in the worlds where nobody walks: the sky, and the sea.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


## The first world of a match in this biome, with one AI wizard awake in it and nobody else about.
func _alone_in(biome: String) -> Wizard:
	_host.state.first_biome = biome
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	var me: Wizard = null
	for seat: Wizard in world.seats:
		if me == null and is_instance_valid(seat) and seat.brain != null:
			me = seat
		elif is_instance_valid(seat):
			seat.untouchable = 1.0e9
			seat.global_position.x = world.view_limits.end.x - 100.0
			seat.set_physics_process(false)
	me.brain.dormant = false
	return me


## The sky ends with nothing to see there, so a place to look at may lie past its end. Having felt
## the end, it goes to look somewhere else (#319).
func test_it_does_not_press_against_the_bottom_of_the_sky() -> void:
	var me := await _alone_in("sky")
	var brain: SkyBrain = me.brain
	for page: Node in me.get_tree().get_nodes_in_group("pages"):
		page.free()
	me.global_position = Vector2(me.global_position.x, SurfaceGen.SKY_BOTTOM_ROW * 32.0 - 200.0)
	await wait_physics_frames(3)
	var here: Vector2i = brain.explore.square_of(me.global_position)
	# all it can fly in for a long way to either side has been looked at
	for x in range(-8, 9):
		for y in range(here.y + 1):
			brain.explore.explored[Vector2i(here.x + x, y)] = true
	var pressed := 0
	for _k in 300:
		await wait_physics_frames(1)
		if me.edge_touch.y > 0.0:
			pressed += 1
	gut.p("pressed %d of 300 frames, looking at %s from %s" % [pressed, brain.goals.get("_look"),
		me.global_position])
	assert_lt(pressed, 150, "frames of five seconds against the end of the sky")
