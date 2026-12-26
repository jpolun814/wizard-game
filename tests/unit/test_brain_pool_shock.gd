extends "res://tests/support/brain_test.gd"

## Lightning in a pool: the AI counts the shock for whoever else is in the water with the one it
## casts at, itself too (#373).

const DRY := Vector2(-60.0, -140.0)

var _surface := 0.0


## What a Spark is worth at a rival under water, with the caster and a second rival where they are.
func _worth(me_at: Vector2, other_at: Vector2) -> float:
	var pool: Pond = null
	for pond: Pond in _lab.get_tree().get_nodes_in_group("ponds"):
		if not pond.lava:
			pool = pond
	_surface = pool.global_position.y
	var bed := Vector2(pool.global_position.x + pool.width * 0.25, _surface + 80.0)
	_me.ledger = Ledger.of(["Spark"])
	_me.global_position = bed + Vector2(150.0, 0.0)  # (it sees into the water from in it)
	_rival = _wizard_at(bed)
	var other := _wizard_at(bed + other_at)
	await wait_physics_frames(5)
	_me.eyes.snap()
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat.my_rate = 5.0
	_brain.threat.refresh()
	_me.global_position = bed + me_at
	var worth := NAN
	for foe: Dictionary in _brain.picture.foes:
		if foe["w"] == _rival:
			assert_true(foe["submerged"], "the rival is under water")
			worth = _brain.attack.value("Spark", foe, 0.5, [])["value"]
	other.free()
	return worth


func test_a_second_rival_in_the_water_adds_to_it() -> void:
	var alone := await _worth(DRY, Vector2(100.0, -400.0))
	_rival.free()
	assert_gt(await _worth(DRY, Vector2(100.0, 0.0)), alone)


func test_its_own_feet_in_the_water_take_from_it() -> void:
	var dry := await _worth(DRY, Vector2(100.0, -400.0))
	_rival.free()
	assert_lt(await _worth(Vector2(150.0, 0.0), Vector2(100.0, -400.0)), dry)


## The shock takes whoever is in the water at all, not only those with their heads under it.
func test_wading_is_in_the_water_too() -> void:
	var dry := await _worth(DRY, Vector2(100.0, -400.0))
	_rival.free()
	assert_lt(await _worth(Vector2(150.0, -65.0), Vector2(100.0, -400.0)), dry)
	assert_false(_me.global_position.y - Wizard.BODY_HEIGHT > _surface, "its head is out")
