extends CreatureStage

## A pull is an acceleration to every shot alike: it adds to the shot's own speed, and stays with it
## when the pull ends.

const FORCE := Vector2(900.0, 0.0)
const FRAMES := 30
const STEP := 1.0 / 60.0


## The speed a shot has sideways after being pulled for a while, and then left alone a frame.
func _pulled_speed(shot: Node2D, speed: Callable) -> float:
	shot.position = _spot + Vector2(0.0, -600.0)
	_lab.add_child(shot)
	shot.set_physics_process(false)
	for frame in FRAMES:
		shot.pull(FORCE, STEP)
		shot._physics_process(STEP)
	shot._physics_process(STEP)
	var out: float = speed.call()
	shot.free()
	return out


func test_hail_and_falling_rock_gain_what_a_pebble_does() -> void:
	var gained := FORCE.x * FRAMES * STEP
	var pebble := Pebble.new()
	_lab.add_child(pebble)
	pebble.setup("Pebble", _spot, -PI * 0.5)
	pebble.get_parent().remove_child(pebble)
	assert_almost_eq(_pulled_speed(pebble,
		func() -> float: return pebble._v.x + pebble._pulled.x), gained, 1.0, "pebble")
	var stone := HailStone.new()
	assert_almost_eq(_pulled_speed(stone, func() -> float: return stone._v.x), gained, 1.0, "hail")
	var rock := FallingRock.new()
	assert_almost_eq(_pulled_speed(rock, func() -> float: return rock._side), gained, 1.0, "rock")
