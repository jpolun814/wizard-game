extends GutTest

## What an AI wizard does in the worlds where nobody walks: the sky, and the sea.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


## The first world of a match in this biome, with one AI wizard awake in it and nobody else about.
func _alone_in(biome: String, world_seed := 11) -> Wizard:
	_host.state.first_biome = biome
	_host.state.next_seed = world_seed
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	var me: Wizard = null
	for seat: Wizard in world.seats:
		if me == null and is_instance_valid(seat) and seat.brain != null:
			me = seat
		elif is_instance_valid(seat):
			seat.untouchable = 1.0e9
			seat.global_position.x = world.view_limits.end.x - 100.0
			seat.set_physics_process(false)
	me.brain.dormant = false
	return me


## The sky ends with nothing to see there, so a place to look at may lie past its end. Having felt
## the end, it goes to look somewhere else (#319).
func test_it_does_not_press_against_the_bottom_of_the_sky() -> void:
	var me := await _alone_in("sky")
	var brain: SkyBrain = me.brain
	for page: Node in me.get_tree().get_nodes_in_group("pages"):
		page.free()
	me.global_position = Vector2(me.global_position.x, SurfaceGen.SKY_BOTTOM_ROW * 32.0 - 200.0)
	await wait_physics_frames(3)
	var here: Vector2i = brain.explore.square_of(me.global_position)
	# all it can fly in for a long way to either side has been looked at
	for x in range(-8, 9):
		for y in range(here.y + 1):
			brain.explore.explored[Vector2i(here.x + x, y)] = true
	var pressed := 0
	for _k in 300:
		await wait_physics_frames(1)
		if me.edge_touch.y > 0.0:
			pressed += 1
	gut.p("pressed %d of 300 frames, looking at %s from %s" % [pressed, brain.goals.get("_look"),
		me.global_position])
	assert_lt(pressed, 150, "frames of five seconds against the end of the sky")


## Its breath is running out in the middle of a fight under water: it goes up for air, whatever its
## feet were doing there, and does not drown at the bottom with the surface in reach (#323). Nor do
## the strokes it stands still for hold it down there (#420).
func test_it_goes_up_for_air_out_of_a_fight(
	world_seed: int = use_parameters([11, 2, 3, 4])) -> void:
	var me := await _alone_in("ocean", world_seed)
	var foe := _rival_of(me)
	for on_the_bed: bool in [false, true]:
		var at := _deep_water(me, on_the_bed)
		me.global_position = at
		me.velocity = Vector2.ZERO
		me.max_stamina = 100.0
		await wait_physics_frames(3)
		me.lungs.air = 3.0
		var drowned := 0
		var up := false
		for _k in 480:
			foe.global_position = at + Vector2(180.0, 0.0)
			foe.max_stamina = 100.0
			foe.stamina = 100.0
			await wait_physics_frames(1)
			up = up or not me.lungs.submerged()
			if me.lungs.submerged() and me.lungs.air <= 0.0:
				drowned += 1
			# (its lungs full again, it has breath for longer than is left of the eight seconds)
			if up and me.lungs.air >= Lungs.BREATH:
				break
		var said := "from the bed" if on_the_bed else "from open water"
		gut.p("%s: drowning %d frames of at most 480, came up %s" % [said, drowned, up])
		assert_true(up, "came up for air, " + said)
		# (five of these eight seconds are past its breath, had it stayed down; a blow may be worth some)
		assert_lt(drowned, 150, "frames without a breath, " + said)


## The price of a stop is one of breath run out: one with breath to spare casts down there (#420).
## The rival stays beside it, so there is a fight the whole time; and the casts of three oceans are
## counted together, as what it holds in one may not suit. (Charged for breath it still has, it
## cast nothing in any of the three.)
func test_with_breath_to_spare_it_casts_under_water() -> void:
	var made := [0]
	for world_seed: int in [3, 4, 5]:
		var me := await _alone_in("ocean", world_seed)
		var foe := _rival_of(me)
		(_host.current as Arena).casting.cast_made.connect(
			func(_spell: String, _from: Vector2, _aim: float, caster: Wizard) -> void:
				if caster == me and me.lungs.submerged():
					made[0] += 1)
		me.global_position = _deep_water(me, true)
		me.velocity = Vector2.ZERO
		await wait_physics_frames(3)
		for _k in 240:
			foe.global_position = me.global_position + Vector2(180.0, 0.0)
			foe.max_stamina = 100.0
			me.lungs.air = Lungs.BREATH
			await wait_physics_frames(1)
		after_each()
		before_each()
	gut.p("%d casts" % made[0])
	assert_gt(made[0], 0, "casts made under water with its lungs full")


