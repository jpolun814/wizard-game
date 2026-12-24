extends CreatureStage

## Creatures as another machine shows them, and which way they face.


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


## The machine that drives the giant sees to the harm; here there is only what is seen of it.
func test_shown_giant_stomps_with_dust_and_hurts_nobody() -> void:
	var giant := _mob("giant", Vector2.ZERO, {"puppet": true, "roams": true})
	giant.net_position = giant.global_position
	var ahead := _decoy(Vector2(90.0, 0.0))
	await wait_physics_frames(2)
	var dust := func() -> int: return _lab.find_children("*", "CPUParticles2D", false, false).size()
	var before: int = dust.call()
	giant.call(&"_stomped", giant.global_position, 1.0)
	assert_gt(dust.call(), before + Stomp.SPOTS)
	assert_eq(ahead.hp, Decoy.HEALTH)


func test_shown_creature_that_fell_out_of_the_world_is_gone_at_once() -> void:
	var mob := _mob("basic", Vector2.ZERO, {"puppet": true, "roams": true})
	await wait_physics_frames(2)
	mob.call(&"_fell_out")
	await wait_physics_frames(2)
	assert_false(is_instance_valid(mob))


## The host looks for whoever walks into a Glowcap, driven here or not, and it is eaten once.
func test_glowcap_is_eaten_by_one_another_machine_drives() -> void:
	var eater := _wizard(Vector2(60.0, 0.0))
	eater.set_multiplayer_authority(2)
	var cap := Glowcap.new()
	cap.position = eater.global_position
	_lab.add_child(cap)
	await wait_seconds(Glowcap.GROW_SECONDS + 0.2)
	assert_false(is_instance_valid(cap))
	assert_eq(eater.find_children("*", "GlowAura", false, false).size(), 1, "everyone sees the glow")
	eater.free()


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


## A Flytrap's root holds one that stands about, and one going back to its post.
func test_a_rooted_creature_neither_wanders_nor_walks_home() -> void:
	_put_player(Vector2(-900.0, 0.0))
	var wanderer := _mob("basic", Vector2.ZERO, {"roams": true})
	var guard := _mob("basic", Vector2(160.0, 0.0), {"guards": true, "post_x": _spot.x + 460.0})
	await wait_physics_frames(5)
	for mob: Mob in [wanderer, guard]:
		mob.apply_root(3.0)
	wanderer.set("_wander", 1.0)
	wanderer.set("_wander_time", 100.0)
	await wait_physics_frames(2)
	var at := [wanderer.global_position.x, guard.global_position.x]
	await wait_physics_frames(60)
	assert_almost_eq(wanderer.global_position.x, at[0], 0.5, "the wanderer")
	assert_almost_eq(guard.global_position.x, at[1], 0.5, "the guard")


## One lying in a faint does not stand up to flinch when it is hit.
func test_a_fainted_creature_stays_down_when_hit() -> void:
	var mob := _mob("basic")
	await wait_physics_frames(2)
	mob.faint(5.0)
	await wait_seconds(1.5)
	mob.take_damage(1)
	assert_eq(_picture(mob).animation, &"death")
	await wait_physics_frames(30)
	assert_eq(_picture(mob).animation, &"death")


## The dedicated server strikes every blow itself: a punch some client says it threw does nothing.
func test_a_punch_told_of_by_a_client_does_nothing_on_the_dedicated_server() -> void:
	for scene: String in [Hound.SCENE, Eagle.SCENE]:
		var beast: Mob = load(scene).instantiate()
		beast.set("caster", _lab.player)
		beast.position = _spot
		_lab.add_child(beast)
		await wait_physics_frames(2)
		var before: int = beast.hp
		var puncher := _wizard(Vector2(900.0, 0.0))
		puncher.name = "Puncher"
		puncher.set_multiplayer_authority(0)  # (who sent a message that came from no one)
		Net.server_drives = true
		beast.call(&"_struck_by_a_punch", "Puncher")
		Net.server_drives = false
		assert_eq(beast.hp, before, scene)
		beast.call(&"_struck_by_a_punch", "Nobody")
		assert_eq(beast.hp, before, "%s is struck only by the one who sent the punch" % scene)
		beast.call(&"_struck_by_a_punch", "Puncher")
		assert_eq(beast.hp, before - Punch.DAMAGE, "between friends %s takes it" % scene)
		puncher.free()
		beast.queue_free()
