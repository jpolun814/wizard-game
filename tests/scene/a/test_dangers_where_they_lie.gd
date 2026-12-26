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


## The tiles a Bloodhound standing at `at` takes to be dangerous.
func _hounded(at: Vector2) -> Dictionary:
	var hound: Hound = load(Hound.SCENE).instantiate()
	hound.caster = _me
	hound.position = at
	_add(hound)
	hound.set_physics_process(false)
	hound._mark_danger()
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
