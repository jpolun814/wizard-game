extends "res://tests/support/cover_test.gd"

## The haze behind smoke (SmokeVeil) is there whenever any of the smoke is on the screen, wherever
## the middle of it lies: one who looks sees past it no more than anyone else does (#424).


## What the screen shows of the world, once the camera is on the wizard looking.
func _seen() -> Rect2:
	var camera: Camera2D = _lab.player.get_node("Camera2D")
	_lab.player.global_position = _me.global_position
	_lab.player.reset_physics_interpolation()
	camera.reset_smoothing()
	await wait_process_frames(3)
	var viewport := _lab.get_viewport()
	var to_world := viewport.get_canvas_transform().affine_inverse()
	return Rect2(to_world * Vector2.ZERO, Vector2.ZERO).expand(
		to_world * viewport.get_visible_rect().size)


## A bank of smoke along a straight line, fully grown.
func _bank(from: Vector2, to: Vector2) -> SmokeScreen:
	var smoke := SmokeScreen.new()
	for k in 25:
		smoke.line.append(from.lerp(to, k / 24.0))
	_lab.add_child(smoke)
	_made.append(smoke)
	smoke.set_physics_process(false)
	smoke._age = SmokeScreen.THICKEN
	return smoke


## How much the haze hides at a point of the world, from 0 to 1, once it has been worked out again.
func _hazed(point: Vector2) -> float:
	await wait_process_frames(SmokeVeil.EVERY * 2)
	var veil: SmokeVeil = get_tree().get_first_node_in_group("smoke_veil")
	var viewport := _lab.get_viewport()
	var at: Vector2 = (viewport.get_canvas_transform() * point) / viewport.get_visible_rect().size
	assert_true(Rect2(0.0, 0.0, 1.0, 1.0).has_point(at), "the point is on the screen")
	return veil._image.get_pixel(int(at.x * SmokeVeil.COLS), int(at.y * SmokeVeil.ROWS)).r


func test_a_bank_whose_middle_is_off_the_side_of_the_screen_still_hazes() -> void:
	var seen := await _seen()
	var from := _lab.player.center()
	var left := seen.end.x - 150.0
	var smoke := _bank(Vector2(left, from.y), Vector2(seen.end.x + 550.0, from.y))
	assert_gt(smoke.global_position.x, seen.end.x + SmokePlume.WIDTH * 0.5, "its middle")
	assert_almost_eq(await _hazed(Vector2(seen.end.x - 20.0, from.y)), 1.0, 0.01, "behind it")
	assert_eq(await _hazed(Vector2(seen.position.x + 40.0, from.y)), 0.0, "no smoke between")


func test_a_bank_whose_middle_is_over_the_top_of_the_screen_still_hazes() -> void:
	var seen := await _seen()
	var from := _lab.player.center()
	var x := from.x + 200.0
	# (from the height of the one looking to as far over the top edge, and a little more)
	var smoke := _bank(Vector2(x, from.y + 40.0),
		Vector2(x, 2.0 * seen.position.y - from.y - 80.0))
	assert_lt(smoke.global_position.y, seen.position.y, "its middle")
	var behind := Vector2(from.x + 400.0, seen.position.y + 60.0)
	assert_gt(Sight.smoke_between([smoke], from, behind), SmokePlume.DEPTH + SmokeVeil.FEATHER)
	assert_almost_eq(await _hazed(behind), 1.0, 0.01, "behind it")
	assert_eq(await _hazed(Vector2(from.x - 300.0, from.y)), 0.0, "no smoke between")
