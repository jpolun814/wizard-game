extends "res://tests/support/brain_test.gd"

## A spell that keeps its place in points of its own leaves its node at the world's origin: what
## asks where a danger is must ask the danger, not its node (#394).

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	super()


func _floor(col: int) -> Vector2:
	return TestStage.floor_spot(_lab, col)


func _add(node: Node) -> Node:
	_lab.add_child(node)
	_made.append(node)
	return node


## A thicket along the floor between two columns.
func _bramble(from_col: int, to_col: int) -> Bramble:
	var thorns := Bramble.new()
	thorns.line = PackedVector2Array([_floor(from_col), _floor(to_col)])
	_add(thorns)
	return thorns


## The tiles a Bloodhound standing at `at` takes to be dangerous on its way to `goal`.
func _hounded(at: Vector2, goal := Vector2.INF) -> Dictionary:
	var hound: Hound = load(Hound.SCENE).instantiate()
	hound.caster = _me
	hound.position = at
	_add(hound)
	hound.set_physics_process(false)
	hound._mark_danger(goal if goal != Vector2.INF else _floor(20))
	return hound._danger


## The tile a hound's feet are in when it stands there.
func _tile_at(feet: Vector2) -> Vector2i:
	return Vector2i((feet + Vector2(0.0, -4.0)) / float(ArenaGen.TILE))


func test_a_hound_marks_thorns_along_their_whole_length() -> void:
	_bramble(-8, 14)
	var marked := _hounded(_floor(-12))
	for col: int in [-7, 3, 13]:
		assert_true(marked.has(_tile_at(_floor(col))), "thorns at column %d" % col)
	assert_false(marked.has(_tile_at(_floor(18))), "none past their end")


func test_a_hound_still_marks_the_hail() -> void:
	var hail := Hailstorm.new()
	var from := _floor(0) + Vector2(0.0, -60.0)
	hail.line = PackedVector2Array([from, from + Vector2(320.0, 0.0)])
	hail.setup("Hailstorm", from, 0.0)
	_add(hail)
	var marked := _hounded(_floor(-12))
	assert_true(marked.has(_tile_at(_floor(1))), "under its near end")
	assert_true(marked.has(_tile_at(_floor(9))), "under its far end")


## A lake's surge is as wide as the lake, and its node is at the lake's left end.
func test_a_hound_marks_a_lava_surge_across_the_lake() -> void:
	var surge := LavaSurge.new()
	surge.width = 400.0
	surge.position = _floor(-4)
	surge.seconds = LavaSurge.BUBBLING + 0.5
	_add(surge)
	surge.set_physics_process(false)
	var marked := _hounded(_floor(-12))
	assert_true(marked.has(_tile_at(_floor(-4) + Vector2(390.0, 0.0))), "its far end")


func test_an_ai_knows_its_own_thorns_still_lie_under_the_rival() -> void:
	var thorns := _bramble(-6, 4)
	_me.made["Bramble"] = [thorns]
	var spell: Spell = SpellData.spells["Bramble"]
	for col: int in [-5, 0, 3]:
		assert_true(_brain.attack.still_there(spell, {"center": _floor(col) + Vector2(0.0, -24.0)}),
			"under them at column %d" % col)
	assert_false(_brain.attack.still_there(spell, {"center": _floor(9) + Vector2(0.0, -24.0)}),
		"past their end")


## What keeps its node at the origin is seen where it is.
func test_an_ai_sees_spores_and_a_breath_of_fire_where_they_are() -> void:
	_me.global_position = _floor(-30)
	_rival = _wizard_at(_floor(-26))
	await wait_physics_frames(2)
	_me.eyes.snap()
	assert_false(_me.eyes.sees_point(Vector2.ZERO), "the world's origin is out of its sight")
	var spores := SporePuff.new()
	spores.dice = _lab.state.dice.branch()
	spores.caster = _rival
	_add(spores)
	var breath := FireBreath.new()
	breath.dice = _lab.state.dice.branch()
	breath.caster = _rival
	_add(breath)
	await wait_physics_frames(3)
	_brain.notice.look()
	var known: Array = _brain.notice.bearing_on(&"danger", _floor(-26))
	assert_true(known.has(spores), "spores")
	assert_true(known.has(breath), "fire breath")


## Stones fall a long way: the floor under a high storm is dangerous, and a hound knows it.
func test_a_hound_marks_the_floor_far_under_a_storm() -> void:
	_storm(_floor(0) + Vector2(0.0, -400.0), 320.0)
	assert_true(_hounded(_floor(-12)).has(_tile_at(_floor(5))))


func test_a_hound_marks_the_floor_far_under_a_blizzard() -> void:
	var snow := Blizzard.new()
	snow.polygon = PackedVector2Array([Vector2(0, -60), Vector2(320, -60), Vector2(320, 60),
		Vector2(0, 60)])
	_add(snow)
	var at := _floor(0) + Vector2(0.0, -400.0)
	snow.setup("Blizzard", at, 0.0)
	snow.set_physics_process(false)
	assert_true(_hounded(_floor(-12)).has(_tile_at(_floor(5))))


