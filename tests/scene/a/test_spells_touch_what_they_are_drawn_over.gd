extends TouchRows

## A blow lands where the picture of the thing meets the body's hitbox, and nowhere else (#366).
## One row for each effect: how far its picture reaches from a middle, how it is put there, and how
## it strikes. A wizard is stood with its head, its feet and its side 2 px into the picture, where
## the blow lands, and 2 px clear of it, where it does not. A new effect is a new row.

# from a falling picture's middle to the piranhas' pool round it
const POOL := Vector2(300.0, 200.0)


## A spray of one drop or puff, just let go: it hangs where the picture's middle is.
func _spray(node: Node2D, drops: String, middle: Vector2) -> Node2D:
	node.set("dice", _lab.state.dice.branch())
	node.set("caster", _lab.player)
	_still(node)
	node.set(drops, [{"pos": middle, "born": middle + Vector2(1000.0, 0.0), "vel": Vector2.ZERO,
		"age": 0.0, "life": 1.0, "size": 1.0, "stopped": false}])
	return node


func _sphere(middle: Vector2, _who: Wizard) -> Node:
	var ball := FlamingSphere.new()
	ball.position = middle
	return _still(ball)


func _lodestone(middle: Vector2, _who: Wizard) -> Node:
	var stone := Lodestone.new()
	stone.caster = _lab.player
	stone.setup("Lodestone", middle, 0.0)
	stone.position = middle
	return _still(stone)


## A swarm of one bat, flying at the middle.
func _swarm(middle: Vector2, _who: Wizard) -> Node:
	var swarm := BatSwarm.new()
	swarm.position = middle
	_still(swarm)
	swarm._bats = [{"offset": Vector2.ZERO, "phase": 0.0, "flap": 0}]
	return swarm


## A bat's pixels, all its beats together, about the middle of its picture.
static func _bat_pixels() -> PackedVector2Array:
	var size := Vector2(BatSwarm.ART.get_width() / BatSwarm.ART_FRAMES, BatSwarm.ART.get_height())
	var frames := []
	for k in BatSwarm.ART_FRAMES:
		var frame := AtlasTexture.new()
		frame.atlas = BatSwarm.ART
		frame.region = Rect2(Vector2(k * size.x, 0.0), size)
		frames.append(frame)
	return _pixels(frames, -size * 0.5)


func _snail(middle: Vector2, who: Wizard) -> Node:
	var snail := InvincibleSnail.new()
	snail.target = who
	snail.position = middle
	return _still(snail)


func _sparks(middle: Vector2, _who: Wizard) -> Node:
	var sparks := FireworkSparks.new()
	sparks.position = middle
	_still(sparks)
	sparks._sparks = [{"pos": middle, "vel": Vector2.ZERO, "age": 0.1, "cool": 0}]
	return sparks


func _cooled(middle: Vector2, who: Wizard) -> Node:
	var sparks := _sparks(middle, who) as FireworkSparks
	sparks._sparks = [{"pos": middle, "vel": Vector2.ZERO, "age": 1.0, "cool": 1}]
	return sparks


func _rock(middle: Vector2, _who: Wizard) -> Node:
	var rock := FallingRock.new()
	rock.position = middle
	return _still(rock)


## A shoal of one fish, in a pool that is round everyone the rows stand.
func _fish(middle: Vector2, _who: Wizard) -> Node:
	var shoal := Piranhas.new()
	shoal.water = Rect2(middle - POOL, POOL * 2.0)
	shoal.count = 1
	_still(shoal)
	shoal._fish[0]["pos"] = middle
	return shoal


