extends CreatureStage

## What blows, fire and oil do: a punch, a creature's blow, a swing that is stopped, black glass
## against fire, rain on oil and oil with no ground under it.


func _lost(wizard: Wizard) -> float:
	return Wizard.MAX_STAMINA - wizard.max_stamina


func _slick(at: Vector2) -> OilSlick:
	var slick := OilSlick.new()
	slick.position = at
	slick.width = 60.0
	_lab.add_child(slick)
	return slick


func test_adrenaline_strengthens_a_punch_and_not_a_burn() -> void:
	_put_player(Vector2.ZERO)
	var striker := _wizard(Vector2(30.0, 0.0))
	striker.facing = -1.0
	striker.adrenaline_time = 10.0
	striker.punch._hit(_lab.player)
	assert_eq(_lost(_lab.player), float(roundi(Punch.DAMAGE * Wizard.ADRENALINE_DEALT)))
	_put_player(Vector2.ZERO)
	Substances.ignite(_lab.player, 5.0, striker)
	Substances.burn_bite(_lab.player, 4)
	assert_eq(_lost(_lab.player), 4.0)
	_lab.player.burning_time = 0.0
	striker.queue_free()


func test_an_earth_creature_shatters_the_frozen() -> void:
	for kind: String in ["runner", "dark_wizard"]:
		var mob := _mob(kind, Vector2(60.0, 0.0))
		_put_player(Vector2.ZERO)
		_lab.player.freeze(3.0)
		Blows.land(_lab.player, 10, mob)
		var force: bool = Mob.kinds[kind].school == "Earth"
		assert_eq(_lab.player.is_frozen(), not force, kind)
		assert_eq(_lost(_lab.player), 10.0 * (Damage.SHATTER if force else 1.0), kind)
		mob.free()
	_lab.player.frozen_time = 0.0


func test_a_stomp_hurts_every_wizard_under_it() -> void:
	_put_player(Vector2(80.0, 0.0))
	var other := _wizard(Vector2(120.0, 0.0))
	var behind := _wizard(Vector2(-90.0, 0.0))
	var giant := _mob("giant", Vector2.ZERO, {"player": _lab.player})
	await wait_physics_frames(1)
	giant.facing = 1.0
	other.freeze(3.0)
	giant.stomp.land()
	assert_false(other.is_frozen(), "a stomp shatters the ice")
	assert_gt(_lost(_lab.player), 0.0)
	assert_gt(_lost(other), 0.0)
	assert_eq(_lost(behind), 0.0)
	other.queue_free()
	behind.queue_free()


func test_freezing_stops_a_swing_already_begun() -> void:
	_put_player(Vector2.ZERO)
	var striker := _wizard(Vector2(30.0, 0.0))
	striker.facing = -1.0
	assert_true(striker.punch.swing())
	striker.freeze(0.05)
	striker.punch.tick(0.01)
	striker.frozen_time = 0.0
	striker.punch.tick(Punch.DELAY + 0.1)
	assert_eq(_lost(_lab.player), 0.0)
	striker.bear.on = true
	striker.bear._claw_in = 0.1
	striker.golem.on = true
	striker.golem.shown = true
	striker.golem._left = 10.0
	striker.golem._slam_in = 0.1
	striker.golem._smash_in = 0.1
	striker.freeze(1.0)
	striker.bear.tick(0.01)
	striker.golem.tick(0.01)
	assert_eq([striker.bear._claw_in, striker.golem._slam_in, striker.golem._smash_in],
		[-1.0, -1.0, -1.0])
	striker.bear.on = false
	striker.golem.on = false
	striker.queue_free()


func test_black_glass_keeps_every_fire_off() -> void:
	_put_player(Vector2.ZERO)
	var by := _wizard(Vector2(900.0, 0.0))
	_lab.player.obsidian_time = 10.0
	SpellTargets.hurt(_lab.player, 20, "Fire", false, false, by)
	Substances.ignite(_lab.player, 5.0, by)
	assert_false(_lab.player.is_burning())
	_lab.player.burning_time = 5.0  # (already alight when the glass came on)
	Substances.burn_bite(_lab.player, 4)
	assert_eq(_lost(_lab.player), 0.0)
	SpellTargets.hurt(_lab.player, 20, "Earth", false, false, by)
	assert_eq(_lost(_lab.player), 20.0, "what is not fire still hurts")
	_put_player(Vector2.ZERO)
	_lab.player.obsidian_time = 10.0
	var spark := Node2D.new()
	spark.add_to_group("lightning")
	_lab.add_child(spark)
	SpellTargets.hurt(_lab.player, 20, "Fire", false, false, spark)
	assert_eq(_lost(_lab.player), 20.0, "lightning is not fire")
	spark.queue_free()
	_lab.player.burning_time = 0.0
	_lab.player.obsidian_time = 0.0
	by.queue_free()


