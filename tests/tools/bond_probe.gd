extends Node
## Tool, not a test: prints the Water brain's bond value for Water (and the Fire one) in the jungle of brain_bond_test,
## once with Rival2 far off and once with Rival2 220 px from the Water brain. The point: does a rival in view move the
## bond value? (The advisor's check on issue #1, 2026-12-14.) Run:
##   godot --path . --audio-driver Dummy res://tests/tools/bond_probe.tscn

func _ready() -> void:
	Net.dedicated = true
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 2)
	var world := host.current as World
	var rival := world.get_node("Rival1") as Wizard
	var foe := world.get_node("Rival2") as Wizard
	rival.ledger = Ledger.of(["Frostbolt", "Blizzard", "Geyser"])
	var far := foe.global_position
	print("PROBE far: bond_water %.4f bond_fire %.4f" % [rival.brain.goals._bond_value("Water"), rival.brain.goals._bond_value("Fire")])
	foe.global_position = Vector2(rival.global_position.x + 220.0, rival.global_position.y)
	await SuiteRoom.frames(self, 2)
	print("PROBE near: bond_water %.4f bond_fire %.4f" % [rival.brain.goals._bond_value("Water"), rival.brain.goals._bond_value("Fire")])
	foe.global_position = far
	Net.dedicated = false
	get_tree().quit()