func _rows() -> Array[Dictionary]:
	# the reaches are those of the pictures: see each one's size
	return [
		{"name": "Flaming Sphere", "danger": true, "reach": _box(14.0, 14.0), "make": _sphere,
			"strike": func(ball: FlamingSphere, _at: Vector2, _who: Wizard) -> void: ball._burn()},
		{"name": "Lodestone", "danger": true, "reach": _box(7.0, 6.0), "make": _lodestone,
			"strike": func(stone: Lodestone, _at: Vector2, _who: Wizard) -> void: stone._strike()},
		# (a lone droplet of the jet, 4 x 5 px: the stream is asked about by itself)
		{"name": "Water Jet", "pushes": true, "reach": _box(2.5, 2.5),
			"make": func(at: Vector2, _who: Wizard) -> Node:
				var jet := _spray(WaterJet.new(), "_drops", at) as WaterJet
				jet._mouth = at  # (no way flown: no stream)
				return jet,
			"strike": func(jet: WaterJet, _at: Vector2, _who: Wizard) -> void: jet._work()},
		# (the other sprays are as round as the puff is when it is let go)
		{"name": "Fire Breath", "danger": true, "reach": _box(8.0, 8.0),
			"make": func(at: Vector2, _who: Wizard) -> Node:
				var breath := _spray(FireBreath.new(), "_puffs", at) as FireBreath
				breath._age = FireBreath.LIFE  # (poured out: the puff alone is asked about)
				return breath,
			"strike": func(breath: FireBreath, _at: Vector2, _who: Wizard) -> void:
				breath.damage = 4.0
				breath._burn()},
		{"name": "Spore Puff", "danger": true, "reach": _box(10.0, 10.0),
			"make": func(at: Vector2, _who: Wizard) -> Node:
				return _spray(SporePuff.new(), "_puffs", at),
			"strike": func(puff: SporePuff, _at: Vector2, _who: Wizard) -> void: puff._poison()},
		{"name": "Bat Swarm", "danger": true, "pixels": _bat_pixels(), "make": _swarm,
			"strike": func(swarm: BatSwarm, _at: Vector2, _who: Wizard) -> void: swarm._gnaw()},
		{"name": "Immortal Snail", "danger": true, "reach": _box(11.0, 5.0, 8.0), "make": _snail,
			"strike": func(snail: InvincibleSnail, _at: Vector2, _who: Wizard) -> void:
				snail.flies = true
				snail.target = _lab.player  # (off far away: it creeps a little that way, and no more)
				snail._physics_process(0.0)},
		{"name": "Fireworks sparks", "danger": true, "reach": _box(4.5, 4.5), "make": _sparks,
			"strike": func(sparks: FireworkSparks, _at: Vector2, _who: Wizard) -> void:
				sparks._touch()},
		# (cooled, its picture is 5 px high)
		{"name": "A cooled spark", "danger": true, "reach": _box(2.5, 2.5), "make": _cooled,
			"strike": func(sparks: FireworkSparks, _at: Vector2, _who: Wizard) -> void:
				sparks._touch()},
		# (the spike hangs point down: 25 px wide at the top, a point at the bottom)
		{"name": "Falling rock", "danger": true, "reach": _box(12.0, 16.0, 16.0, 13.0), "make": _rock,
			"strike": func(rock: FallingRock, _at: Vector2, _who: Wizard) -> void:
				rock._physics_process(0.0)},
		{"name": "Piranha", "reach": _box(14.0, 8.0, 9.0), "make": _fish,
			"strike": func(shoal: Piranhas, _at: Vector2, _who: Wizard) -> void:
				shoal._physics_process(0.0)},
	]


func test_each_effect_touches_what_its_picture_meets() -> void:
	await _asked(_rows())


## Shadow Step is the caster's own body carried along: what that sweeps over is what it strikes,
## level or slanting.
func test_shadow_step_strikes_all_the_body_passes_over() -> void:
	for aim: float in [0.0, -PI * 0.25]:
		var long := 200.0
		var from := _spot + Vector2(-100.0, -200.0)
		var way := Vector2.from_angle(aim)
		var side := way.orthogonal()  # (to the left of the way: up, for a step to the right)
		if side.y > 0.0:
			side = -side
		# how far the carried body reaches to the side of its middle's path: a capsule, 74 by 24
		var wide := (TALL * 0.5 - HALF_WIDE) * absf(side.y) + HALF_WIDE
		# (and one standing by it reaches as far the other way)
		for gap: float in [-INTO, INTO]:
			for over: float in [1.0, -1.0]:
				var caster := _wizard(Vector2.ZERO)
				caster.global_position = from
				var who := _wizard(Vector2.ZERO)
				who.global_position = from + way * long * 0.5 + side * over * (wide * 2.0 + gap)
				var had := who.stamina
				_lab.spawn_spell("Shadow Step", "step", caster.center(), aim, {"length": long}, caster)
				assert_eq(who.stamina < had, gap < 0.0, "aim %.2f, %s side, %d px %s" % [aim,
					"upper" if over > 0.0 else "lower", int(INTO), "into" if gap < 0.0 else "clear"])
				who.free()
				caster.free()
				await wait_physics_frames(1)


