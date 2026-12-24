extends GutTest

var _lab: Lab


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func test_rain_puts_out_open_fire_but_spares_sheltered_fire() -> void:
	var open_spot := TestStage.floor_spot(_lab, -10)
	var roof_spot := TestStage.floor_spot(_lab, TestStage.ceiling_center_col())
	var open_fire := Firewall.new()
	_lab.add_child(open_fire)
	open_fire.setup("Firewall", open_spot, 0.0)
	var roof_fire := Firewall.new()
	_lab.add_child(roof_fire)
	roof_fire.setup("Firewall", roof_spot, 0.0)

	var squall := Squall.new()
	squall.rain = true
	squall.delay = 0.0
	squall.period = 100.0
	squall.length = 50.0
	squall.seconds = 10.0
	_lab.add_child(squall)
	await wait_physics_frames(2)

	assert_true(
		Elements.rained_on(_lab.get_tree(), _lab.get_world_2d(), open_spot + Vector2(0, -16))
	)
	assert_false(
		Elements.rained_on(_lab.get_tree(), _lab.get_world_2d(), roof_spot + Vector2(0, -16))
	)
	await wait_physics_frames(8)
	var open_gone := not is_instance_valid(open_fire) or open_fire.is_queued_for_deletion()
	var roof_alive := is_instance_valid(roof_fire) and not roof_fire.is_queued_for_deletion()
	assert_true(open_gone, "Open-air fire must be extinguished by rain")
	assert_true(roof_alive, "Sheltered fire under ceiling must survive rain")
	squall.queue_free()
	if is_instance_valid(roof_fire):
		roof_fire.queue_free()
	await wait_physics_frames(1)


func test_wind_clears_smoke_and_puts_out_flare() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var smoke := SmokeScreen.new()
	smoke.line = PackedVector2Array([
		spot + Vector2(40.0, -32.0), spot + Vector2(140.0, -32.0)
	])
	_lab.add_child(smoke)
	var flare := Flare.new()
	flare.caster = _lab.player
	_lab.add_child(flare)
	var gust := Gust.new()
	_lab.add_child(gust)
	gust.setup("Gust", flare.global_position, 0.0)
	await wait_physics_frames(10)
	var flare_out := not is_instance_valid(flare) or flare.is_queued_for_deletion()
	assert_true(flare_out or not flare.is_in_group("flares"))
	TestStage.clear_transient(_lab)
	if is_instance_valid(smoke):
		smoke.queue_free()
	if is_instance_valid(gust):
		gust.queue_free()
	await wait_physics_frames(1)


func test_fire_queries() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var fire := Firewall.new()
	_lab.add_child(fire)
	fire.setup("Firewall", spot + Vector2(8.0, 0.0), 0.0)
	await wait_physics_frames(3)
	var box := Rect2(spot + Vector2(-24.0, -120.0), Vector2(48.0, 120.0))
	assert_true(FireQueries.fire_touching(_lab.get_tree(), box))
	assert_gt(FireQueries.fire_heat_near(_lab.get_tree(), box, 16.0), 0.0)
	fire.queue_free()
	await wait_physics_frames(1)


func test_water_washes_oil_slick_and_lungs_smother() -> void:
	var p_col := TestStage.pond_col()
	var pond_spot := TestStage.floor_spot(_lab, p_col)
	var slick := OilSlick.new()
	slick.position = pond_spot
	slick.width = 120.0
	_lab.add_child(slick)
	await wait_physics_frames(6)
	var washed := not is_instance_valid(slick) or slick.is_queued_for_deletion()
	assert_true(washed or not slick.is_in_group("oil_slicks"))
	if is_instance_valid(slick):
		slick.queue_free()

	var spot := TestStage.floor_spot(_lab, -10)
	var w := _lab.player
	TestStage.reset_wizard(w, spot)
	var prev_heal := _lab.heals_wounds
	_lab.heals_wounds = false
	w.infinite_time = 0.0
	w.lungs.air = 0.05
	w.lungs.smother(true)
	await wait_physics_frames(30)
	assert_almost_eq(w.lungs.air, 0.0, 0.01)
	assert_lt(w.max_stamina, Wizard.MAX_STAMINA)
	w.lungs.smother(false)
	_lab.heals_wounds = prev_heal

	w.lungs.grant_deep(10.0)
	assert_true(w.lungs.holding())
	var air_before := w.lungs.air
	await wait_physics_frames(10)
	assert_almost_eq(w.lungs.air, air_before, 0.01)
	w.deep_breath_time = 0.0


## Oil on ice does not lie in the water under it; it is washed away where there is no ice.
func test_oil_lies_on_a_frozen_pond() -> void:
	for flows: bool in [false, true]:
		var pool: Pond = null
		for pond: Pond in get_tree().get_nodes_in_group("ponds"):
			if not pond.lava:
				pool = pond
		if flows:
			pool.ensure_grid()
			await wait_until(func() -> bool: return pool.grid != null, 5.0)
		assert_eq(pool.grid != null, flows)
		var middle := pool.global_position.x + pool.width * 0.5
		assert_true(pool.freeze_span(middle - 64.0, middle + 64.0, 5.0))
		await wait_physics_frames(2)
		var slick := OilSlick.new()
		slick.position = Vector2(middle, pool.surface_at(middle) - 10.0)
		slick.width = 60.0
		_lab.add_child(slick)
		await wait_physics_frames(5)
		assert_true(is_instance_valid(slick), "on the ice")
		assert_true(pool.wets(Vector2(middle, pool.global_position.y + 30.0)), "water under it")
		if is_instance_valid(slick):
			slick.free()
