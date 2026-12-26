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


## A wizard who has left the game is a freed node, which a turret still holds.
func test_a_turret_whose_wizard_has_left_holds_its_fire() -> void:
	var gone := _wizard(Vector2(-100.0, 0.0))
	var turret := _mob("turret", Vector2(220.0, 0.0), {"player": gone})
	turret.first_shot = 0.1
	gone.free()
	await wait_physics_frames(60)
	assert_eq(_bolts, 0)
	assert_null(turret.prey.target())
	turret.free()


## A shot charged at a decoy is loosed at what was chosen when the tick began, though the step that
## tick takes may put the decoy out of reach and leave no one else.
func test_a_shot_goes_at_the_mark_it_was_given() -> void:
	_quarry.fade_time = 1000.0
	var turret := _turret()
	var decoy := _decoy(Vector2(0.0, 0.0))
	await wait_physics_frames(2)
	turret.set_physics_process(false)
	decoy.position += Vector2(4000.0, 0.0)  # out of anyone's notice
	turret._shoot(MobKind.load_all()["turret"].shot, decoy)
	assert_eq(_bolts, 1)
	turret.free()


## A tether from a wizard to the quarry, left to run a few ticks.
func _tether(from: Wizard) -> Leech:
	var leech := Leech.new()
	leech.caster = from
	leech.target = _quarry
	_lab.add_child(leech)
	return leech


func test_a_leech_lets_go_of_a_wizard_who_fades() -> void:
	var from := _wizard(Vector2(-150.0, 0.0))
	var leech := _tether(from)
	await wait_physics_frames(5)
	assert_true(is_instance_valid(leech), "holds while both are seen")
	_quarry.fade_time = 1000.0
	await wait_physics_frames(5)
	assert_false(is_instance_valid(leech), "lost from sight")
	from.free()


## A caster who fades can still see the one on the tether.
func test_a_leech_holds_when_its_caster_fades() -> void:
	var from := _wizard(Vector2(-150.0, 0.0))
	var leech := _tether(from)
	from.fade_time = 1000.0
	await wait_physics_frames(5)
	assert_true(is_instance_valid(leech))
	leech.free()
	from.free()


## Whoever hexed a wizard sees them faded or not, and so still holds them.
func test_a_leech_holds_a_faded_wizard_its_caster_hexed() -> void:
	var from := _wizard(Vector2(-150.0, 0.0))
	var hex := Hex.new()
	hex.caster = from
	hex.target = _quarry
	_lab.add_child(hex)
	var leech := _tether(from)
	_quarry.fade_time = 1000.0
	await wait_physics_frames(5)
	assert_true(is_instance_valid(leech))
	leech.free()
	hex.free()
	from.free()
