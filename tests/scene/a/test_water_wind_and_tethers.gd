extends CreatureStage

## What a stream, a wind and a tether do to what they touch.


## The jet pushes a boulder once each time it works, however many drops are on it, as it pushes a
## body.
func test_water_jet_pushes_a_boulder_once_a_tick() -> void:
	var speeds := []
	for drops: int in [1, 18]:
		var rock := Boulder.new()
		rock.gravity_scale = 0.0
		rock.position = _spot + Vector2(0.0, -200.0)
		_lab.add_child(rock)
		var jet := WaterJet.new()
		jet.dice = _lab.state.dice.branch()
		jet.caster = _lab.player
		_lab.add_child(jet)
		jet.set_physics_process(false)
		for k in drops:
			jet._drops.append({"pos": rock.position + Vector2(-20.0, 0.0), "vel": Vector2.RIGHT, "age": 0.1,
				"life": 1.0, "size": 1.0, "stopped": k % 2 == 1})
		await wait_physics_frames(1)
		jet._work()
		await wait_physics_frames(2)
		speeds.append(rock.linear_velocity.length())
		rock.free()
		jet.free()
	assert_gt(speeds[0], 100.0)
	assert_almost_eq(speeds[1], speeds[0], 5.0)


## Spores the wind has taken slow no one, while a tick played over from before the wind still does.
func test_cleared_spores_no_longer_slow() -> void:
	var puff := SporePuff.new()
	puff.dice = _lab.state.dice.branch()
	_lab.add_child(puff)
	var wizard := _lab.player
	wizard.set_physics_process(false)
	await wait_physics_frames(40)  # (long enough for it to have breathed)
	var spore: Vector2 = (puff.get("_puffs") as Array)[0]["pos"]
	wizard.global_position += spore - wizard.center()
	puff.touch(wizard)
	assert_gt(wizard.slow_time, 0.0, "a live spore slows")
	puff.dissipate()
	wizard.slow_time = 0.0
	puff.touch(wizard)
	assert_eq(wizard.slow_time, 0.0, "a cleared one does not")
	await wait_physics_frames(6)
	puff.touch(wizard)
	assert_eq(wizard.slow_time, 0.0)
	# played over from before the wind: the last tick there were spores, however far back that now is
	var trail: Array = puff.get("_trail")
	var back := 1
	while back < trail.size() - 1 and (trail[trail.size() - 1 - back] as Array).is_empty():
		back += 1
	wizard.replaying = true
	wizard.replay_back = back
	var was: Vector2 = trail[trail.size() - 1 - back][0]["pos"]
	wizard.global_position += was - wizard.center()
	puff.touch(wizard)
	wizard.replaying = false
	assert_gt(wizard.slow_time, 0.0, "as it did then")
	puff.free()


## A person's machine plays ticks over: a slow from spores must come out as it did live, at every
## tick they were in them, and take no stamina.
func test_a_replayed_tick_in_spores_slows_as_the_live_one_did() -> void:
	var puff := SporePuff.new()
	puff.dice = _lab.state.dice.branch()
	_lab.add_child(puff)
	var wizard := _lab.player
	wizard.set_physics_process(false)
	await wait_physics_frames(40)
	var spore: Vector2 = (puff.get("_puffs") as Array)[0]["pos"]
	wizard.global_position += spore - wizard.center()
	var trail: Array = puff.get("_trail")
	var stamina := wizard.max_stamina
	wizard.replaying = true
	for back in range(1, 6):
		var was: Vector2 = trail[trail.size() - 1 - back][0]["pos"]
		wizard.global_position += was - wizard.center()
		wizard.slow_time = 0.0
		wizard.replay_back = back
		puff.touch(wizard)
		assert_eq(wizard.slow_time, SporePuff.SLOW_SECONDS, "%d ticks back" % back)
	wizard.replaying = false
	wizard.replay_back = 0
	wizard.slow_time = 0.0
	assert_eq(wizard.max_stamina, stamina, "a tick played over harms nobody")
	puff.free()


## A tick played over asks where the spores were at it, not where they are now, and by the body's
## hitbox: head and feet meet them.
func test_a_replay_meets_the_spores_of_its_tick() -> void:
	var puff := SporePuff.new()
	puff.dice = _lab.state.dice.branch()
	_lab.add_child(puff)
	puff.set_physics_process(false)
	var wizard := _lab.player
	wizard.set_physics_process(false)
	var spore := _spot + Vector2(300.0, -300.0)
	var then := {"pos": spore, "born": spore + Vector2(1000.0, 0.0), "vel": Vector2.ZERO, "age": 0.0,
		"size": 1.0, "stopped": false}
	var now := then.duplicate()
	now["pos"] = spore + Vector2(600.0, 0.0)
	puff._puffs = [now]
	puff._trail = [[then], [now]]
	var r := 10.0  # a puff just let go
	wizard.replaying = true
	wizard.replay_back = 1
	for gap: float in [-2.0, 2.0]:
		for feet: Vector2 in [spore + Vector2(0.0, r + 74.0 + gap), spore + Vector2(0.0, -r - gap)]:
			wizard.global_position = feet
			wizard.slow_time = 0.0
			puff.touch(wizard)
			assert_eq(wizard.slow_time > 0.0, gap < 0.0, "feet at %s from the puff" % (feet - spore))
	wizard.replaying = false
	wizard.slow_time = 0.0
	puff.free()


