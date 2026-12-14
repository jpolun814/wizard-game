extends Node
## Tool, not a test: the swap-loop check (issue #27). A wizard holding an Earth familiar, and one holding a Blood
## familiar, both know spells of both schools. Prints the brain's bond value for the other school from each side. If a
## swap were a plain trade, value(Blood | has Earth) and value(Earth | has Blood) would be exact negatives of each other
## only if the gain and the loss cancel; both positive means the brain keeps swapping.
## Run: godot --path . --audio-driver Dummy res://tests/tools/bond_swap_probe.tscn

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
	var brain_wizard := world.get_node("Rival1") as Wizard
	var known := ["Earthquake", "Golem", "Mudslide", "Adrenaline", "Crimson Veil", "Faint"]
	brain_wizard.ledger = Ledger.of(known)
	brain_wizard.ledger.set_familiar("Earth")
	var goals: BrainGoals = brain_wizard.brain.goals
	print("PROBE has Earth: value(Blood) %.4f   value(Earth) %.4f" % [goals._bond_value("Blood"), goals._bond_value("Earth")])
	brain_wizard.ledger.set_familiar("Blood")
	print("PROBE has Blood: value(Earth) %.4f   value(Blood) %.4f" % [goals._bond_value("Earth"), goals._bond_value("Blood")])
	Net.dedicated = false
	get_tree().quit()
