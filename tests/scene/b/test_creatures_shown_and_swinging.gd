extends GutTest

## Creatures as another machine shows them, their swings, and what a giant's stomp reaches.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _spot: Vector2


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_spot = TestStage.floor_spot(_lab, -20)


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	# (the lab's own wizard stands out of everything's sight unless a test asks for it)
	_lab.player.set_physics_process(false)
	_put_player(Vector2(4000.0, -3000.0))


func after_each() -> void:
	for group: String in ["mobs", "decoys", "walls", "rocks", "climbables", "shots"]:
		for node: Node in _lab.get_tree().get_nodes_in_group(group):
			if not String(node.name).begins_with("Target") and not node.has_meta(&"lab"):
				node.queue_free()
	await wait_physics_frames(2)


func _put_player(off: Vector2) -> void:
	TestStage.reset_wizard(_lab.player, _spot + off)
	_lab.player.grace = 0.0


func _wizard(off: Vector2) -> Wizard:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.human = false
	wizard.position = _spot + off
	_lab.add_child(wizard)
	wizard.set_physics_process(false)
	return wizard


func _mob(kind: String, off := Vector2.ZERO, setting := {}) -> Mob:
	var mob: Mob = Arena.MOB_SCENE.instantiate()
	mob.kind = kind
	mob.position = _spot + off
	for key: String in setting:
		mob.set(key, setting[key])
	_lab.add_child(mob)
	return mob


func _picture(mob: Mob) -> AnimatedSprite2D:
	return mob.get_node("Visual")


func _decoy(off: Vector2) -> Decoy:
	var decoy := Decoy.new()
	decoy.state = _lab.state
	decoy.position = _spot + off
	_lab.add_child(decoy)
	return decoy


func _wall(off: Vector2) -> StoneWall:
	var wall := StoneWall.new()
	wall.wall_length = 120.0
	wall.wall_texture = _lab.earth_texture()
	_lab.add_child(wall)
	wall.setup("Stone Wall", _spot + off, -PI * 0.5)
	return wall


func test_raised_skeleton_falls_when_its_master_is_gone() -> void:
	for shown: bool in [false, true]:
		var master := _wizard(Vector2(60.0, 0.0))
		var risen := _mob("basic", Vector2.ZERO,
			{"master": master, "roams": true, "puppet": shown})
		await wait_physics_frames(60)
		assert_false(risen.is_dead(), "it stands while its master does (shown: %s)" % shown)
		master.queue_free()
		await wait_physics_frames(3)
		assert_true(risen.is_dead(), "it falls with its master gone (shown: %s)" % shown)


func test_vine_gone_under_a_climber_lets_them_step_off() -> void:
	var climber := _wizard(Vector2(-40.0, 0.0))
	var vine := Liana.new()
	vine.line = PackedVector2Array([_spot + Vector2(-40.0, -10.0), _spot + Vector2(-40.0, -200.0)])
	_lab.add_child(vine)
	climber.pad.record.climb = true
	assert_true(climber.vine.climb(), "it takes hold")
	vine.free()
	climber.pad.record.climb = false
	climber.pad.record.walk = 1.0
	assert_false(climber.vine.climb())
	assert_almost_eq(climber.air_vx, Wizard.SPEED, 0.1, "it steps off at a walk")
	climber.queue_free()


func test_shown_skeleton_rises_and_stands_where_it_was_raised() -> void:
	var master := _wizard(Vector2(60.0, 0.0))
	var risen := _mob("basic", Vector2.ZERO,
		{"master": master, "roams": true, "rises": true, "puppet": true})
	await wait_physics_frames(120)
	assert_eq(_picture(risen).speed_scale, 1.0)
	assert_eq(_picture(risen).animation, &"idle")
	assert_almost_eq(risen.global_position.x, _spot.x, 1.0)
	risen.call(&"_fell")
	await wait_physics_frames(240)
	assert_false(is_instance_valid(risen), "it is gone after its fall")
	master.queue_free()


func test_skeleton_whose_master_falls_as_it_rises_is_gone() -> void:
	var master := _wizard(Vector2(60.0, 0.0))
	var risen := _mob("basic", Vector2.ZERO, {"master": master, "roams": true, "rises": true})
	await wait_physics_frames(30)
	master.dead = true
	await wait_physics_frames(240)
	assert_false(is_instance_valid(risen))
	master.queue_free()