## Those shots that are areas, and those that are not.
func test_gust_turns_every_shot() -> void:
	var at := _spot + Vector2(100.0, -60.0)
	var ball := FlamingSphere.new()
	ball.direction = -1.0
	var shots := {"hail": HailStone.new(), "sphere": ball, "boulder": Boulder.new(),
		"rock": FallingRock.new(), "pebble": Pebble.new()}
	for kind: String in shots:
		var shot: Node2D = shots[kind]
		shot.position = at
		_lab.add_child(shot)
		if shot is Pebble:
			shot.setup("Pebble", at, PI)
		shot.set_physics_process(false)
		await wait_physics_frames(2)
		var gust := Gust.new()
		_lab.add_child(gust)
		gust.setup("Gust", at + Vector2(-60.0, 0.0), 0.0)
		await wait_physics_frames(3)
		assert_gt((shot.heading() as Vector2).x, 0.4, kind)
		shot.free()
		gust.free()


## What comes to the far side of the funnel goes back, and for what falls into it that side is its
## foot.
func test_tornado_turns_what_falls_into_it() -> void:
	for kind: Node2D in [HailStone.new(), Boulder.new()]:
		var storm := Tornado.new()
		storm.dice = _lab.state.dice.branch()
		storm.position = _spot
		_lab.add_child(storm)
		kind.position = storm.global_position + Vector2(10.0, -160.0)
		_lab.add_child(kind)
		var rose := false
		for k in 90:
			await wait_physics_frames(1)
			rose = rose or (is_instance_valid(kind) and (kind.heading() as Vector2).y < -0.5)
		assert_true(rose, "thrown back up")
		if is_instance_valid(kind):
			kind.free()
		storm.free()


func test_tornado_turns_a_rolling_sphere() -> void:
	var storm := Tornado.new()
	storm.dice = _lab.state.dice.branch()
	storm.position = _spot
	_lab.add_child(storm)
	var ball := FlamingSphere.new()
	ball.direction = 1.0
	ball.position = _spot + Vector2(-120.0, -20.0)
	_lab.add_child(ball)
	for k in 240:
		await wait_physics_frames(1)
		if ball.direction < 0.0:
			break
	assert_eq(ball.direction, -1.0)
	ball.free()
	storm.free()


## A shot going across goes all the way through the funnel, and leaves its far side the way it came,
## level. (The funnel reaches from 96 px left of its middle to 75 px right of it at most.)
func test_tornado_turns_a_level_shot_at_its_far_side() -> void:
	for side: float in [1.0, -1.0]:
		for shot: Node2D in [FlamingSphere.new(), Fireball.new()]:
			var storm := Tornado.new()
			storm.dice = _lab.state.dice.branch()
			storm.position = _spot
			_lab.add_child(storm)
			var at := storm.global_position + Vector2(-180.0 * side, 105.0)
			shot.position = at
			if shot is FlamingSphere:
				shot.direction = side
			_lab.add_child(shot)
			if shot is Fireball:
				shot.setup("Ignite", at, Vector2(side, 0.0).angle())
			var farthest := -INF
			for k in 240:
				await wait_physics_frames(1)
				farthest = maxf(farthest, (shot.global_position.x - storm.global_position.x) * side)
				if (shot.heading() as Vector2).x * side < 0.0:
					break
			var edge := 57.0 if side > 0.0 else 96.0  # (the funnel's foot, on the far side)
			var kind := "%s going %d" % [shot.get_script().get_global_name(), side]
			assert_almost_eq((shot.heading() as Vector2).x, -side, 0.01, kind)
			assert_almost_eq((shot.heading() as Vector2).y, 0.0, 0.01, kind)
			assert_between(farthest, edge - 30.0, edge + 30.0, kind)
			shot.free()
			storm.free()


