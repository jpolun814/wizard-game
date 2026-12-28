extends GutTest

## #419: the water a spell has spilled or taken up lies the same for one who comes into the waiting
## room late, and is taken once, from one who was there first (see StandingCasts._poured).

var _lab: Lab


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(20)


func after_each() -> void:
	Net.scene = ""
	Net._scenes = {}
	Net._later = {}
	TestStage.close(_lab)


func test_the_water_a_wave_spills_is_told() -> void:
	var from := TestStage.floor_spot(_lab, -20)
	TestStage.reset_wizard(_lab.player, from)
	var surf: Spell = SpellData.spells["Tide Surf"]
	_lab.casting.by("Tide Surf", surf.targeting, SpellSweep.origin_for(surf, from), 0.0,
		SpellSweep.info_for("Tide Surf", _lab.player, from), _lab.player)
	await wait_seconds(3.5)
	var puddle: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.loose:
			puddle = pond
	assert_not_null(puddle, "the wave spilled nothing")
	if puddle == null:
		return
	await wait_seconds(1.0)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	var had := puddle.grid.total()
	var place := puddle.global_position
	var wet := PondQueries.wet_box(puddle)
	_as_built()
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	var made: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.loose and pond.global_position.distance_to(place) < 1.0:
			made = pond
	assert_not_null(made, "the ground is dry there")
	if made != null:
		assert_almost_eq(made.grid.total(), had, had * 0.02 + 0.02)
		assert_almost_eq(PondQueries.wet_box(made).get_center().x, wet.get_center().x, 48.0)


func test_a_pool_water_was_taken_from_is_told_and_a_still_one_is_not() -> void:
	var pool := get_tree().get_first_node_in_group("ponds") as Pond
	pool.ensure_grid()
	assert_eq(_lab.standing.water(), [], "a pool nobody touched is sent")
	var full := pool.grid.total()
	assert_gt(PondQueries.draw_off(pool, pool.grid.world_rect(), 5.0), 4.9)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	_as_built()  # (the newcomer's pool)
	pool.ensure_grid()
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_almost_eq(pool.grid.total(), full - 5.0, 0.5)


## One cast of water in the instant before the word came does not lose a newcomer the whole of it.
func test_a_newcomer_that_has_moved_water_of_its_own_still_takes_the_word() -> void:
	PondQueries.spill(_lab, _lab.terrain(), TestStage.floor_spot(_lab, -20), 4.0)
	await wait_physics_frames(2)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	_as_built()
	var theirs := _puddles().size()
	PondQueries.spill(_lab, _lab.terrain(), TestStage.floor_spot(_lab, -7), 4.0)
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), theirs + 2, "its own puddle, and the one it is told of")


## (who came after whom is what each said as it came: see Net.came_later)
func test_the_water_of_one_who_came_after_is_not_taken() -> void:
	PondQueries.spill(_lab, _lab.terrain(), TestStage.floor_spot(_lab, -20), 4.0)
	await wait_physics_frames(2)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	_as_built()
	var before := _puddles().size()
	Net.scene = "lab"
	Net._said_scene("lab", true)  # (they come in: this machine was here)
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), before, "a newcomer's water is taken")
	Net._said_scene("lab", false)  # (they say where they are to one who has just connected)
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), before + 1, "and the word of one who was here first is not")


func test_a_newcomer_takes_the_first_tellers_water_alone() -> void:
	var at := TestStage.floor_spot(_lab, -20)
	PondQueries.spill(_lab, _lab.terrain(), at, 4.0)
	await wait_seconds(1.0)
	var told: Array = _lab.standing.water()
	var shifted: Array = told.duplicate(true)
	for word: Array in shifted:
		word[0] += Vector2(6.0, 0.0)
		word[2] = Rect2((word[2] as Rect2).position + Vector2(6.0, 0.0), (word[2] as Rect2).size)
	# one who comes in is told by every friend there, each a little differently
	_as_built()
	_lab.standing._poured(told)
	_lab.standing._poured(shifted)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), told.filter(func(w: Array) -> bool: return w[1]).size())


func _puddles() -> Array:
	return get_tree().get_nodes_in_group("ponds").filter(func(p: Pond) -> bool: return p.loose)


## The water as a machine that has just built the world has it.
func _as_built() -> void:
	_lab.standing._water_heard = false
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.loose:
			pond.free()
		else:
			pond.stirred = false
			pond.grid = null
