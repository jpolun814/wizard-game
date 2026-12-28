extends CreatureStage

## A creature's swings, a giant's stomp and what they reach.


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


func test_stomp_hurts_a_decoy() -> void:
	var giant := _mob("giant")
	var ahead := _decoy(Vector2(90.0, 0.0))
	var behind := _decoy(Vector2(-90.0, 0.0))
	await wait_physics_frames(1)
	giant.facing = 1.0
	giant.stomp.land()
	assert_lt(ahead.hp, Decoy.HEALTH)
	assert_eq(behind.hp, Decoy.HEALTH)


## The keys are on the record of the caster's tick, whoever is at the machine that drives them.
func test_a_decoy_is_walked_by_its_caster_and_not_by_whoever_is_at_the_screen() -> void:
	var caster := _wizard(Vector2(-200.0, 0.0))
	var decoy := _decoy(Vector2.ZERO)
	decoy.caster = caster
	caster.pad.record.decoy = 1.0
	await wait_physics_frames(30)
	assert_almost_eq(decoy.global_position.x, _spot.x + Decoy.WALK * 0.5, 8.0)
	caster.free()


func test_enemy_shot_stops_at_a_decoy() -> void:
	var decoy := _decoy(Vector2(120.0, 0.0))
	await wait_physics_frames(2)
	var bolt := EnemyBolt.fire(_lab, _spot + Vector2(0.0, -40.0), decoy.center(), Color.WHITE, 6)
	await wait_physics_frames(40)
	assert_eq(decoy.hp, Decoy.HEALTH - 6)
	assert_false(is_instance_valid(bolt))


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


func test_stomp_lands_on_the_one_it_was_begun_at() -> void:
	var ahead := _wizard(Vector2(100.0, 0.0))
	var other := _wizard(Vector2(900.0, 0.0))
	var giant := _mob("giant", Vector2.ZERO, {"roams": true})
	for k in 200:
		await wait_physics_frames(1)
		if giant.is_drawing_back():
			break
	assert_true(giant.is_drawing_back())
	# another comes nearer, from behind, while it draws back
	other.global_position = giant.global_position + Vector2(-40.0, 0.0)
	while giant.is_drawing_back():
		await wait_physics_frames(1)
	assert_lt(ahead.max_stamina, Wizard.MAX_STAMINA, "the one it swung at")
	assert_eq(other.max_stamina, Wizard.MAX_STAMINA, "the one behind")
	ahead.queue_free()
	other.queue_free()


func test_stepping_behind_a_giant_dodges_its_stomp() -> void:
	var target := _wizard(Vector2(100.0, 0.0))
	var giant := _mob("giant", Vector2.ZERO, {"roams": true})
	for k in 200:
		await wait_physics_frames(1)
		if giant.is_drawing_back():
			break
	assert_true(giant.is_drawing_back())
	var warned := giant.facing
	target.global_position = giant.global_position + Vector2(-40.0 * warned, 0.0)
	while giant.is_drawing_back():
		assert_eq(giant.facing, warned, "it turns after its warning")
		await wait_physics_frames(1)
	assert_eq(target.max_stamina, Wizard.MAX_STAMINA, "the stomp landed behind its dust")
	target.queue_free()


func test_a_guard_does_not_pick_a_decoy_it_is_too_far_from_to_notice() -> void:
	_put_player(Vector2(30.0, 0.0))
	var before := _lab.player.max_stamina
	_decoy(Vector2(-420.0, 0.0))
	_mob("knight", Vector2.ZERO, {"guards": true})
	await wait_physics_frames(240)
	assert_lt(_lab.player.max_stamina, before, "it let the wizard beside it be")


func test_a_decoy_a_guard_notices_draws_it_off_the_wizard() -> void:
	_put_player(Vector2(30.0, 0.0))
	var before := _lab.player.max_stamina
	_decoy(Vector2(-200.0, 0.0))
	var guard := _mob("knight", Vector2.ZERO, {"guards": true})
	var began := guard.global_position.x
	await wait_physics_frames(90)
	assert_lt(guard.global_position.x, began - 40.0, "it did not go to the decoy")
	assert_eq(_lab.player.max_stamina, before)


