extends CreatureStage

## A spell that lasts does what its own cast said, for as long as it said, and lets go of what it
## held when it ends early.

const UP := Vector2(0.0, -2000.0)  # out in the open air, well away from every wall


## A pull bends a thrown Lodestone's flight and no more: once the pull is gone the magnet brings it
## home.
func test_lodestone_comes_home_from_a_supernova() -> void:
	var caster := _wizard(UP)
	for far: float in [500.0, 600.0]:
		var sun := Supernova.new()
		sun.position = caster.center() + Vector2(far, 0.0)
		_lab.add_child(sun)
		await wait_physics_frames(150)
		var stone := Lodestone.new()
		stone.caster = caster
		_lab.add_child(stone)
		stone.setup("Lodestone", caster.center(), 0.0)
		await wait_physics_frames(720)
		assert_false(Lodestone.out(caster), "a Supernova %d px off" % far)
		if is_instance_valid(stone):
			stone.free()
	caster.free()


## A ride lasts the time its own cast gave it: the wave before it gives way, and does not end it.
func test_a_second_tide_surf_runs_its_own_time() -> void:
	var caster := _wizard(Vector2.ZERO)
	_surf(caster)
	await wait_physics_frames(2)
	var whole := caster.surf_time  # (nothing counts it down here: the wizard's own frames are off)
	var frames := int(whole * Engine.physics_ticks_per_second)
	await wait_physics_frames(int(frames / 2.0))
	_surf(caster)
	await wait_physics_frames(int(frames / 2.0) + 10)  # just past the end of the first
	assert_gt(caster.surf_time, 0.0, "the second ride goes on")
	await wait_physics_frames(int(frames / 2.0) + 10)
	assert_eq(caster.surf_time, 0.0, "and ends in its own time")
	caster.free()


## The wave reads the ground only so far up and down, so it rode against a wall for its whole time.
func test_tide_surf_breaks_on_a_wall_and_on_a_rock_face() -> void:
	var floor_rock := _rock(UP + Vector2(200.0, 20.0), Vector2(900.0, 40.0))
	for standing: String in ["Stone Wall", "rock"]:
		var barrier: Node2D
		if standing == "rock":
			barrier = _rock(UP + Vector2(230.0, -20.0), Vector2(60.0, 40.0))
		else:
			var wall := StoneWall.new()
			wall.wall_length = 120.0
			wall.wall_texture = _lab.earth_texture()
			_lab.add_child(wall)
			wall.setup("Stone Wall", _spot + UP + Vector2(200.0, 4.0), -PI * 0.5)
			barrier = wall
		await wait_seconds(1.0)
		var caster: Wizard = load("res://scenes/wizard.tscn").instantiate()
		caster.human = false
		caster.position = _spot + UP
		_lab.add_child(caster)
		await wait_physics_frames(10)
		_surf(caster)
		await wait_seconds(0.8)  # well inside the ride's 2.5 s
		assert_eq(caster.surf_time, 0.0, "the wave has broken on the " + standing)
		assert_lt(caster.position.x - _spot.x, 200.0, "short of it")
		caster.free()
		barrier.free()
	floor_rock.free()


func _surf(caster: Wizard) -> void:
	_lab.spawn_spell("Tide Surf", "directional", caster.center(), 0.0, {}, caster)


## A slick cut short by a drop burns as far as the oil lies, and no farther.
func test_burning_oil_stays_where_the_oil_lies() -> void:
	var ledge := _rock(UP + Vector2(-60.0, 10.0), Vector2(200.0, 20.0))
	await wait_physics_frames(2)
	var slick := OilSlick.new()
	slick.position = _spot + UP
	slick.width = 260.0
	_lab.add_child(slick)
	var ends := slick.lies_at()
	var left := ends[0].x
	var right := ends[ends.size() - 1].x
	assert_lt(right, _spot.x + 45.0, "the drop cuts the pool short")
	var before := _patches()
	slick._go_up()
	await wait_physics_frames(2)
	var burning := _patches().filter(func(p: Node2D) -> bool: return not before.has(p))
	assert_gt(burning.size(), 0)
	for patch: Hazard in burning:
		var half := patch.width * 0.5
		assert_between(patch.global_position.x - half, left - 3.1, right + 3.1)
		assert_between(patch.global_position.x + half, left - 3.1, right + 3.1)
		patch.free()
	ledge.free()