func test_skeleton_fights_one_another_machine_drives() -> void:
	var mine := _wizard(Vector2(-300.0, 0.0))
	var theirs := _wizard(Vector2(2000.0, -2000.0))
	mine.set(&"fade_time", 0.0)
	var own := _mob("basic", Vector2.ZERO, {"master": mine, "roams": true, "rises": true})
	var other := _mob("basic", Vector2(200.0, 0.0),
		{"master": theirs, "roams": true, "rises": true, "puppet": true})
	other.net_position = other.global_position
	await wait_physics_frames(180)
	assert_gt(own.global_position.x, _spot.x + 40.0, "it goes for the other's skeleton")
	mine.queue_free()
	theirs.queue_free()


func test_shown_creature_gets_up_from_a_faint() -> void:
	var mob := _mob("basic", Vector2.ZERO, {"puppet": true})
	mob.net_position = mob.global_position
	await wait_physics_frames(50)
	mob.faint(1.0)
	await wait_physics_frames(40)
	assert_true(mob.is_fainted())
	assert_eq(_picture(mob).animation, &"death")
	await wait_physics_frames(60)
	assert_false(mob.is_fainted())
	assert_eq(_picture(mob).animation, &"idle")


func test_shown_hound_gets_up_from_a_faint() -> void:
	var hound: Hound = load(Hound.SCENE).instantiate()
	hound.caster = _lab.player
	hound.puppet = true
	hound.position = _spot
	_lab.add_child(hound)
	await wait_physics_frames(2)
	hound.faint(0.5)
	await wait_physics_frames(60)
	assert_false(hound.is_fainted())


func test_shown_creature_walks_and_faces_as_its_driver_says() -> void:
	_put_player(Vector2(-60.0, 0.0))
	var mob := _mob("basic", Vector2.ZERO, {"puppet": true, "player": _lab.player})
	mob.net_position = mob.global_position
	mob.net_facing = 1.0
	await wait_physics_frames(60)
	assert_eq(mob.facing, 1.0, "standing, with this machine's wizard behind it")
	for k in 40:
		if k % 3 == 0:
			mob.net_position.x += 4.0
		await wait_physics_frames(1)
	assert_eq(_picture(mob).animation, &"walk")
	mob.net_swing = true
	await wait_physics_frames(5)
	assert_true(mob.is_drawing_back())
	assert_eq(mob.facing, 1.0, "drawing back")


func test_creature_faces_the_decoy_it_attacks() -> void:
	_put_player(Vector2(-120.0, 0.0))
	var mob := _mob("basic", Vector2.ZERO, {"roams": true})
	_decoy(Vector2(35.0, 0.0))
	var faced := []
	for k in 120:
		await wait_physics_frames(1)
		if mob.is_drawing_back():
			await wait_physics_frames(2)
			faced.append(mob.facing)
			break
	assert_eq(faced, [1.0])


func test_guard_with_nobody_near_faces_the_way_it_was_put() -> void:
	_put_player(Vector2(-700.0, 0.0))
	var guard := _mob("knight")
	guard.guards = true
	guard.post_x = guard.global_position.x
	await wait_physics_frames(80)
	assert_eq(guard.facing, 1.0)
	guard.global_position.x += 80.0
	await wait_physics_frames(120)
	assert_almost_eq(guard.global_position.x, guard.post_x, 7.0)
	assert_eq(guard.facing, 1.0, "back at its post")


func test_creature_sees_its_swing_through_when_its_target_falls() -> void:
	var master := _wizard(Vector2(-400.0, 0.0))
	var rival := _wizard(Vector2(30.0, 0.0))
	var risen := _mob("basic", Vector2.ZERO, {"master": master, "roams": true})
	for k in 200:
		await wait_physics_frames(1)
		if risen.is_drawing_back():
			break
	assert_true(risen.is_drawing_back(), "it draws back at the rival")
	rival.dead = true
	var began := risen.global_position.x
	await wait_physics_frames(180)
	assert_false(risen.is_drawing_back())
	assert_lt(risen.global_position.x, began - 100.0, "it goes back to its master")
	master.queue_free()
	rival.queue_free()


