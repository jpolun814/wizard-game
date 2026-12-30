extends CreatureStage

## A spell that strikes every half second lands every one of its blows: the safety after a hit (half
## a second too) is over in time for the next, whichever of the two is ticked first in a frame.

const TICK := 1.0 / 60.0
const TICKS := 240  # four seconds

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	for node: Node in _lab.get_children():
		if node is Icicle or node is Stalagmite or node is Hazard:
			node.free()
	await super()


func _add(node: Node) -> Node:
	_lab.add_child(node)
	node.set_physics_process(false)
	_made.append(node)
	return node


func _victim(at: Vector2) -> Wizard:
	var wizard := _wizard(Vector2.ZERO)
	wizard.global_position = at
	wizard.set_collision_layer_value(3, true)
	_made.append(wizard)
	return wizard


## What a spell takes from a wizard held where they are for four seconds, and in how many blows.
## With `safety` off, every trace of the pause after a hit is wiped before each tick, as for a
## creature, which has none. Each tick is one of the engine's, by which the blows are counted.
func _taken(spell: Node, wizard: Wizard, spell_first: bool, safety: bool) -> Array:
	wizard.max_stamina = Wizard.MAX_STAMINA
	wizard.grace = 0
	wizard.source_grace.clear()
	var at := wizard.global_position
	var blows: Array[int] = []
	var note := func(amount: int) -> void: blows.append(amount)
	wizard.damaged.connect(note)
	for k in TICKS:
		await get_tree().physics_frame
		if not safety:
			wizard.grace = 0
			wizard.source_grace.clear()
		if spell_first:
			spell.call(&"_physics_process", TICK)
		wizard.burning_time = 0.0  # (a burn a flame has set bites on a beat of its own)
		_clear_wounds(wizard)  # (as does a wound's bleed)
		WizardBody.tick_timers(wizard, TICK)
		if not spell_first:
			spell.call(&"_physics_process", TICK)
			_clear_wounds(wizard)
		wizard.global_position = at
	wizard.damaged.disconnect(note)
	return [Wizard.MAX_STAMINA - wizard.max_stamina, blows.size()]


func _clear_wounds(wizard: Wizard) -> void:
	var wound := Hemorrhage.on(get_tree(), wizard)
	while wound != null:
		wound.free()
		wound = Hemorrhage.on(get_tree(), wizard)


func _spike(spell: String, under: Vector2) -> Node:
	var tip := under + Vector2(0.0, -90.0 if spell == "Stalagmite" else -80.0)
	var foot := 90.0 if spell == "Stalagmite" else -80.0
	var before := _lab.get_children()
	_lab.spawn_spell(spell, "shape", under, 0.0,
		{"shapes": [[tip + Vector2(-30.0, foot), tip, tip + Vector2(30.0, foot)]]}, _lab.player)
	for node: Node in _lab.get_children():
		if (node is Stalagmite or node is Icicle) and not before.has(node):
			node.set_physics_process(false)
			(node as Node2D).scale = Vector2.ONE
			_made.append(node)
			return node
	return null


## A spell and the wizard it holds: built anew for each count, so no clock is left over.
func _setting(spell: String) -> Array:
	var made: Array = []
	match spell:
		"Bat Swarm":
			var wizard := _victim(_spot)
			var swarm := BatSwarm.new()
			swarm.position = wizard.center()
			_add(swarm)
			swarm.set("_v", Vector2.ZERO)
			swarm.set("_clear", true)
			made = [swarm, wizard]
		"Firewall":
			var wizard := _victim(_spot)
			var fire := Firewall.new()
			_add(fire)
			fire.setup("Firewall", _spot + Vector2(0.0, -10.0), 0.0)
			made = [fire, wizard]
		"Stalagmite":
			var wizard := _victim(_spot)
			var spike := _spike("Stalagmite", _spot)
			(spike as Node2D).global_position = wizard.global_position
			made = [spike, wizard]
		"Icicles":
			var under := TestStage.floor_spot(_lab, TestStage.ceiling_center_col())
			var wizard := _victim(under)
			var spike := _spike("Icicles", under)
			(spike as Node2D).global_position = wizard.center() + Vector2(0.0, -20.0)
			made = [spike, wizard]
		"lava pond":
			var wizard := _victim(_spot + Vector2(0.0, -300.0))
			var pond := Pond.new()
			pond.lava = true
			pond.width = 400.0
			pond.depth = 100.0
			pond.position = _spot + Vector2(-200.0, -340.0)
			_add(pond)
			made = [pond, wizard]
		"lava surge":
			var wizard := _victim(_spot)
			var surge := LavaSurge.new()
			surge.width = 160.0
			surge.position = _spot + Vector2(-80.0, 0.0)
			surge.seconds = LavaSurge.BUBBLING + LavaSurge.SWELL * 0.5
			_add(surge)
			made = [surge, wizard]
	return made


## Each, and the blows of four seconds of it: one each half second (a Firewall's first second is
## its warning).
func test_every_half_second_blow_lands() -> void:
	var due := {"Bat Swarm": 8, "Firewall": 6, "Stalagmite": 8, "Icicles": 8, "lava pond": 8,
		"lava surge": 8}
	for spell: String in due:
		for spell_first: bool in [true, false]:
			var taken := []
			for safety: bool in [false, true]:
				var setting := _setting(spell)
				await wait_physics_frames(4)
				taken.append(await _taken(setting[0], setting[1], spell_first, safety))
				(setting[0] as Node).free()
				(setting[1] as Node).free()
			assert_eq(taken[0][1], due[spell], "%s: blows in four seconds" % spell)
			assert_eq(taken[1], taken[0], "%s, spell ticked first: %s" % [spell, spell_first])