func test_a_golems_smash_keeps_its_own_throw_on_whoever_it_struck() -> void:
	var golem := _wizard(Vector2.ZERO)
	golem.facing = 1.0
	var near := _wizard(Vector2(70.0, 0.0))
	var behind := _wizard(Vector2(-90.0, 0.0))
	var dummy := _mob("basic", Vector2(60.0, 0.0))  # (the drawn fists end 64 ahead)
	dummy.spawn_left = 0.0
	for body: Wizard in [golem, near, behind]:
		body.set_physics_process(true)
	await wait_physics_frames(20)  # (feet on the floor, where the ground's shaking is felt)
	for body: Wizard in [golem, near, behind]:
		body.set_physics_process(false)
	dummy.set_physics_process(false)
	golem.golem._land_smash()
	assert_eq(near.shove, Vector2(GolemForm.SMASH_PUSH, -380.0), "the one under the fists")
	assert_eq(dummy._knock_x, GolemForm.SMASH_PUSH, "a creature under them")
	assert_almost_eq(behind.shove.x, -220.0, 0.1, "only shaken")
	golem.queue_free()
	near.queue_free()
	behind.queue_free()


## A wizard another machine drives is only told of blows: the last throw it is told is the one that
## stands, so the shaking must tell it none.
func test_a_golems_smash_tells_a_wizard_driven_elsewhere_to_be_thrown_once() -> void:
	var golem := _wizard(Vector2.ZERO)
	golem.facing = 1.0
	var far := _wizard(Vector2(70.0, 0.0))
	golem.set_physics_process(true)
	far.set_physics_process(true)
	await wait_physics_frames(20)
	golem.set_physics_process(false)
	far.set_physics_process(false)
	var sent := RpcRecorder.new()
	get_tree().set_multiplayer(sent, far.get_path())
	far.set_multiplayer_authority(2)
	# Simulate the GROUNDED mark the remote owner replicates while standing (offline tell_others
	# is skipped).
	far.marks |= Wizard.GROUNDED
	golem.golem._land_smash()
	var throws: Array = sent.calls.filter(func(call: Array) -> bool:
		return call[0] == &"_struck_elsewhere").map(func(call: Array) -> Vector2: return call[1][2])
	get_tree().set_multiplayer(null, far.get_path())
	far.set_multiplayer_authority(1)
	assert_eq(throws, [Vector2(GolemForm.SMASH_PUSH, -380.0), Vector2.ZERO])
	golem.queue_free()
	far.queue_free()


## Stands for the network: keeps what would have been sent to another machine.
class RpcRecorder extends MultiplayerAPIExtension:
	var calls := []

	func _rpc(_peer: int, _object: Object, method: StringName, args: Array) -> Error:
		calls.append([method, args])
		return OK

	func _get_unique_id() -> int:
		return 1

	func _get_peer_ids() -> PackedInt32Array:
		return PackedInt32Array([2])

	func _poll() -> Error:
		return OK

	func _object_configuration_add(_object: Object, _config: Variant) -> Error:
		return OK

	func _object_configuration_remove(_object: Object, _config: Variant) -> Error:
		return OK


## A copy on another machine shows what the machine that decides tells of, and nothing else.
func test_what_stands_on_every_machine_falls_when_the_one_that_decides_says() -> void:
	var decoy := _decoy(Vector2(60.0, 0.0))
	var wall := _wall(Vector2(-60.0, 0.0))
	await wait_physics_frames(2)
	assert_true(ThingNet.decides(decoy) and ThingNet.decides(wall), "alone, this machine decides")
	decoy.heard([10, 30])
	assert_eq(decoy.hp, 10)
	wall.heard([5.0, _spot])
	assert_false(wall.is_queued_for_deletion())
	decoy.heard([-20, 30])
	wall.heard([-5.0, _spot])
	assert_true(decoy.is_dead())
	assert_true(wall.is_queued_for_deletion())