## A rolling sphere is met by the feet: a tap hop (about 22 px) no longer clears it, a full jump
## does.
func test_a_tap_hop_does_not_clear_the_sphere_and_a_full_jump_does() -> void:
	var top := FlamingSphere.RADIUS * 2.0
	var full := pow(Wizard.JUMP_VELOCITY, 2.0) / (2.0 * _lab.player.gravity)
	assert_gt(full, top, "a full jump is higher than the ball")
	for up: float in [22.0, full]:
		var ball := _sphere(_spot + Vector2(0.0, -FlamingSphere.RADIUS), null) as FlamingSphere
		var who := _wizard(Vector2(0.0, -up))
		var had := who.stamina
		ball._burn()
		assert_eq(who.stamina < had, up < top, "feet %d px up, ball %d px high" % [up, top])
		ball.free()
		who.free()
		await wait_physics_frames(1)


## Sparks fall a long way under their burst: whoever one comes down on there was warned of it.
func test_sparks_are_danger_as_far_as_they_fall() -> void:
	var burst := _spot + Vector2(0.0, -500.0)
	var sparks := _sparks(burst, null) as FireworkSparks
	sparks._sparks = [{"pos": burst, "vel": Vector2(0.0, 30.0), "age": 0.0, "cool": 0}]
	var delta := 1.0 / Engine.physics_ticks_per_second
	var lowest := burst
	while not sparks._sparks.is_empty():
		lowest = sparks._sparks[0]["pos"]
		sparks._fly(delta)
	var who := _wizard(Vector2.ZERO)
	who.global_position = lowest + Vector2(0.0, TALL + FireworkSparks.HOT - INTO)
	for up: float in ASKED:
		assert_true(sparks.danger_at(who.global_position + Vector2(0.0, -up)),
			"a head under a spark %d px below the burst" % (lowest.y - burst.y))
	who.free()
	sparks.free()


## The Lodestone's circle meets its thrower well above their middle: until it has left their hitbox
## it is not clear of them, however far from the middle it is.
func test_the_lodestone_is_not_clear_while_it_meets_its_thrower() -> void:
	var caster := _wizard(Vector2(0.0, -300.0))
	for off: float in [-42.0, -48.0]:  # (over the head, the top of which is 37 px up)
		var stone := Lodestone.new()
		stone.caster = caster
		stone.setup("Lodestone", caster.center(), 0.0)
		_still(stone)
		stone.position = caster.center() + Vector2(0.0, off)
		stone._v = Vector2.ZERO
		stone._age = 1.0
		stone._act(0.0)
		assert_eq(stone.can_hit(caster), off < -44.0, "%d px from the middle" % -off)
		stone.free()
	caster.free()


## The jet's stream is met where it is drawn: some 24 px wide half way along, not the 40 px and more
## its drops' circles had.
func test_the_water_jets_stream_is_as_wide_as_it_is_drawn() -> void:
	var mouth := _spot + Vector2(-100.0, -400.0)
	for under: float in [8.0, 20.0]:  # (the head, under the path half way along)
		var jet := WaterJet.new()
		jet.dice = _lab.state.dice.branch()
		jet.caster = _lab.player
		_still(jet)
		jet._mouth = mouth
		jet._drops = [{"pos": mouth + Vector2(200.0, 0.0), "vel": Vector2.ZERO, "age": 0.0,
			"life": 1.0, "size": 1.0, "stopped": false}]
		var who := _wizard(Vector2.ZERO)
		who.global_position = mouth + Vector2(100.0, TALL + under)
		jet._lay_stream()
		jet._work()
		assert_eq(who.shove != Vector2.ZERO, under < 12.0, "head %d px under its path" % under)
		assert_eq(jet.wets(mouth + Vector2(100.0, under)), under < 12.0)
		who.free()
		jet.free()


