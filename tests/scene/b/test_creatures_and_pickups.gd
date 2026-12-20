extends GutTest

var _lab: Lab


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func test_mobs_live_freeze_shatter_and_die() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var kinds := ["basic", "knight", "giant", "runner"]
	for kind_id: String in kinds:
		var path := "res://data/mobs/%s.tres" % kind_id
		var kind: MobKind = load(path)
		assert_not_null(kind, "Missing MobKind %s" % path)
		var mob: Mob = Arena.MOB_SCENE.instantiate()
		mob.kind = kind_id
		_lab.add_child(mob)
		mob.global_position = spot + Vector2(140.0, 0.0)
		await wait_physics_frames(50)
		assert_true(mob.global_position.is_finite(), "%s position non-finite" % kind_id)
		mob.freeze(2.0)
		SpellTargets.hurt(mob, 500, "Air")
		assert_true(mob.is_dead(), "%s should die after shatter blow" % kind_id)
		mob.queue_free()
		await wait_physics_frames(1)


func test_piranhas_shocked_and_sentinel_los() -> void:
	var p_col := TestStage.pond_col()
	var pond_spot := TestStage.floor_spot(_lab, p_col)
	var shoal := Piranhas.new()
	shoal.water = Rect2(pond_spot + Vector2(-96.0, -32.0), Vector2(192.0, 64.0))
	_lab.add_child(shoal)
	await wait_physics_frames(3)
	Elements.lightning(
		_lab.get_tree(), pond_spot + Vector2(-60.0, -16.0), pond_spot + Vector2(60.0, -16.0)
	)
	await wait_physics_frames(2)
	var killed := (
		not is_instance_valid(shoal) or shoal.is_queued_for_deletion() or not shoal.alive()
	)
	assert_true(killed, "Lightning across water should shock piranhas")
	if is_instance_valid(shoal):
		shoal.queue_free()

	var spot := TestStage.floor_spot(_lab, -10)
	var sentinel := Sentinel.new()
	_lab.add_child(sentinel)
	sentinel.global_position = spot + Vector2(150.0, -40.0)
	await wait_physics_frames(2)
	assert_true(sentinel.sees(spot + Vector2(40.0, -40.0)))
	# Below the flat floor lies solid ground, blocking line of sight.
	assert_false(sentinel.sees(spot + Vector2(-600.0, 120.0)))
	sentinel.queue_free()
	await wait_physics_frames(1)


func test_page_pickup_copies_and_familiar_bottle() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var w := _lab.player
	TestStage.reset_wizard(w, spot)
	w.ledger = Ledger.of([])

	var page1 := PagePickup.new()
	page1.page = "Ignite"
	_lab.add_child(page1)
	page1.global_position = spot
	await wait_physics_frames(2)
	_lab.read_page(page1, w)
	assert_true(w.ledger.knows_spell("Ignite"))
	assert_eq(w.ledger.level("Ignite"), 1)

	var page2 := PagePickup.new()
	page2.page = "Ignite"
	_lab.add_child(page2)
	page2.global_position = spot
	await wait_physics_frames(2)
	_lab.read_page(page2, w)
	assert_eq(w.ledger.level("Ignite"), 2)

	var bottle := FamiliarBottle.new()
	bottle.school = "Water"
	_lab.add_child(bottle)
	bottle.global_position = spot
	await wait_physics_frames(2)
	assert_true(bottle.is_under(w))
	assert_true(bottle.gives(w.ledger))
	bottle.queue_free()
	await wait_physics_frames(1)