func test_swing_begun_at_one_is_not_spent_on_another() -> void:
	_put_player(Vector2(-45.0, 0.0))
	var before := _lab.player.max_stamina
	var mob := _mob("basic", Vector2.ZERO, {"roams": true})
	var decoy := _decoy(Vector2(30.0, 0.0))
	for k in 200:
		await wait_physics_frames(1)
		if mob.is_drawing_back():
			break
	decoy.take_damage(1000)
	while mob.is_drawing_back():
		assert_eq(mob.facing, 1.0, "it does not whip round")
		await wait_physics_frames(1)
	assert_eq(_lab.player.max_stamina, before)


func test_giant_with_nobody_near_does_not_jump() -> void:
	_put_player(Vector2(2000.0, 0.0))
	var giant := _mob("giant", Vector2.ZERO, {"roams": true})
	var highest := 0.0
	for k in 300:
		await wait_physics_frames(1)
		highest = minf(highest, giant.velocity.y)
	assert_gt(highest, -1.0, "the hardest it went up: %.0f" % highest)


func test_slowed_giant_walks_and_a_held_one_jumps() -> void:
	_put_player(Vector2(400.0, 0.0))
	var giant := _mob("giant", Vector2(-100.0, 0.0), {"roams": true})
	await wait_physics_frames(60)
	giant.apply_slow(10.0)
	var highest := 0.0
	for k in 120:
		await wait_physics_frames(1)
		highest = minf(highest, giant.velocity.y)
	assert_gt(highest, -1.0, "slowed, it walks (%.0f)" % highest)
	var held_at := giant.global_position.x
	for k in 60:
		giant.global_position.x = held_at  # (as the lip of a ledge holds it)
		await _lab.get_tree().physics_frame
		highest = minf(highest, giant.velocity.y)
	assert_lt(highest, -400.0, "held up on its way, it jumps")


func test_stomp_sticks_then_throws() -> void:
	_put_player(Vector2(80.0, 0.0))
	var giant := _mob("giant", Vector2.ZERO, {"player": _lab.player})
	await wait_physics_frames(1)
	giant.facing = 1.0
	var before := _lab.player.max_stamina
	giant.stomp.land()
	assert_lt(_lab.player.max_stamina, before)
	assert_gt(_lab.player.root_time, 1.0)
	assert_eq(_lab.player.shove, Vector2.ZERO)
	giant.stomp.land()
	assert_gt(_lab.player.shove.x, 500.0, "the second throws")


func test_blow_of_a_wizard_goes_through_the_laws_of_its_school() -> void:
	_put_player(Vector2.ZERO)
	var striker := _wizard(Vector2(60.0, 0.0))
	_lab.player.freeze(3.0)
	Blows.land(_lab.player, 10, striker, "Earth", Vector2(200.0, 0.0))
	assert_eq(_lab.player.max_stamina, Wizard.MAX_STAMINA - 15.0, "force shatters the ice")
	assert_eq(_lab.player.shove, Vector2(200.0, 0.0))
	striker.queue_free()


func test_giant_breaks_what_stands_close_to_it() -> void:
	for near: float in [50.0, 60.0, 90.0, 128.0]:
		var giant := _mob("giant")
		var wall := _wall(Vector2(near, 2.0))
		await wait_physics_frames(40)
		giant.facing = 1.0
		giant.stomp.land()
		await wait_physics_frames(1)
		assert_false(is_instance_valid(wall), "a wall %.0f px ahead" % near)
		giant.queue_free()
	var thrower := _mob("giant")
	var rock := Boulder.new()
	rock.earth = _lab.earth_texture()
	rock.position = _spot + Vector2(60.0, -20.0)
	_lab.add_child(rock)
	await wait_physics_frames(20)
	thrower.facing = 1.0
	thrower.stomp.land()
	await wait_physics_frames(1)
	assert_false(is_instance_valid(rock), "a boulder close by")


func test_giant_gets_through_a_wall_to_the_wizard_behind() -> void:
	_put_player(Vector2(300.0, 0.0))
	_mob("giant", Vector2.ZERO, {"roams": true})
	var wall := _wall(Vector2(60.0, 2.0))
	for k in 600:
		await wait_physics_frames(1)
		if not is_instance_valid(wall):
			break
	assert_false(is_instance_valid(wall))