## Only the part of a danger on the way is asked about.
func test_a_hound_asks_only_toward_where_it_is_going() -> void:
	_bramble(-20, 30)
	var marked := _hounded(_floor(-12), _floor(-6))
	assert_true(marked.has(_tile_at(_floor(-8))), "on its way")
	assert_false(marked.has(_tile_at(_floor(25))), "far beyond where it goes")


func _storm(from: Vector2, wide: float) -> Hailstorm:
	var hail := Hailstorm.new()
	hail.line = PackedVector2Array([from, from + Vector2(wide, 0.0)])
	hail.setup("Hailstorm", from, 0.0)
	_add(hail)
	hail.set_physics_process(false)
	return hail


## An avalanche of the test's own on the floor, running east from column `from`.
func _avalanche(from: int, into: float) -> Avalanche:
	var slide := Avalanche.new()
	var floors := PackedInt32Array()
	floors.resize(200)
	floors.fill(int(_floor(from).y / ArenaGen.TILE))
	slide.floors = floors
	_add(slide)
	slide.set_physics_process(false)
	slide._slot = 0
	slide._from = int(_floor(from).x / ArenaGen.TILE)
	slide._way = 1
	slide._length = 40
	slide.seconds = Avalanche.FIRST + into
	return slide


func test_a_hound_marks_an_avalanche_where_it_rumbles_and_runs() -> void:
	var slide := _avalanche(20, 0.5)
	assert_true(_hounded(_floor(-12), _floor(40)).has(_tile_at(_floor(20))), "the slope that rumbles")
	slide.seconds = Avalanche.FIRST + Avalanche.WARNING + 1.0
	var front := _floor(20) + Vector2(Avalanche.SPEED, 0.0)
	assert_true(_hounded(_floor(-12), _floor(45)).has(_tile_at(front)), "the front that runs")


func test_an_ai_sees_an_avalanche_where_it_is() -> void:
	var slide := _avalanche(20, 0.5)
	assert_false(_brain.notice.bearing_on(&"danger", _floor(20)).has(slide), "out of its sight")
	_me.global_position = _floor(20)
	await wait_physics_frames(2)
	_me.eyes.snap()
	assert_true(_brain.notice.bearing_on(&"danger", _floor(20)).has(slide), "before its eyes")


## With none running there is nothing to see, at the world's origin or anywhere.
func test_no_avalanche_is_seen_between_slides() -> void:
	var slide := _avalanche(20, 500.0)
	_me.global_position = _floor(0)
	await wait_physics_frames(2)
	_me.eyes.snap()
	_brain.notice.look()
	assert_false(_brain.notice.bearing_on(&"danger", Vector2.ZERO).has(slide))


func test_an_ai_knows_the_closing_walls_once_one_is_before_its_eyes() -> void:
	var walls := ClosingWalls.new()
	walls.state = _lab.state
	_add(walls)
	walls.set_physics_process(false)
	walls._age = 10000.0
	assert_gt(walls.closed(), 0.0, "the walls have moved")
	_me.global_position = Vector2(walls.safe_left() + 120.0, _floor(0).y)
	await wait_physics_frames(2)
	_me.eyes.snap()
	_brain.notice.look()
	assert_true(_brain.notice.bearing_on(&"danger", Vector2.ZERO).has(walls))


## Thorns are not known of just because the world's origin, where their node is, is in sight.
func test_an_ai_does_not_know_of_thorns_it_cannot_see() -> void:
	var thorns := _bramble(36, 42)
	_me.global_position = _floor(0)
	await wait_physics_frames(2)
	_me.eyes.snap()
	assert_true(_me.eyes.sees_point(Vector2.ZERO), "the origin is in sight")
	_brain.notice.look()
	assert_false(_brain.notice.bearing_on(&"danger", _floor(38)).has(thorns))


## A storm is seen by its cloud: standing where its stones fall shows an AI no storm it cannot see.
func test_an_ai_does_not_know_of_a_storm_whose_cloud_it_cannot_see() -> void:
	_me.global_position = _floor(0)
	await wait_physics_frames(2)
	_me.eyes.snap()
	var hail := _storm(_floor(0) + Vector2(-160.0, -500.0), 320.0)
	assert_true(hail.danger_at(_me.center()), "the AI stands where the stones fall")
	var cloud := _floor(0) + Vector2(0.0, -500.0)
	assert_false(_me.eyes.sees_point(cloud), "the cloud is out of its view")
	_brain.notice.look()
	assert_false(_brain.notice.bearing_on(&"danger", _floor(0)).has(hail))


## What a look ahead finds off the straight way is marked by the search that follows, or the hound
## would search again and again for the same path.
func test_a_hound_marks_what_it_finds_ahead_off_its_way() -> void:
	_bramble(8, 12)
	var at := _floor(-12)
	var goal := _floor(-6)
	var there := _tile_at(_floor(10))
	var marked := _hounded(at, goal)
	assert_false(marked.has(there), "off its way, so not asked about yet")
	var hound: Hound = _made[-1]
	hound._path = [_tile_at(at), there]
	hound._next = 1
	assert_true(hound._danger_ahead(), "found by looking ahead")
	hound._mark_danger(goal)
	assert_true(hound._danger.has(there))
	assert_false(hound._danger_ahead(), "nothing new to search for")
