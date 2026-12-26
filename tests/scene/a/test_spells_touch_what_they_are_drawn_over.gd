extends CreatureStage

## A blow lands where the picture of the thing meets the body's hitbox, and nowhere else (#366).
## One row for each effect: how far its picture reaches from a middle, how it is put there, and how
## it strikes. A wizard is stood with its head, its feet and its side 2 px into the picture, where
## the blow lands, and 2 px clear of it, where it does not. A new effect is a new row.

const INTO := 2.0
# the wizard's hitbox, as scenes/wizard_hitbox.tscn has it
const HALF_WIDE := 12.0
const TALL := 74.0
# the heights above the feet that the AI asks a danger at (BrainThreat.hazard_at, lava_beyond)
const ASKED := [10.0, 6.0]
# from a falling picture's middle to the piranhas' pool round it
const POOL := Vector2(300.0, 200.0)


## Sends a row's effect to a middle and lets it strike `who`; true when the blow landed.
## `reach` is the picture's: left, right, up and down from the middle.
func _struck(row: Dictionary, middle: Vector2, who: Wizard) -> bool:
	var effect: Variant = (row["make"] as Callable).call(middle, who)
	var lost := who.max_stamina + who.stamina
	(row["strike"] as Callable).call(effect, middle, who)
	var landed: bool = (who.dead or who.max_stamina + who.stamina < lost
		or (row.get("pushes", false) and who.shove != Vector2.ZERO))
	if landed and row.get("danger", false):
		# (what would touch a standing wizard is danger to the AI, asked where it asks)
		for up: float in ASKED:
			assert_true(effect.danger_at(who.global_position + Vector2(0.0, -up)),
				"%s: danger %d px over the feet of one it touches, %s from its middle"
					% [row["name"], up, who.global_position - middle])
	if effect is Node and is_instance_valid(effect):
		(effect as Node).free()
	return landed


## Every row, at the head, the feet and the side.
func _ask(row: Dictionary) -> void:
	var middle := _spot + Vector2(0.0, -400.0)
	var reach: Rect2 = row["reach"]
	for gap: float in [-INTO, INTO]:
		# (the picture over the head, under the feet, and to either side of the body's middle)
		var feet := {
			"head": middle + Vector2(0.0, reach.end.y + TALL + gap),
			"feet": middle + Vector2(0.0, reach.position.y - gap),
			"right side": middle + Vector2(reach.end.x + HALF_WIDE + gap, TALL * 0.5),
			"left side": middle + Vector2(reach.position.x - HALF_WIDE - gap, TALL * 0.5),
		}
		for place: String in feet:
			if place in row.get("not", []):
				continue
			var who := _wizard(Vector2.ZERO)
			who.global_position = feet[place]
			assert_eq(_struck(row, middle, who), gap < 0.0, "%s: %s %d px %s" % [row["name"], place,
				int(INTO), "into the picture" if gap < 0.0 else "clear of it"])
			who.free()


func _asked(rows: Array[Dictionary]) -> void:
	for row in rows:
		_ask(row)
		await wait_physics_frames(1)


static func _box(half_wide: float, up: float, down := -1.0, right := -1.0) -> Rect2:
	var below := up if down < 0.0 else down
	var past := half_wide if right < 0.0 else right
	return Rect2(-half_wide, -up, half_wide + past, up + below)


## A node of a spell, in the world and standing still.
func _still(node: Node) -> Node:
	_lab.add_child(node)
	node.set_physics_process(false)
	return node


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


func _swarm(middle: Vector2, _who: Wizard) -> Node:
	var swarm := BatSwarm.new()
	swarm.position = middle
	return _still(swarm)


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
		# (the sprays are as round as the drop or puff is when it is let go)
		{"name": "Water Jet", "pushes": true, "reach": _box(14.0, 14.0),
			"make": func(at: Vector2, _who: Wizard) -> Node:
				return _spray(WaterJet.new(), "_drops", at),
			"strike": func(jet: WaterJet, _at: Vector2, _who: Wizard) -> void: jet._work()},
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
		{"name": "Bat Swarm", "danger": true, "reach": _box(46.0, 24.0), "make": _swarm,
			"strike": func(swarm: BatSwarm, _at: Vector2, _who: Wizard) -> void: swarm._gnaw()},
		{"name": "Immortal Snail", "danger": true, "reach": _box(11.0, 5.0, 8.0), "make": _snail,
			"strike": func(snail: InvincibleSnail, _at: Vector2, _who: Wizard) -> void:
				snail.flies = true
				snail.target = _lab.player  # (off far away: it creeps a little that way, and no more)
				snail._physics_process(0.0)},
		{"name": "Fireworks sparks", "danger": true, "reach": _box(4.5, 4.5), "make": _sparks,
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