## A shot cast by somebody standing in the funnel, out by the side they stand on, is not thrown back
## at them.
func test_tornado_lets_a_shot_out_that_began_in_it() -> void:
	for side: float in [1.0, -1.0]:
		var storm := Tornado.new()
		storm.dice = _lab.state.dice.branch()
		storm.position = _spot
		_lab.add_child(storm)
		var shot := Fireball.new()
		var at := storm.global_position + Vector2(30.0 * side, 105.0)
		shot.position = at
		_lab.add_child(shot)
		shot.setup("Ignite", at, Vector2(side, 0.0).angle())
		var farthest := 0.0
		for k in 60:
			await wait_physics_frames(1)
			if not is_instance_valid(shot) or shot.heading().x * side < 0.0:
				break
			farthest = maxf(farthest, (shot.global_position.x - storm.global_position.x) * side)
		assert_gt(farthest, 140.0, "going %d" % side)
		if is_instance_valid(shot):
			shot.free()
		storm.free()


## A Lodestone on its way home is going the other way from the way it was thrown.
func test_tornado_turns_a_lodestone_on_its_way_home() -> void:
	var storm := Tornado.new()
	storm.dice = _lab.state.dice.branch()
	storm.position = _spot
	_lab.add_child(storm)
	var thrower := _wizard(Vector2(400.0, 0.0))
	var at := Vector2(storm.global_position.x - 320.0, thrower.center().y)
	var stone := Lodestone.new()
	stone.caster = thrower
	stone.position = at
	_lab.add_child(stone)
	stone.setup("Lodestone", at, PI)
	stone.deflected()  # (now it flies for home, to the right)
	var turned := false
	for k in 60:
		await wait_physics_frames(1)
		if not is_instance_valid(stone):
			break
		turned = turned or stone.velocity().x < -300.0
	assert_true(turned, "sent back the way it came")
	if is_instance_valid(stone):
		stone.free()
	storm.free()
	thrower.free()


## A wind that lets a shot cover half its way makes it take twice as long over the same path, a
## stone that falls included.
func test_headwind_slows_every_shot() -> void:
	var from := _spot + Vector2(-100.0, -400.0)
	for script: GDScript in [Pebble, Lodestone, FireworkRocket, Fireball]:
		var ends := []
		for pace: float in [1.0, 0.5]:
			var shot: Projectile = script.new()
			shot.caster = _lab.player
			if shot is FireworkRocket:
				shot.target = from + Vector2(5000.0, 0.0)
			_lab.add_child(shot)
			shot.setup("Pebble", from, 0.0)
			shot.set_physics_process(false)
			for k in roundi(10.0 / pace):
				shot.hinder(pace)
				shot._act(1.0 / 60.0)
			ends.append(shot.global_position)
			shot.free()
		var kind := script.get_global_name()
		assert_gt((ends[0] as Vector2).x, from.x + 50.0, kind)
		assert_almost_eq((ends[1] as Vector2).x, (ends[0] as Vector2).x, 1.0, kind)
		assert_almost_eq((ends[1] as Vector2).y, (ends[0] as Vector2).y, 4.0, kind)


## In the open sky the shots of someone who flies rise against the fall, the ones that move in their
## own way too; and a lifted Lodestone still comes home.
func test_every_shot_of_a_flier_rises() -> void:
	var caster := _wizard(Vector2(0.0, -2000.0))
	var heights := {}
	for flying: bool in [false, true]:
		caster.flying = flying
		var shots := {"Ignite": Fireball.new(), "Pebble": Pebble.new(), "Lodestone": Lodestone.new()}
		for spell: String in shots:
			var shot: Projectile = shots[spell]
			shot.caster = caster
			_lab.add_child(shot)
			shot.setup(spell, caster.center(), 0.0)
		await wait_physics_frames(20)
		for spell: String in shots:
			heights["%s %s" % [spell, flying]] = (shots[spell] as Node2D).global_position.y
			(shots[spell] as Node).free()
	for spell: String in ["Ignite", "Pebble", "Lodestone"]:
		assert_lt(heights[spell + " true"], heights[spell + " false"] - 20.0, spell)
	var stone := Lodestone.new()
	stone.caster = caster
	_lab.add_child(stone)
	stone.setup("Lodestone", caster.center(), 0.0)
	await wait_physics_frames(240)
	assert_false(Lodestone.out(caster), "it comes home")
	caster.free()


## A rocket bursts where its star was drawn, in the open sky too.
func test_a_fliers_firework_bursts_where_it_was_drawn() -> void:
	var caster := _wizard(Vector2(0.0, -2000.0))
	caster.flying = true
	var rocket := FireworkRocket.new()
	rocket.caster = caster
	rocket.target = caster.center() + Vector2(500.0, -60.0)
	var drawn := rocket.target
	_lab.add_child(rocket)
	rocket.setup("Fireworks", caster.center(), 0.0)
	await wait_physics_frames(60)
	var bursts := _lab.get_children().filter(func(n: Node) -> bool: return n is FireworkSparks)
	assert_eq(bursts.size(), 1)
	for burst: Node2D in bursts:
		assert_lt(burst.global_position.distance_to(drawn), 12.0)
		burst.free()
	caster.free()