## A rock falling from a roof has its hitbox as a part of itself: the jet turns it.
func test_the_jet_turns_a_falling_rock() -> void:
	var rock := _rock(_spot + Vector2(0.0, -400.0), null) as FallingRock
	var jet := WaterJet.new()
	jet.dice = _lab.state.dice.branch()
	jet.caster = _lab.player
	_still(jet)
	jet._mouth = rock.global_position
	jet._drops = [{"pos": rock.global_position, "vel": Vector2.ZERO, "age": 0.0, "life": 1.0,
		"size": 1.0, "stopped": false}]
	jet._work()
	assert_ne(rock._side, 0.0)
	rock.free()
	jet.free()


## Melted ice is no danger where it no longer is.
func test_a_melted_icicle_is_danger_only_where_the_ice_is_left() -> void:
	var icicle := Icicle.new()
	icicle.polygon = PackedVector2Array([Vector2(-30, 0), Vector2(30, 0), Vector2(0, 200)])
	_still(icicle)
	var top := _spot + Vector2(0.0, -600.0)
	icicle.setup("Icicles", top, 0.0)
	var point := top + Vector2(0.0, 180.0)  # (a head there is 112 px under the ceiling)
	assert_true(icicle.danger_at(point))
	for slice in 3:
		icicle._melt_slice()
	assert_false(icicle.danger_at(point), "melted to a quarter, 50 px long")
	assert_true(icicle.danger_at(top + Vector2(0.0, 80.0)), "a head 16 px under the ceiling")
	icicle.free()


## A shot is seen to be as thick as its own shape.
func test_a_shot_says_how_thick_its_own_shape_is() -> void:
	var stone := _lodestone(_spot + Vector2(0.0, -400.0), null) as Lodestone
	assert_eq(stone.half_thick(), 7.0)
	stone.free()


## Whoever the stream pushes it soaks too: across the head, the legs or the side.
func test_the_water_jet_soaks_whoever_it_pushes() -> void:
	var mouth := _spot + Vector2(-100.0, -400.0)
	for feet: Vector2 in [Vector2(100.0, TALL + 6.0), Vector2(100.0, -2.0),
			Vector2(100.0, 40.0)]:
		var jet := WaterJet.new()
		jet.dice = _lab.state.dice.branch()
		jet.caster = _lab.player
		_still(jet)
		jet._mouth = mouth
		jet._drops = [{"pos": mouth + Vector2(200.0, 0.0), "vel": Vector2.ZERO, "age": 0.0,
			"life": 1.0, "size": 1.0, "stopped": false}]
		var who := _wizard(Vector2.ZERO)
		who.global_position = mouth + feet
		jet._lay_stream()
		jet._work()
		assert_ne(who.shove, Vector2.ZERO, "pushed, feet %s" % feet)
		assert_true(who.is_wet(), "soaked, feet %s" % feet)
		who.free()
		jet.free()


## The stream that has faded from sight pushes and wets nobody.
func test_a_faded_stream_is_gone() -> void:
	var mouth := _spot + Vector2(-100.0, -400.0)
	for since: float in [0.2, 0.4]:
		var jet := WaterJet.new()
		jet.dice = _lab.state.dice.branch()
		jet.caster = _lab.player
		_still(jet)
		jet._mouth = mouth
		jet._drops = [{"pos": mouth + Vector2(200.0, 0.0), "vel": Vector2.ZERO, "age": 0.0,
			"life": 1.0, "size": 1.0, "stopped": false}]
		jet._age = 2.0
		jet._ended = 2.0 - since
		jet._lay_stream()
		assert_eq(jet.wets(mouth + Vector2(100.0, 3.0)), since < 0.35, "%.1f s after" % since)
		jet.free()
