extends "res://tests/support/brain_test.gd"

## What the AI makes of its rivals is worked out again when what it is worked out from has changed,
## and what it saw of the way between them is looked at again at every look (#391).

const NEAR := Vector2(200.0, 0.0)
const FAR := 20000.0

var _others: Array[Wizard] = []


func before_each() -> void:
	await super.before_each()
	# (clear of the waiting room's lava pit at x=-192..96 when a rival stands NEAR to the right)
	_me.global_position = TestStage.floor_spot(_lab, -16)
	_me.eyes.snap()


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


## What a threat model that has kept nothing answers, asked of the same place.
func _fresh(of: Wizard) -> float:
	var threat := ThreatModel.new(_brain, _me)
	threat.my_rate = _brain.threat.my_rate
	threat.refresh()
	return threat.rate_from(_row(of), _me.global_position)


## The answer kept from the first look, then the one after `change`: it has to be what a model made
## afresh says, and not what was said before.
func _kept_equals_fresh(of: Wizard, change: Callable) -> void:
	_look_afresh()
	var before := _rate(of)
	assert_eq(before, _fresh(of), "at the first look")
	change.call()
	await _look_again()
	assert_eq(_rate(of), _fresh(of), "after it moved")
	assert_ne(_rate(of), before, "and it did change the answer")


func test_a_kept_answer_is_the_fresh_one_when_the_rival_moves() -> void:
	var near := _stands(NEAR)
	await _see()
	# (farther than `ThreatModel.GRAIN`: within it the tables are kept as they are)
	await _kept_equals_fresh(near, _place.bind(near, 600.0))


func test_a_kept_answer_is_the_fresh_one_when_the_ground_changes() -> void:
	var near := _stands(NEAR)
	await _see()
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(32.0, 96.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = _me.global_position + NEAR * 0.5 + Vector2(0.0, -400.0)
	_lab.add_child(wall)
	await _kept_equals_fresh(near, func() -> void: wall.position.y += 352.0)
	wall.free()


## A bank of smoke: what stands in `smoke_plumes` says how much of it lies on a line.
class Bank:
	extends Node2D

	func smoke_along(from: Vector2, to: Vector2) -> float:
		var crossed := Geometry2D.segment_intersects_circle(from, to, global_position, 40.0) >= 0.0
		return SmokePlume.DEPTH * 2.0 if crossed else 0.0


func test_a_kept_answer_is_the_fresh_one_when_smoke_moves() -> void:
	var near := _stands(NEAR)
	await _see()
	var smoke := Bank.new()
	smoke.add_to_group("smoke_plumes")
	smoke.position = _me.global_position + NEAR * 0.5 + Vector2(0.0, -400.0)
	_lab.add_child(smoke)
	await _kept_equals_fresh(near, func() -> void:
		smoke.position.y = _me.global_position.y + WizardShow.center_offset().y)
	smoke.free()