## What a stop to draw takes of its breath: nothing with breath to spare, and with little left, more
## the longer it lasts (#420).
func test_a_stop_under_water_costs_breath_only_when_it_is_short() -> void:
	var me := await _alone_in("ocean")
	me.brain.dormant = true
	me.global_position = _deep_water(me, false)
	me.velocity = Vector2.ZERO
	await wait_physics_frames(3)
	me.lungs.air = Lungs.BREATH
	assert_eq(me.brain.breath.lost_by_stopping(0.5), 0.0, "breath to spare")
	me.lungs.air = 0.0
	var short: float = me.brain.breath.lost_by_stopping(0.5)
	assert_gt(short, Lungs.DROWN_RATE * 0.5, "the stop itself, and the height lost in it")
	assert_gt(me.brain.breath.lost_by_stopping(1.0), short, "a longer stop")


## A stroke that does not stop its feet takes none of its breath: it swims on for air as it draws
## (#420).
func test_a_stroke_drawn_on_the_way_up_costs_no_breath() -> void:
	var me := await _alone_in("ocean")
	me.brain.dormant = true
	me.global_position = _deep_water(me, true)
	me.velocity = Vector2.ZERO
	await wait_physics_frames(30)
	assert_true(me.is_on_floor(), "it has come to rest on the bed")
	me.lungs.air = 0.0
	var prices := {}
	for kind: String in ["air", "route"]:
		me.brain.places.choice = {"kind": kind}
		me.brain.hands._stroke_cache.clear()
		assert_true(me.brain.hand.drag_ok("Berry Bush", me.brain.draw_time("Berry Bush"),
			Vector2.RIGHT), "at rest nothing drags it")
		prices[kind] = me.brain.hands._stroke_cost("Berry Bush", Vector2.RIGHT)
	assert_gt(prices["route"], prices["air"], "on its route it stops for the stroke")


## What a spell is worth to hold is its worth over many casts, so it is not marked down by one look
## taken while sinking, short of breath, when it could not be drawn at all (#420).
func test_a_spell_is_worth_as_much_sinking_as_on_the_bed() -> void:
	var me := await _alone_in("ocean")
	me.brain.dormant = true
	me.global_position = _deep_water(me, true)
	await wait_physics_frames(3)
	var on_the_bed: float = me.brain.hands.cost_of("Berry Bush")
	me.global_position = _deep_water(me, false)
	me.velocity = Vector2(0.0, Wizard.SINK_SPEED)
	me.lungs.air = 0.0
	assert_false(me.brain.hand.drag_ok("Berry Bush", me.brain.draw_time("Berry Bush"), Vector2.RIGHT),
		"sinking, it could not draw it")
	assert_eq(me.brain.hands.cost_of("Berry Bush"), on_the_bed)


## A breath run out is nothing a shield or hiding keeps off, so drowning makes neither worth more
## (#420).
func test_drowning_is_not_taken_for_blows_coming() -> void:
	var me := await _alone_in("ocean")
	me.brain.dormant = true
	await wait_physics_frames(3)
	var before: float = me.brain.self_model.incoming()
	WizardBody.lose_max(me, 20.0)
	assert_eq(me.brain.self_model.incoming(), before, "after drowning")
	WizardBody.take_off(me, 20.0)
	assert_gt(me.brain.self_model.incoming(), before, "after a blow")


## Going up for air is weighed only by one who can run out of it.
func test_with_the_deep_breath_it_does_not_think_of_air() -> void:
	var me := await _alone_in("ocean")
	me.brain.dormant = true
	me.global_position = _deep_water(me, false)
	await wait_physics_frames(3)
	for blessed: bool in [false, true]:
		me.deep_breath_time = 30.0 if blessed else 0.0
		me.brain.places.choose()
		var kinds: Array = me.brain.places.scored.map(func(p: Dictionary) -> String: return p["kind"])
		assert_eq(kinds.has("air"), not blessed, "blessed: %s" % blessed)


## Somebody for it to fight, held still beside it.
func _rival_of(me: Wizard) -> Wizard:
	for seat: Wizard in _host.current.seats:
		if is_instance_valid(seat) and seat != me:
			seat.untouchable = 0.0
			return seat
	return null


## A place in the open sea, on its bed or some way over it.
func _deep_water(me: Wizard, on_the_bed: bool) -> Vector2:
	var sea: Rect2 = me.get_tree().get_first_node_in_group("waters").region()
	var space := me.get_world_2d().direct_space_state
	var bed := sea.position
	for k in range(1, 20):  # (the deepest of a few places: there are islands and wrecks)
		var top := Vector2(sea.position.x + sea.size.x * k / 20.0, sea.position.y + 40.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(top,
			top + Vector2(0.0, 1000.0), 1))
		if not hit.is_empty() and hit["position"].y > bed.y:
			bed = hit["position"]
	return bed - Vector2(0.0, 2.0 if on_the_bed else 150.0)
