extends CreatureStage

## Touches that were worked out from a distance or a point are asked of the shapes (#409): each
## counts where they overlap by 2 px and not where they are 2 px clear.


func _still(node: Node) -> void:
	_lab.add_child(node)
	node.set_physics_process(false)


## A shot that is a circle of a size, at a place.
func _shot(at: Vector2, radius: float) -> Area2D:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var shot := Touching.area(shape)
	shot.add_to_group("shots")
	shot.position = at
	_lab.add_child(shot)
	return shot


func test_a_black_hole_swallows_a_shot_that_reaches_into_it() -> void:
	var hole := BlackHole.new()
	_still(hole)
	hole.global_position = _spot + Vector2(0.0, -400.0)
	var rim := BlackHole.SWALLOW_RADIUS
	var into := _shot(hole.global_position + Vector2(rim + 8.0, 0.0), 10.0)
	var clear := _shot(hole.global_position + Vector2(-rim - 12.0, 0.0), 10.0)
	hole._swallow_shots()
	assert_true(into.is_queued_for_deletion(), "2 px into it")
	assert_false(clear.is_queued_for_deletion(), "2 px clear of it")
	hole.free()
