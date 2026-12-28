extends GutTest

## Going into lava burns at once, whenever it happens, and staying in burns each half second after
## (#422). A pool that burned on a clock of its own let a quick dip between two ticks go free.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")
const AWAY := Vector2(-5000.0, 0.0)
const STAY_TICKS := 180  # three seconds: enough for six burns at half a second each

var _lab: Lab
var _me: Wizard
var _lava: Pond
var _spot: Vector2
var _burns: Array[int] = []


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	_lab.player.set_physics_process(false)  # (or it falls out of the room, and the room starts over)
	_lab.player.global_position = Vector2(-9000.0, -9000.0)
	_spot = TestStage.floor_spot(_lab, -10)
	_me = WIZARD_SCENE.instantiate()
	_me.human = false
	_lab.add_child(_me)
	_me.global_position = _spot
	_me.max_stamina = 1000.0
	_me.stamina = 1000.0
	_burns = []
	_lava = Pond.new()
	_lava.lava = true
	_lava.width = 200.0
	_lab.add_child(_lava)
	_take_out()
	await wait_physics_frames(5)


func after_each() -> void:
	_me.queue_free()
	_lava.queue_free()
	for node: Node in _lab.get_tree().get_nodes_in_group("mobs"):
		node.queue_free()
	await wait_physics_frames(3)


## The pool is moved to the body and away again: its surface a little above the body's feet.
func _put_in() -> void:
	_lava.global_position = _spot + Vector2(-100.0, -20.0)


func _take_out() -> void:
	_lava.global_position = _spot + AWAY


func _note(amount: int) -> void:
	if amount == Pond.LAVA_DAMAGE:
		_burns.append(amount)


## Dips of a tenth of a second, at every part of the half second a pool's clock could be at.
func test_every_quick_dip_burns() -> void:
	_me.damaged.connect(_note)
	var missed := 0
	for dip in 5:
		var before := _burns.size()
		_put_in()
		await wait_physics_frames(6)
		_take_out()
		await wait_physics_frames(37)  # (longer than a half second, and out of step with it)
		if _burns.size() != before + 1:
			missed += 1
	assert_eq(missed, 0, "dips that did not burn once")


func test_a_dip_straight_after_another_blow_burns() -> void:
	_me.damaged.connect(_note)
	_me.take_damage(1)
	_put_in()
	await wait_physics_frames(4)
	assert_eq(_burns.size(), 1)


func test_coming_up_and_going_back_under_at_once_burns_no_faster() -> void:
	_me.damaged.connect(_note)
	var began := Engine.get_physics_frames()
	for _k in 30:
		_put_in()
		await wait_physics_frames(3)
		_take_out()
		await wait_physics_frames(3)
	# (GUT's waits take a tick or so more than asked, so the ticks that went by are counted)
	var halves := ceili((Engine.get_physics_frames() - began) / 31.0)
	gut.p("%d burns in %d half seconds of bobbing" % [_burns.size(), halves])
	assert_between(_burns.size(), halves - 2, halves, "no more than one each half second")


func test_ten_seconds_in_it_take_a_wizard_twenty_burns() -> void:
	_me.damaged.connect(_note)
	var began := Engine.get_physics_frames()
	_put_in()
	await wait_physics_frames(STAY_TICKS)
	var halves := ceili((Engine.get_physics_frames() - began) / 31.0)
	gut.p("wizard: %d burns of %d in %d half seconds" % [_burns.size(), Pond.LAVA_DAMAGE, halves])
	assert_between(_burns.size(), halves - 1, halves)


func test_a_creature_burns_as_a_wizard_does() -> void:
	_me.global_position = _spot + AWAY * 2.0
	_me.set_physics_process(false)
	var mob: Mob = Arena.MOB_SCENE.instantiate()
	mob.kind = "basic"
	mob.position = _spot
	_lab.add_child(mob)
	await wait_physics_frames(90)
	mob.hp = 10000
	mob.set_physics_process(false)
	mob.hurt.connect(func(amount: int) -> void: _burns.append(amount))
	var missed := 0
	for dip in 5:
		var before := _burns.size()
		_put_in()
		await wait_physics_frames(6)
		_take_out()
		await wait_physics_frames(37)
		if _burns.size() != before + 1:
			missed += 1
	assert_eq(missed, 0, "dips that did not burn once")
	_burns.clear()
	var began := Engine.get_physics_frames()
	_put_in()
	await wait_physics_frames(STAY_TICKS)
	var halves := ceili((Engine.get_physics_frames() - began) / 31.0)
	gut.p("creature: %d burns in %d half seconds, %s the first" % [_burns.size(), halves,
		_burns.slice(0, 1)])
	assert_between(_burns.size(), halves - 1, halves)


