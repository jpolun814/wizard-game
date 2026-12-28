extends GutTest

## A bat pushed past the world's end must turn back inward even when the next frames are shorter
## than the frame that carried it past (#403).


func test_bat_turns_inward_on_uneven_frames() -> void:
	var flock := CritterFlock.new()
	flock.bats = true
	flock.span = Vector2(0.0, 500.0)
	flock.sky = 400.0
	flock.seed_value = 1
	add_child_autofree(flock)
	flock.set_process(false)
	var sprite := flock.get_child(0) as Sprite2D
	sprite.position.x = -5.0
	flock._process(0.1)
	var after_first := sprite.position.x
	flock._process(0.01)
	var after_second := sprite.position.x
	assert_gt(after_second, after_first, "bat past left edge must head right")

	sprite.position.x = 505.0
	flock._process(0.1)
	var right_first := sprite.position.x
	flock._process(0.01)
	var right_second := sprite.position.x
	assert_lt(right_second, right_first, "bat past right edge must head left")