func test_rain_washes_oil_away() -> void:
	var slick := _slick(TestStage.floor_spot(_lab, -10))
	await wait_physics_frames(3)
	assert_true(is_instance_valid(slick), "it lies there dry")
	var squall := Squall.new()
	squall.rain = true
	squall.delay = 0.0
	squall.period = 100.0
	squall.length = 50.0
	squall.seconds = 10.0
	_lab.add_child(squall)
	await wait_physics_frames(10)
	assert_false(is_instance_valid(slick))
	squall.queue_free()


func test_oil_slick_needs_ground() -> void:
	var here := _spot + Vector2(0.0, -40.0)
	var nowhere := _spot + Vector2(0.0, 100000.0)
	for at: Vector2 in [here, _spot, nowhere]:
		var info := {"line": PackedVector2Array([at - Vector2(30, 0), at + Vector2(30, 0)])}
		var why: Dictionary = _lab.casting._refusal("Oil Slick", info, 0.0, at, _lab.player)
		assert_eq(why.is_empty(), at != nowhere, str(at))


func test_a_wizard_stays_smothered_until_the_last_vacuum_is_gone() -> void:
	_put_player(Vector2.ZERO)
	var two: Array[Vacuum] = []
	for i in 2:
		var vacuum := Vacuum.new()
		vacuum.target = _lab.player
		_lab.add_child(vacuum)
		two.append(vacuum)
	two[0].free()
	assert_true(_lab.player.lungs.smothered)
	two[1].free()
	assert_false(_lab.player.lungs.smothered)


func test_a_push_knocks_a_wizard_off_a_vine() -> void:
	_put_player(Vector2.ZERO)
	_lab.player.vine._holds = true
	_lab.player.push(Vector2(800.0, -200.0))
	assert_false(_lab.player.vine._holds)
	_lab.player.shove = Vector2.ZERO


func test_fire_breath_does_what_its_page_says() -> void:
	var spell: Spell = SpellData.spells["Fire Breath"]
	assert_eq([spell.damage_line(1), spell.damage_line(2)], ["12 dmg/sec", "15 dmg/sec"])
	_put_player(Vector2(60.0, 0.0))
	var breath := FireBreath.new()
	breath.dice = _lab.state.dice.branch()
	var by := _wizard(Vector2(900.0, 0.0))
	breath.caster = by
	_lab.add_child(breath)
	breath.set_physics_process(false)
	breath._puffs = [{"pos": _lab.player.center(), "age": 0.1, "life": 1.0, "size": 1.0}]
	for tick in 5:
		breath._burn()
		await wait_physics_frames(13)  # (a tick of the breath: 0.2 s)
	assert_almost_eq(_lost(_lab.player), 12.0, 1.0, "a second of ticks, every one landing")
	_put_player(Vector2(60.0, 0.0))
	_lab.player.shield_time = 10.0  # (a Barrier turns away shots, and a breath is not one)
	breath._puffs[0]["pos"] = _lab.player.center()
	for tick in 5:
		breath._burn()
		await wait_physics_frames(13)
	assert_gt(_lost(_lab.player), 0.0, "through a Barrier")
	_lab.player.shield_time = 0.0
	_lab.player.burning_time = 0.0
	breath.free()
	by.queue_free()


func test_fire_breath_melts_the_ice_on_a_pond() -> void:
	var pool: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava:
			pool = pond
	var middle := pool.global_position.x + pool.width * 0.5
	var ice := Vector2(middle, pool.surface_at(middle))
	assert_true(pool.freeze_span(middle - 64.0, middle + 64.0, 30.0))
	await wait_physics_frames(2)
	assert_true(pool.covers(ice), "frozen")
	var by := _wizard(Vector2(900.0, 0.0))
	by.global_position = ice + Vector2(-60.0, -60.0)
	var breath := FireBreath.new()
	breath.dice = _lab.state.dice.branch()
	breath.caster = by
	breath.aim = PI / 4.0
	_lab.add_child(breath)
	await wait_physics_frames(30)
	assert_false(pool.covers(ice), "melted")
	if is_instance_valid(breath):
		breath.free()
	by.free()


func test_a_shadows_skeleton_serves_the_one_it_is_of() -> void:
	_put_player(Vector2.ZERO)
	var shade := ShadowSelf.stand(_lab, _lab.player, _spot + Vector2(80.0, -20.0), 1)
	var info := {"number": 1}
	for by: Wizard in [_lab.player, shade]:
		var cast := SpellCast.new(_lab, "Raise Dead", "", _spot, 0.0, info, by)
		PlacedSpells.new(_lab)._raise_dead(cast)
	var risen: Array = get_tree().get_nodes_in_group("mobs").filter(
		func(mob: Mob) -> bool: return String(mob.name).begins_with("Raised_"))
	assert_eq(risen.size(), 2)
	shade.free()
	await wait_physics_frames(3)
	for mob: Mob in risen:
		assert_eq(mob.master, _lab.player)
		assert_false(mob.is_dead())
		assert_ne(mob.player, _lab.player)
		mob.free()
