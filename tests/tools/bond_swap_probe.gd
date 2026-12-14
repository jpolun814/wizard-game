extends Node
## Tool, not a test: the swap-loop check (issue #27). A wizard holding an Earth familiar, and one holding a Blood
## familiar, both know spells of both schools. Prints the brain's bond value for the other school from each side. If a
## swap were a plain trade, value(Blood | has Earth) and value(Earth | has Blood) would be exact negatives of each other
## only if the gain and the loss cancel; both positive means the brain keeps swapping.
## Run: godot --path . --audio-driver Dummy res://tests/tools/bond_swap_probe.tscn

func wizard_knows(w: Wizard, name: String) -> bool:
	return w.ledger.knows(name)

func _ready() -> void:
	Net.dedicated = true
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 240)  # the brain works out what each school is worth a second at a time
	var world := host.current as World
	var brain_wizard := world.get_node("Rival1") as Wizard
	var known := []
	for name: String in SpellData.spells:
		if SpellData.spells[name].school == "Water" and not SpellData.spells[name].strikes.is_empty() and known.size() < 3:
			known.append(name)
	print("PROBE water spells " + str(known))
	brain_wizard.ledger = Ledger.of(known)
	brain_wizard.ledger.set_familiar("")
	print("PROBE water none: bond Water %.4f future Water %.4f current Water %.4f" % [brain_wizard.brain.goals._bond_value("Water"), brain_wizard.brain.goals._future_worth("Water"), brain_wizard.brain.goals._level_gain_of(brain_wizard.brain.goals._known_of("Water"), 2)])
	brain_wizard.ledger.set_familiar("Earth")
	var goals: BrainGoals = brain_wizard.brain.goals
	for name in ["Earthquake", "Golem", "Mudslide", "Hailstorm", "Blizzard", "Frost Bridge"]:
		print("PROBE self %s spell_value %.4f cost %.4f seen %s" % [name, brain_wizard.brain.self_model.spell_value(name), brain_wizard.brain.hands.cost_of(name), str(goals._cast_worth.get(name, []))])
	for name in ["Blizzard", "Geyser", "Frostbolt"]:
		print("PROBE level %s 1->4 worth %.4f (spell %.4f at 1, %.4f at 4)" % [name, goals._spell_worth(name, 4) - goals._spell_worth(name, 1), goals._spell_worth(name, 1), goals._spell_worth(name, 4)])
	var pool: Array = goals._usable_pages()
	print("PROBE school_value Water %.4f  Earth %.4f" % [goals.school_value("Water"), goals.school_value("Earth")])
	var w_own: Array = []
	var w_rest: Array = []
	for name in pool:
		if PagePickup.schools_of(name, []).has("Water"):
			w_own.append(name)
		else:
			w_rest.append(name)
	for name in w_own:
		print("PROBE water page %s held %s worth %.4f" % [name, str(wizard_knows(brain_wizard, name)), goals._page_worth(name)])
	print("PROBE pool %d water %d rest %d" % [pool.size(), w_own.size(), w_rest.size()])
	print("PROBE mean all (no lean) %.4f" % goals._mean_worth(pool, false))
	print("PROBE mean water pages with levels %.4f  without %.4f" % [goals._mean_worth(w_own, true), goals._mean_worth(w_own, false)])
	print("PROBE mean rest %.4f" % goals._mean_worth(w_rest, false))
	print("PROBE future_pages %.4f" % BrainPriors.num("future_pages"))
	for name in ["Blizzard", "Frostbolt", "Geyser"]:
		print("PROBE known %s page worth %.4f" % [name, goals._page_worth(name)])
	print("PROBE future none %.4f earth %.4f blood %.4f" % [goals._future_worth(""), goals._future_worth("Earth"), goals._future_worth("Blood")])
	print("PROBE current gain Blood %.4f" % goals._level_gain_of(goals._known_of("Blood"), 2))
	print("PROBE has Earth: value(Blood) %.4f   value(Earth) %.4f" % [goals._bond_value("Blood"), goals._bond_value("Earth")])
	brain_wizard.ledger.set_familiar("Blood")
	print("PROBE has Blood: value(Earth) %.4f   value(Blood) %.4f" % [goals._bond_value("Earth"), goals._bond_value("Blood")])
	Net.dedicated = false
	get_tree().quit()
