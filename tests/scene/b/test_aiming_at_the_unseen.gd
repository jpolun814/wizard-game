extends CreatureStage

## What aims at a wizard does not aim at one faded from sight, or at one who has fallen.

var _quarry: Wizard
var _bolts := 0


func before_each() -> void:
	super()
	_quarry = _wizard(Vector2.ZERO)
	_bolts = 0
	_lab.child_entered_tree.connect(_count)
	await wait_physics_frames(2)


func after_each() -> void:
	_lab.child_entered_tree.disconnect(_count)
	_quarry.free()
	await super()


func _count(node: Node) -> void:
	if node is EnemyBolt:
		_bolts += 1


func _sentinel() -> Sentinel:
	var sentinel := Sentinel.new()
	sentinel.position = _spot + Vector2(220.0, 0.0)
	sentinel.first_shot = 0.1
	sentinel.interval = 0.2
	_lab.add_child(sentinel)
	return sentinel


func _turret() -> Mob:
	var turret := _mob("turret", Vector2(220.0, 0.0), {"player": _quarry})
	turret.first_shot = 0.1
	return turret


func test_a_sentinel_does_not_shoot_at_a_faded_wizard() -> void:
	_quarry.fade_time = 1000.0
	var sentinel := _sentinel()
	await wait_physics_frames(60)
	assert_eq(_bolts, 0, "unseen")
	_quarry.fade_time = 0.0
	await wait_physics_frames(60)
	assert_gt(_bolts, 0, "seen again")
	sentinel.free()


func test_a_turret_does_not_shoot_at_a_faded_wizard() -> void:
	_quarry.fade_time = 1000.0
	var turret := _turret()
	await wait_physics_frames(90)
	assert_eq(_bolts, 0, "unseen")
	_quarry.fade_time = 0.0
	await wait_physics_frames(90)
	assert_gt(_bolts, 0, "seen again")
	turret.free()


func test_a_turret_does_not_shoot_at_a_fallen_wizard() -> void:
	_quarry.dead = true
	var turret := _turret()
	await wait_physics_frames(90)
	assert_eq(_bolts, 0)
	turret.free()


## A charge begun is dropped with its mark, not held back to fly the moment they show again.
func test_a_turret_gives_up_its_charge_when_the_wizard_fades() -> void:
	var turret := _turret()
	await wait_physics_frames(12)
	assert_eq(_bolts, 0, "still charging")
	_quarry.fade_time = 1000.0
	await wait_physics_frames(90)
	_quarry.fade_time = 0.0
	await wait_physics_frames(3)
	assert_eq(_bolts, 0)
	turret.free()


func test_a_leech_does_not_find_a_faded_wizard() -> void:
	var from := _wizard(Vector2(-150.0, 0.0))
	await wait_physics_frames(2)
	assert_eq(Leech.pick(get_tree(), from, 0.0), _quarry)
	_quarry.fade_time = 1000.0
	assert_null(Leech.pick(get_tree(), from, 0.0))
	from.free()
