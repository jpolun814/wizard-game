extends CreatureStage

## One cast is one source of harm: it cannot strike the same wizard again for a moment, and another
## spell can.

var _victim: Wizard
var _made: Array[Node] = []


func before_each() -> void:
	super()
	_victim = _wizard(Vector2.ZERO)
	_victim.set_collision_layer_value(3, true)


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	for node: Node in _lab.get_children():
		if (node is Hailstorm or node is HailStone or node is Icicle or node is Stalagmite
				or node is Eagle):
			node.free()
	_victim.free()
	await super()


func _add(node: Node) -> Node:
	_lab.add_child(node)
	node.set_physics_process(false)
	_made.append(node)
	return node


## What the last thing done took from the wizard.
func _lost_to(blow: Callable) -> float:
	var before := _victim.max_stamina
	blow.call()
	return before - _victim.max_stamina


func _bats() -> Callable:
	var swarm := BatSwarm.new()
	swarm.position = _victim.center()
	_add(swarm)
	swarm.set("_clear", true)
	return func() -> void:
		swarm._bitten.clear()
		swarm._gnaw()


func _octopus() -> Callable:
	var octopus := Octopus.new()
	_add(octopus)
	octopus.global_position = _victim.center()
	return func() -> void:
		octopus._ready_at.clear()
		for arm: Dictionary in octopus._arms:
			arm["used"] = false
		octopus._lash_bodies()


func _thorn_whip() -> Callable:
	var whip := ThornWhip.new()
	_add(whip)
	whip.setup("Thorn Whip", _victim.center() + Vector2(-200.0, 0.0), -PI * 0.5)
	return func() -> void:
		whip._held = _victim
		whip._bitten = false
		whip._age = ThornWhip.LASH
		whip._act(0.0)


func _eagle() -> Callable:
	var eagle: Eagle = load(Eagle.SCENE).instantiate()
	eagle.rider = _victim
	_add(eagle)
	return func() -> void:
		_victim.remove_meta(&"eagle")
		eagle._snatch()


## The stones of one storm, each to be dropped on the wizard in turn.
func _hail() -> Callable:
	var over := _spot + Vector2(0.0, -600.0)
	_lab.spawn_spell("Hailstorm", "shape", over, 0.0,
		{"line": PackedVector2Array([over + Vector2(600.0, 0.0), over + Vector2(700.0, 0.0)])},
		_lab.player)
	var storm: Hailstorm = _lab.get_children().filter(
		func(node: Node) -> bool: return node is Hailstorm and not node.has_meta(&"used"))[0]
	storm.set_meta(&"used", true)
	for k in 8:
		storm._act(Hailstorm.EVERY)
	storm.set_physics_process(false)
	var stones := get_tree().get_nodes_in_group("shots").filter(
		func(shot: Node) -> bool: return shot is HailStone and not shot.has_meta(&"used"))
	for stone: HailStone in stones:
		stone.set_meta(&"used", true)
		stone.set_physics_process(false)
	return func() -> void: (stones.pop_back() as HailStone)._on_hit(_victim)


## Two spikes of one cast, brought to where the wizard stands: each blow is the next one's turn.
## `under` is a spot with what they grow from: ground below it, or for icicles a ceiling over it.
func _spikes(spell: String, under: Vector2) -> Callable:
	var tris := []
	for x: float in [-60.0, 60.0]:
		var tip := under + Vector2(x, -90.0 if spell == "Stalagmite" else -80.0)
		var foot := 90.0 if spell == "Stalagmite" else -80.0
		tris.append([tip + Vector2(-30.0, foot), tip, tip + Vector2(30.0, foot)])
	var before := _lab.get_children()
	_lab.spawn_spell(spell, "shape", under, 0.0, {"shapes": tris}, _lab.player)
	var spikes := _lab.get_children().filter(func(node: Node) -> bool:
		return (node is Stalagmite or node is Icicle) and not before.has(node))
	assert_eq(spikes.size(), 2, spell)
	for spike: SpellEffect in spikes:
		spike.set_physics_process(false)
		spike.scale = Vector2.ONE
		spike.global_position = (_victim.global_position if spell == "Stalagmite"
				else _victim.center() + Vector2(0.0, -20.0))
	var turn := [0]
	return func() -> void:
		turn[0] += 1
		(spikes[turn[0] % spikes.size()] as SpellEffect)._damage_overlapping(6.0)


func _shadow_step() -> Callable:
	var stepper := _wizard(Vector2.ZERO)
	_made.append(stepper)
	return func() -> void:
		stepper.global_position = _spot + Vector2(-80.0, 0.0)
		_lab.spawn_spell("Shadow Step", "step", stepper.center(), 0.0, {"length": 200.0}, stepper)


func test_each_cast_has_a_safety_of_its_own() -> void:
	var blows := {"Bat Swarm": _bats(), "Octopus": _octopus(), "Thorn Whip": _thorn_whip(),
		"Eagle": _eagle(), "Hailstorm": _hail(), "Stalagmite": _spikes("Stalagmite", _spot),
		"Shadow Step": _shadow_step()}
	var other_storm := _hail()
	await wait_physics_frames(4)
	for first: String in blows:
		for second: String in blows:
			if first == second:
				continue
			_clear()
			assert_gt(_lost_to(blows[first]), 0.0, "%s lands" % first)
			assert_gt(_lost_to(blows[second]), 0.0, "%s lands after %s" % [second, first])
			if first != "Shadow Step":  # (each step is a cast of its own)
				assert_eq(_lost_to(blows[first]), 0.0, "%s not twice" % first)
			if first == "Hailstorm" or second == "Hailstorm":
				_refill(blows, "Hailstorm")
	_clear()
	_lost_to(blows["Hailstorm"])
	assert_gt(_lost_to(other_storm), 0.0, "another storm is another cast")


## Icicles need a ceiling, so they have their own stretch of the lab.
func test_icicles_of_one_cast_are_one_source() -> void:
	var under := TestStage.floor_spot(_lab, TestStage.ceiling_center_col())
	_victim.global_position = under
	var icicles := _spikes("Icicles", under)
	var bats := _bats()
	await wait_physics_frames(4)
	_clear()
	assert_gt(_lost_to(icicles), 0.0, "lands")
	assert_eq(_lost_to(icicles), 0.0, "the other spike of the cast does not")
	assert_gt(_lost_to(bats), 0.0, "another spell does")


## A storm has only so many stones: a fresh one for the next pair.
func _refill(blows: Dictionary, spell: String) -> void:
	blows[spell] = _hail()


func _clear() -> void:
	_victim.max_stamina = Wizard.MAX_STAMINA
	_victim.grace = 0.0
	_victim.source_grace.clear()


## A touch of the snail is its own blow: a skeleton's a moment before does not hold it off.
func test_the_snail_is_not_held_off_by_another_blow() -> void:
	var snail := InvincibleSnail.conjure(_lab, _victim.center(), _victim, null, "SnailSource", true)
	snail.set_physics_process(false)
	_made.append(snail)
	_victim.take_damage(1)
	snail._physics_process(1.0 / 60.0)
	assert_true(_victim.dead)
