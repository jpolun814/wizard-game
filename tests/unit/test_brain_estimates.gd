extends "res://tests/support/brain_test.gd"

## What an AI wizard works out and keeps for later: each test holds one fault found in reading the
## brain (the issue's number is by it).


# --- an estimate is kept with all it depends on (#213) ---


func test_a_creature_hurt_before_it_was_seen_is_judged_as_tough_as_it_is() -> void:
	var mob := _creature_at(_me.global_position + Vector2(150.0, 0.0))
	mob.set_physics_process(false)
	mob._spawn = 0.0
	mob.max_hp = 100
	mob.hp = 50
	_brain.creatures.hp_of(mob)
	mob.take_damage(10, "", false, _me)
	assert_almost_eq(_brain.creatures.hp_of(mob), 40.0, 1.0, "100 in all, and 40 of it left")

	# a blow it did not see is not taken for part of the next one it does
	mob.global_position.x += 3000.0
	mob.take_damage(20, "", false, _me)
	mob.global_position.x -= 3000.0
	mob.take_damage(5, "", false, _me)
	_brain.creatures.hp_of(mob)
	mob.take_damage(5, "", false, _me)
	assert_almost_eq(_brain.creatures.hp_of(mob), 10.0, 1.0)


func test_where_the_walking_ends_is_kept_with_how_near_was_asked() -> void:
	var cells := TileGrid.new(Vector2i(40, 8))
	for x in range(0, 21):
		cells.put(Vector2i(x, 5), ArenaGen.STONE)
	var map := MoveMap.new(cells, 7)
	var tile := Vector2i(15, 4)
	assert_false(map.turns(tile, 3), "the floor goes on for five columns more")
	assert_true(map.turns(tile, 9))
	assert_false(map.turns(tile, 3))


func test_a_line_of_sight_is_kept_with_where_it_is_from() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(20.0, 300.0)
	wall.add_child(shape)
	_lab.add_child(wall)
	wall.global_position = _me.center() + Vector2(150.0, 0.0)
	await wait_physics_frames(2)
	var to := _me.center()
	assert_true(_brain.threat._clear(1, to + Vector2(80.0, 0.0), to))
	assert_false(_brain.threat._clear(1, to + Vector2(250.0, 0.0), to), "the wall is between them")
	wall.free()