## A pool too short for two patches burns as one: two on top of each other would burn twice over.
func test_a_short_pool_of_oil_burns_as_one_patch() -> void:
	var ledge := _rock(UP + Vector2(300.0, 10.0), Vector2(66.0, 20.0))
	await wait_physics_frames(2)
	var slick := OilSlick.new()
	slick.position = _spot + UP + Vector2(300.0, 0.0)
	slick.width = 260.0
	_lab.add_child(slick)
	var ends := slick.lies_at()
	assert_between(ends[ends.size() - 1].x - ends[0].x, 42.0, 68.0, "a short pool")
	var before := _patches()
	slick._go_up()
	await wait_physics_frames(2)
	var burning := _patches().filter(func(p: Node2D) -> bool: return not before.has(p))
	assert_eq(burning.size(), 1)
	for patch: Node in burning:
		patch.free()
	ledge.free()


## A Stone Wall ends a pool, as rock does: neither oil nor mud runs through it.
func test_a_stone_wall_ends_a_pool() -> void:
	var wall := _wall(Vector2(60.0, 4.0))
	await wait_seconds(1.0)
	var near_side := wall.footprint().position.x - _spot.x
	var slick := OilSlick.new()
	slick.position = _spot
	slick.width = 280.0
	_lab.add_child(slick)
	var mud := Mudslide.new()
	mud.position = _spot
	mud.width = 200.0
	_lab.add_child(mud)
	var ends := slick.lies_at()
	assert_lt(ends[ends.size() - 1].x - _spot.x, near_side + 1.0, "oil")
	assert_lt(float(mud.get("_right")), near_side + 1.0, "mud")
	assert_almost_eq(ends[0].x - _spot.x, -140.0, 1.0, "the other way it lies as drawn")
	slick.free()
	mud.free()
	wall.free()


func _patches() -> Array:
	return _lab.get_children().filter(func(n: Node) -> bool: return n is Hazard)


