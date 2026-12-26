extends "res://tests/support/brain_test.gd"

## What the AI makes of its rivals is worked out again when what it is worked out from has changed,
## and what it saw of the way between them is looked at again at every look (#391).

const NEAR := Vector2(200.0, 0.0)
const FAR := 20000.0

var _others: Array[Wizard] = []


func after_each() -> void:
	for other: Wizard in _others:
		other.free()
	_others.clear()
	super.after_each()


func _stands(off: Vector2) -> Wizard:
	var wizard := _wizard_at(_me.global_position + off)
	_others.append(wizard)
	return wizard


func _row(of: Wizard) -> Dictionary:
	for foe: Dictionary in _brain.picture.foes:
		if foe["w"] == of:
			return foe
	return {}


## Puts a rival this far off in the picture, on the ground it stands on.
func _place(of: Wizard, dist: float) -> void:
	var foe := _row(of)
	foe["dist"] = dist
	foe["feet"] = _me.global_position + Vector2(dist, 0.0)


func _see() -> void:
	await wait_physics_frames(3)
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.picture.refresh()


## A first look, with nothing kept from the looks its senses took.
func _look_afresh() -> void:
	_brain.threat._tables = {}
	_brain.threat.refresh()


func _look_again() -> void:
	await wait_physics_frames(roundi(AttackModel.reaction_median()
		* Engine.physics_ticks_per_second) + 2)
	_brain.threat.refresh()


func _rate(of: Wizard) -> float:
	return _brain.threat.rate_from(_row(of), _me.global_position)


func test_a_rival_who_walks_up_is_a_threat() -> void:
	var near := _stands(NEAR)
	var far := _stands(-NEAR)
	await _see()
	_place(far, FAR)
	_look_afresh()
	assert_gt(_rate(near), 0.0, "the near one may strike it")
	assert_eq(_rate(far), 0.0, "the far one is too far off to")
	_place(far, 150.0)
	await _look_again()
	assert_gt(_rate(far), 0.0, "and may once they have come up")


func test_what_is_put_between_them_counts_at_the_next_look() -> void:
	var near := _stands(NEAR)
	await _see()
	_look_afresh()
	var open := _rate(near)
	assert_gt(open, 0.0)
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(32.0, 96.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = _me.global_position + NEAR * 0.5 + Vector2(0.0, -48.0)
	_lab.add_child(wall)
	await _look_again()
	assert_lt(_rate(near), open, "what flies straight is stopped")
	wall.free()


func test_a_page_they_were_seen_to_take_counts_at_the_next_look() -> void:
	var near := _stands(NEAR)
	await _see()
	_look_afresh()
	var before := _rate(near)
	_brain.belief.record(near)["holds"]["Scythe"] = true
	_brain.belief.record(near)["copies"]["Scythe"] = 4
	await _look_again()
	assert_ne(_rate(near), before)
