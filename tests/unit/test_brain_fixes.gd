extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")


func test_wizard_route_commits_air_direction_at_takeoff() -> void:
	var route := WizardRoute.new()
	var path: Array[Vector2i] = [Vector2i(2, 5), Vector2i(6, 5)]
	route.set_path(path)

	var floor_body := StaticBody2D.new()
	add_child(floor_body)
	var fcol := CollisionShape2D.new()
	var fshape := RectangleShape2D.new()
	fshape.size = Vector2(200, 16)
	fcol.shape = fshape
	floor_body.add_child(fcol)
	floor_body.global_position = Vector2(2.5 * WizardRoute.TILE, 6.0 * WizardRoute.TILE + 8.0)

	var body := CharacterBody2D.new()
	add_child(body)
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20, 40)
	col.shape = shape
	body.add_child(col)
	body.global_position = Vector2(2.5 * WizardRoute.TILE, 6.0 * WizardRoute.TILE - 20.0)
	body.velocity = Vector2(0.0, 20.0)
	await wait_physics_frames(2)
	body.move_and_slide()

	var takeoff := route.steer(body, 1.0 / 60.0)
	assert_true(bool(takeoff["jump"]), "Expected takeoff jump for 4-tile gap")
	assert_eq(float(takeoff["dir"]), 1.0, "Takeoff direction should point toward goal tile")
	var air_speed := float(takeoff["speed"])

	# Move body past the target while airborne: direction and speed must stay committed.
	body.global_position = Vector2(9.0 * WizardRoute.TILE, 4.0 * WizardRoute.TILE)
	body.velocity = Vector2(air_speed, -100.0)
	body.move_and_slide()
	var midair := route.steer(body, 1.0 / 60.0)
	assert_eq(float(midair["dir"]), 1.0, "Airborne route must keep takeoff direction")
	assert_almost_eq(float(midair["speed"]), air_speed, 0.01)

	body.queue_free()
	floor_body.queue_free()


func test_brain_belief_tracks_seen_copies_without_reading_rival_ledger() -> void:
	var me: Wizard = WIZARD_SCENE.instantiate()
	me.human = false
	var rival: Wizard = WIZARD_SCENE.instantiate()
	rival.human = false
	add_child(me)
	add_child(rival)
	me.set_physics_process(false)
	rival.set_physics_process(false)
	await wait_physics_frames(1)
	var brain := WizardBrain.new(me)
	var belief := BrainBelief.new(brain, me)

	# Rival ledger holds level 5 Ignite — belief must ignore it and start at level 1.
	rival.ledger.learn("Ignite")
	rival.ledger.learn("Ignite")
	rival.ledger.learn("Ignite")
	rival.ledger.learn("Ignite")
	rival.ledger.learn("Ignite")
	assert_eq(belief.spell_level(rival, "Ignite"), 1)

	# Recording seen copies increments the believed level.
	var row := belief.record(rival)
	row["copies"]["Ignite"] = 3
	assert_eq(belief.spell_level(rival, "Ignite"), 3)

	# Recording a visible Fire familiar adds FAMILIAR_LEVELS to Fire spells only.
	row["familiar"] = "Fire"
	assert_eq(belief.spell_level(rival, "Ignite"), 3 + Ledger.FAMILIAR_LEVELS)
	assert_eq(belief.spell_level(rival, "Frostbolt"), 1)

	me.queue_free()
	rival.queue_free()


func test_move_plan_offers_dry_tide_surf_only_when_faster_than_walking() -> void:
	var width := 48
	var height := 8
	var cells := TileGrid.new()
	cells.size = Vector2i(width, height)
	cells.data = PackedByteArray()
	cells.data.resize(width * height)
	# Solid floor along row 5.
	for x in width:
		cells.data[5 * width + x] = 1
	var map := MoveMap.new(cells, height - 1)

	var surf: Spell = SpellData.spells["Tide Surf"]
	var plan := MovePlan.new(
		map,
		Vector2i(2, 4),
		Vector2i(36, 4),
		{
			"spells": [surf],
			"stamina": Wizard.MAX_STAMINA,
			"most": Wizard.MAX_STAMINA,
			"keep": 0.0,
			"pace": Wizard.SPEED,
			"draw": func(_s: Spell) -> float: return 0.3,
		}
	)
	var start := PlanPlace.new()
	start.tile = Vector2i(2, 4)
	start.key = plan._key(start.tile, false, 0)
	start.left = Wizard.MAX_STAMINA
	var rides: Array = plan._spells.rides
	assert_gt(rides.size(), 0, "Tide Surf should be registered in PlanSpells.rides")
	plan._best.clear()
	plan._ride(start, rides[0])
	var found_dry := false
	for place: PlanPlace in plan._best.values():
		if place.leg != null and place.leg.kind == "ride" and not place.leg.casts[0].has("span"):
			found_dry = true
			break
	assert_true(found_dry, "Long dry stretch should offer a dry Tide Surf ride leg")

	# Very short stretch (walk is faster than draw + SETTLE + ride) should not emit a dry ride.
	var short_cells := TileGrid.new()
	short_cells.size = Vector2i(12, height)
	short_cells.data = PackedByteArray()
	short_cells.data.resize(12 * height)
	for x in 12:
		short_cells.data[5 * 12 + x] = 1
	var short_map := MoveMap.new(short_cells, height - 1)
	var short_plan := MovePlan.new(
		short_map,
		Vector2i(2, 4),
		Vector2i(8, 4),
		{
			"spells": [surf],
			"stamina": Wizard.MAX_STAMINA,
			"most": Wizard.MAX_STAMINA,
			"keep": 0.0,
			"pace": Wizard.SPEED,
			"draw": func(_s: Spell) -> float: return 0.8,
		}
	)
	var short_start := PlanPlace.new()
	short_start.tile = Vector2i(2, 4)
	short_start.key = short_plan._key(short_start.tile, false, 0)
	short_start.left = Wizard.MAX_STAMINA
	short_plan._best.clear()
	short_plan._ride(short_start, short_plan._spells.rides[0])
	assert_eq(short_plan._best.size(), 0, "Short dry stretch must not offer a slower Tide Surf ride")


func test_brain_notice_keeps_boxes_within_same_physics_frame() -> void:
	var me: Wizard = WIZARD_SCENE.instantiate()
	me.human = false
	add_child(me)
	me.set_physics_process(false)
	await wait_physics_frames(1)
	var brain := WizardBrain.new(me)
	var notice := BrainNotice.new(brain, me)
	notice._frame = Engine.get_physics_frames()
	notice._from = me.global_position
	notice._boxed = true
	notice._boxes.append(Rect2(0, 0, 32, 32))
	me.global_position += Vector2(10.0, 0.0)
	notice._fresh()
	assert_true(notice._boxed, "_boxes cache must persist when only position changes in same frame")
	assert_eq(notice._boxes.size(), 1)
	me.queue_free()