## Burning ground and poison gas harmed on a clock of their own too.
func test_every_quick_dip_in_burning_ground_and_in_gas_costs() -> void:
	var embers := Hazard.place(_lab, _spot + AWAY, 80.0, 1000.0)
	var gas := GasBank.new()
	gas.floors = PackedInt32Array([1, 1, 1])
	gas.tops = PackedInt32Array([-2, -2, -2])
	_lab.add_child(gas)
	await wait_physics_frames(3)
	var rest := gas.global_position + AWAY
	gas.global_position = rest
	_me.damaged.connect(func(amount: int) -> void: _burns.append(amount))
	for pair: Array in [[embers, _spot, Hazard.FIRE_DAMAGE], [gas, _spot, GasBank.DAMAGE]]:
		var thing: Node2D = pair[0]
		if thing == gas:
			_me.coat.soak(60.0)  # (still alight from the embers, it would set the gas off)
			await wait_physics_frames(2)
		var away := thing.global_position
		var missed := 0
		for dip in 5:
			var before := _burns.count(pair[2])
			thing.global_position = pair[1]
			await wait_physics_frames(6)
			thing.global_position = away
			await wait_physics_frames(37)
			if _burns.count(pair[2]) != before + 1:
				missed += 1
		assert_eq(missed, 0, "dips that did not cost once: " + str(thing.get_class()))
	embers.queue_free()
	gas.queue_free()


## The flame a lake swells up in, and what lies past a closing wall, harmed on their own clocks too.
func test_every_quick_dip_in_the_swelling_flame_and_past_a_closing_wall_costs() -> void:
	var surge := LavaSurge.new()
	surge.width = 200.0
	surge.seconds = LavaSurge.BUBBLING + LavaSurge.SWELL * 0.5  # (the flame stands, and stays so)
	surge.global_position = _spot + AWAY
	_lab.add_child(surge)
	var walls := ClosingWalls.new()
	walls.state = _lab.state
	_lab.add_child(walls)
	walls.set("_age", 100000.0)  # (closed in as far as they come)
	assert_gt(walls.closed(), 0.0, "the walls have closed in")
	_me.set_physics_process(false)  # (or the room's own side puts it back inside)
	_me.damaged.connect(func(amount: int) -> void: _burns.append(amount))
	var past := Vector2(walls.safe_left() - 40.0, _spot.y)
	# (closed in this far they are past the usual spot, so it stands inside them between dips, and the
	# flame is brought to it there)
	_spot = Vector2(200.0, _spot.y)  # (inside the walls, and clear of the room's own lava pit)
	_me.global_position = _spot
	var dips: Array[Array] = [
		["the flame", Pond.LAVA_DAMAGE,
			func() -> void: surge.global_position = _spot + Vector2(-100.0, 0.0),
			func() -> void: surge.global_position = _spot + AWAY],
		["the wall", ClosingWalls.DAMAGE,
			func() -> void: _me.global_position = past,
			func() -> void: _me.global_position = _spot],
	]
	for dip: Array in dips:
		var missed := 0
		for k in 5:
			var before := _burns.count(dip[1])
			dip[2].call()
			await wait_physics_frames(6)
			dip[3].call()
			await wait_physics_frames(37)
			if _burns.count(dip[1]) != before + 1:
				missed += 1
		assert_eq(missed, 0, "dips that did not cost once: " + dip[0])
	surge.queue_free()
	walls.queue_free()


func test_the_ai_is_told_what_getting_into_lava_and_gas_costs() -> void:
	var gas := GasBank.new()
	gas.floors = PackedInt32Array([1, 1, 1])
	gas.tops = PackedInt32Array([-2, -2, -2])
	_lab.add_child(gas)
	_put_in()
	await wait_physics_frames(3)
	var in_gas: Dictionary = gas.peril_at(gas.peril_box().get_center())
	assert_eq(in_gas.get("after", 0.0), float(GasBank.DAMAGE), "gas: the first breath")
	var in_lava: Dictionary = _lava.peril_at(_spot)
	assert_eq(in_lava.get("after", 0.0), Pond.LAVA_DAMAGE
		+ Substances.BURN_SECONDS / Substances.BURN_GAP * Substances.BURN_DAMAGE,
		"lava: the first burn and the fire it sets")
	gas.queue_free()