## A block of rock, as the ground of a world is.
func _rock(off: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = _spot + off
	var holder := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	holder.shape = box
	body.add_child(holder)
	_lab.add_child(body)
	return body


## Ice holds whoever is in it where they are: the whip does not drag a frozen wizard.
func test_thorn_whip_does_not_drag_the_frozen() -> void:
	var caster := _wizard(Vector2.ZERO)
	var victim := _wizard(Vector2(200.0, 0.0))
	victim.freeze(3.0)
	await wait_physics_frames(2)
	_lab.spawn_spell("Thorn Whip", "directional", caster.center(), 0.0,
		{"gem": caster.center() + Vector2(20.0, 0.0)}, caster)
	await wait_physics_frames(45)
	assert_eq(victim.shove, Vector2.ZERO, "not yanked")
	assert_eq(victim.velocity, Vector2.ZERO, "not dragged")
	caster.free()
	victim.free()


## Someone Slam threw may leave the world before it lands: the spell goes on without them.
func test_slam_goes_on_when_someone_it_threw_is_gone() -> void:
	var mob := _mob("dummy", Vector2.ZERO)
	mob.spawn_left = 0.0
	await wait_physics_frames(2)
	var slam := Slam.new()
	slam.position = _spot
	_lab.add_child(slam)
	await wait_seconds(Slam.WARNING + 0.1)
	mob.free()
	await wait_seconds(Slam.RISE + Slam.FALL)
	assert_engine_error_count(0)


## The ground freezes wherever along the line it is level, whichever end a step is at.
func test_frost_bridge_freezes_past_a_step_at_either_end() -> void:
	# (on ground of its own, up in the air: the tests before leave water on the floor)
	var ground := _rock(UP + Vector2(0.0, 20.0), Vector2(600.0, 40.0))
	for side: float in [-1.0, 1.0]:
		# (a step 10 px high under the last 10 px of the line, on the left and then on the right)
		var step := _rock(UP + Vector2(side * 200.0, -5.0), Vector2(120.0, 10.0))
		await wait_physics_frames(2)
		var bridge := FrostBridge.new()
		bridge.line = PackedVector2Array([_spot + UP + Vector2(-150.0, -4.0),
			_spot + UP + Vector2(150.0, -4.0)])
		var before := _sheets()
		_lab.add_child(bridge)
		await wait_physics_frames(2)
		var made := _sheets().filter(func(n: Node) -> bool: return not before.has(n))
		assert_eq(made.size(), 1, "step on the %s" % ("left" if side < 0.0 else "right"))
		for sheet: IceSheet in made:
			assert_gt(sheet.width, 250.0)
			sheet.free()
		step.free()
	ground.free()


## A wall taller than the rays that read the ground start over is not open ground: the ice stops at
## it, and a wave reads it as a rise and does not run on as though the floor were clear.
func test_frost_bridge_tide_surf_and_blizzard_meet_a_tall_wall() -> void:
	var ground := _rock(UP + Vector2(0.0, 20.0), Vector2(600.0, 40.0))
	var wall := StoneWall.new()
	wall.wall_length = 240.0
	wall.wall_texture = _lab.earth_texture()
	_lab.add_child(wall)
	wall.setup("Stone Wall", _spot + UP + Vector2(60.0, 4.0), -PI * 0.5)
	await wait_seconds(1.0)
	var near_side := wall.footprint().position.x - _spot.x
	var bridge := FrostBridge.new()
	bridge.line = PackedVector2Array([_spot + UP + Vector2(-150.0, -4.0),
		_spot + UP + Vector2(150.0, -4.0)])
	var before := _sheets()
	_lab.add_child(bridge)
	await wait_physics_frames(2)
	var made := _sheets().filter(func(n: Node) -> bool: return not before.has(n))
	assert_eq(made.size(), 1)
	for sheet: IceSheet in made:
		assert_lt(sheet.position.x + sheet.width - _spot.x, near_side + 1.0, "ice")
		sheet.free()
	var caster := _wizard(UP + Vector2(30.0, 0.0))
	_surf(caster)
	await wait_physics_frames(2)
	var surf: TideSurf = _lab.get_tree().get_nodes_in_group("tide_surfs")[0]
	assert_lt(surf._ground_at(30.0), -50.0, "the wave reads the wall")
	surf.free()
	caster.free()
	var snow := Blizzard.new()
	snow.polygon = PackedVector2Array([Vector2(0.0, -60.0), Vector2(240.0, -60.0),
		Vector2(240.0, 60.0), Vector2(0.0, 60.0)])
	_lab.add_child(snow)
	snow.setup("Blizzard", _spot + UP + Vector2(-60.0, -22.0), 0.0)
	var low := _spot + UP + Vector2(0.0, -10.0)
	assert_true(snow.danger_at(low), "snow falls beside the wall")
	# (where it falls: danger_at answers for a wizard stood there, who is wider than the wall)
	assert_false(snow.wets(low + Vector2(60.0, 0.0)), "and none inside it")
	snow.free()
	wall.free()
	ground.free()


## What stands under the middle of the line, or hangs over it, does not decide for the whole line.
func test_frost_bridge_freezes_beside_a_wall_under_its_middle_and_under_a_low_roof() -> void:
	var ground := _rock(UP + Vector2(0.0, 20.0), Vector2(600.0, 40.0))
	for what: String in ["wall", "roof"]:
		var barrier: Node2D
		if what == "roof":
			barrier = _rock(UP + Vector2(0.0, -130.0), Vector2(600.0, 40.0))
		else:
			var wall := StoneWall.new()
			wall.wall_length = 120.0
			wall.wall_texture = _lab.earth_texture()
			_lab.add_child(wall)
			wall.setup("Stone Wall", _spot + UP + Vector2(0.0, 4.0), -PI * 0.5)
			barrier = wall
		await wait_seconds(1.0)
		var bridge := FrostBridge.new()
		bridge.line = PackedVector2Array([_spot + UP + Vector2(-150.0, -4.0),
			_spot + UP + Vector2(150.0, -4.0)])
		var before := _sheets()
		_lab.add_child(bridge)
		await wait_physics_frames(2)
		var made := _sheets().filter(func(n: Node) -> bool: return not before.has(n))
		assert_eq(made.size(), 1, "with a " + what)
		for sheet: IceSheet in made:
			assert_almost_eq(sheet.position.y - (_spot + UP).y, 0.0, 1.0, "the ice lies on the ground")
			assert_gt(sheet.width, 250.0 if what == "roof" else 100.0)
			sheet.free()
		barrier.free()
	ground.free()


## A line drawn from the bank out over a pool freezes the water, also with its middle over dry
## ground.
func test_frost_bridge_freezes_water_past_a_line_whose_middle_is_on_the_bank() -> void:
	var pond := _lab_pool()
	pond.ensure_grid()
	await wait_physics_frames(3)
	var left := pond.global_position.x
	assert_false(pond.freeze_span(left - 900.0, left - 700.0, 2.0), "no water there")
	assert_true(pond.freeze_span(left - 200.0, left + 100.0, 2.0), "water under the right of the line")
	var slabs: Array = pond.get("_slabs")
	if not slabs.is_empty():
		var slab: Dictionary = slabs.back()
		assert_gt(float(slab["x1"]), left + 80.0)
		assert_gt(float(slab["x0"]), left - 32.0, "the ice lies on the water")


## The waiting room's own pool of water, not a puddle an earlier test has left.
func _lab_pool() -> Pond:
	for each: Pond in _lab.get_tree().get_nodes_in_group("ponds"):
		if not each.lava and not each.loose:
			return each
	return null


## The box a shoal says it bites within goes where its water has run, past the pool as it was dug.
func test_a_shoal_box_follows_its_water() -> void:
	var pond := _lab_pool()
	var shoal := Piranhas.new()
	shoal.water = Rect2(pond.position, Vector2(pond.width, pond.depth))
	shoal.pond = pond
	_lab.add_child(shoal)
	pond.pour(pond.global_position + Vector2(-90.0, -20.0), 40.0)
	await wait_physics_frames(30)
	var outside := 0
	var beyond := 0
	for x in range(int(pond.global_position.x) - 150, int(pond.global_position.x), 4):
		for y in range(int(pond.global_position.y) - 40, int(pond.global_position.y) + 40, 4):
			var at := Vector2(x, y)
			if shoal.is_biting_at(at):
				beyond += 1
				outside += 0 if shoal.peril_box().has_point(at) else 1
	assert_gt(beyond, 0, "the water ran past the pool")
	assert_eq(outside, 0, "biting outside the box the shoal gives")
	shoal.free()


## Liquid at rest is drawn from the shapes it already has, also on the waiting room's untiled
## ground.
func test_a_still_pool_is_not_built_again_at_each_drawing() -> void:
	var pond := _lab_pool()
	pond.ensure_grid()
	await wait_physics_frames(2)
	pond.set_physics_process(false)  # (held still, as liquid at rest is)
	pond.grid.settle()
	pond.queue_redraw()
	await wait_physics_frames(5)
	var mesh: ArrayMesh = pond.get("_mesh")
	assert_not_null(mesh)
	pond.queue_redraw()
	await wait_physics_frames(5)
	assert_true(pond.get("_mesh") == mesh, "built again with nothing changed")
	pond.set_physics_process(true)


func _sheets() -> Array:
	return _lab.get_children().filter(func(n: Node) -> bool: return n is IceSheet)


## A Blizzard is water where its snow falls: from the clouds down to the ground, and not above.
func test_blizzard_is_water_where_it_snows() -> void:
	var wide := _blizzard(400.0, 300.0)
	var narrow := _blizzard(100.0, 300.0)
	await wait_physics_frames(2)
	assert_false(wide.wets(_spot + Vector2(200.0, -420.0)), "above the clouds")
	assert_true(narrow.wets(_spot + Vector2(50.0, -6.0)), "on the ground under it")
	assert_false(wide.wets(_spot + Vector2(-60.0, -200.0)), "beside it")
	wide.free()
	narrow.free()


func _blizzard(width: float, height: float) -> Blizzard:
	var storm := Blizzard.new()
	storm.polygon = PackedVector2Array([Vector2.ZERO, Vector2(0.0, 40.0), Vector2(width, 40.0),
		Vector2(width, 0.0)])
	_lab.add_child(storm)
	storm.setup("Blizzard", _spot + Vector2(0.0, -height), 0.0)
	return storm


## The jets that hiss before a Geyser bursts live long enough to rise: nothing starts them over.
func test_geyser_hiss_is_not_started_over_each_tick() -> void:
	var geyser := Geyser.new()
	geyser.position = _spot
	_lab.add_child(geyser)
	await wait_physics_frames(2)
	var hiss: CPUParticles2D = geyser.get_children().filter(func(n: Node) -> bool:
		return n is CPUParticles2D)[0]
	var amount := hiss.amount
	var speed := hiss.initial_velocity_max
	await wait_seconds(geyser.warning * 0.5)
	assert_eq(hiss.amount, amount, "setting the amount puts every drop back in the ground")
	assert_gt(hiss.initial_velocity_max, speed, "the hissing grows")
	geyser.free()


## A plant that burns down lets whoever is inside fall out free, and keeps nothing it did not give.
func test_burning_a_flytrap_frees_whoever_is_inside() -> void:
	for already: float in [0.0, 6.0]:
		var victim := _wizard(Vector2.ZERO)
		victim.root_time = already
		var trap := Flytrap.new()
		trap.position = _spot
		_lab.add_child(trap)
		await wait_seconds(0.8)
		assert_false(victim.visible, "swallowed")
		trap._ignite(Rect2(_spot + Vector2(-20.0, -40.0), Vector2(40.0, 40.0)))
		await wait_seconds(Flytrap.BURN_SECONDS + 0.2)
		assert_false(is_instance_valid(trap), "burned down")
		assert_true(victim.visible)
		assert_eq(victim.daze_time, 0.0)
		# (the longer root from before goes on running down)
		assert_almost_eq(victim.root_time, maxf(already - 0.8 - Flytrap.BURN_SECONDS - 0.2, 0.0), 0.2,
			"only the plant's own hold is taken back")
		victim.free()
	var mob := _mob("dummy")
	mob.spawn_left = 0.0
	mob.hp = 1000
	var second := Flytrap.new()
	second.position = _spot
	_lab.add_child(second)
	await wait_seconds(0.8)
	second._ignite(Rect2(_spot + Vector2(-20.0, -40.0), Vector2(40.0, 40.0)))
	await wait_seconds(Flytrap.BURN_SECONDS + 0.2)
	assert_false(mob.is_rooted())


## A level widens a Flare's light and the lamp each dancing light throws; the sight of a chant
## stays as it is.
func test_flare_and_dancing_lights_reach_farther_with_levels() -> void:
	var dark := CanvasModulate.new()
	dark.add_to_group("darkness")
	_lab.add_child(dark)
	var lamps := {}
	var reaches := {}
	for level: int in [1, 3]:
		var flare := Flare.new()
		flare.caster = _lab.player
		flare.set("level", level)
		_lab.add_child(flare)
		var lamp: PointLight2D = flare.get_children().filter(func(n: Node) -> bool:
			return n is PointLight2D)[0]
		lamps["Flare %d" % level] = lamp.texture_scale
		var past := flare.global_position + Vector2(Flare.LIGHT_RADIUS * SpellTargets.LIT_SHARE + 15.0,
			0.0)
		reaches[level] = SpellTargets.lit_near(get_tree(), past, 0.0, null)
		flare.free()
		var lights := DancingLights.new()
		lights.caster = _lab.player
		lights.level = level
		lights.dice = RandomNumberGenerator.new()
		_lab.add_child(lights)
		lights.set_physics_process(false)
		var before := get_tree().get_nodes_in_group("lights")
		lights._appear()
		for mote: Node in get_tree().get_nodes_in_group("lights"):
			if not before.has(mote):
				for child: Node in mote.get_children():
					if child is PointLight2D:
						lamps["Dancing Lights %d" % level] = child.texture_scale
				mote.free()
		lights.free()
	assert_gt(lamps["Flare 3"], lamps["Flare 1"])
	assert_gt(lamps["Dancing Lights 3"], lamps["Dancing Lights 1"])
	assert_false(reaches[1])
	assert_true(reaches[3], "it shows things farther off")
	dark.free()


## A double click is on the record of the tick, wherever the wizard is played: the wall it lands on
## comes down for one who knows the spell, and a flare goes out.
func test_a_double_click_undoes_a_stone_wall_and_a_flare() -> void:
	var wizard := _lab.player
	_put_player(Vector2(0.0, -4.0))
	wizard.set_physics_process(true)
	var wall := StoneWall.new()
	wall.wall_length = 120.0
	wall.wall_texture = _lab.earth_texture()
	_lab.add_child(wall)
	wall.setup("Stone Wall", wizard.global_position + Vector2(200, -40), 0.0)
	var flare := Flare.new()
	flare.caster = wizard
	_lab.add_child(flare)
	await wait_physics_frames(2)
	wizard.ledger = Ledger.new()
	wizard.keys.ask_to_undo_at(wall.to_global(Vector2(60, 0)))
	await wait_physics_frames(2)
	assert_false(wall.is_queued_for_deletion(), "they do not know the spell")
	wizard.ledger = Ledger.of(["Stone Wall"])
	wizard.keys.ask_to_undo_at(wall.to_global(Vector2(60, 0)))
	await wait_physics_frames(2)
	assert_false(is_instance_valid(wall))
	assert_true(is_instance_valid(flare), "it was not clicked")
	wizard.keys.ask_to_undo_at(flare.global_position)
	await wait_physics_frames(2)
	assert_false(is_instance_valid(flare))
	wizard.set_physics_process(false)


## Being swallowed is one more reason a wizard is not drawn: a fade that ends inside the plant does
## not show them, and one that has not ended still hides them once they are out.
func test_a_flytrap_shows_nobody_who_should_stay_hidden() -> void:
	for faded_when_out: bool in [true, false]:
		var victim := _wizard(Vector2.ZERO)
		victim.remove_from_group("player")  # (a person sees their own wizard, faded, faintly)
		victim.fade_time = 60.0
		WizardShow.animate(victim, 0.0)
		assert_false(victim.visible, "faded")
		var trap := Flytrap.new()
		trap.position = _spot
		_lab.add_child(trap)
		await wait_seconds(0.8)
		if not faded_when_out:
			victim.fade_time = 0.0
			WizardShow.animate(victim, 0.0)
		assert_false(victim.visible, "swallowed")
		await wait_seconds(Flytrap.HOLD_SECONDS)
		assert_eq(victim.visible, not faded_when_out)
		trap.free()
		victim.free()
