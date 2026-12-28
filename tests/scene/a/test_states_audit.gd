extends GutTest

## Spell data says which states a spell puts on people (`applies` on its page, `strikes.states` to
## the AI), and both have to be what its script really does. Each spell is cast in a lab of its own,
## with a wizard standing where it lands, and every state either wizard is in is noted.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")
const FRAMES := 180  # three seconds: enough for every spell except LONGER
# spells that take longer than that to give all they say: a freeze that builds, breath running out
const LONGER := {"Blizzard": 420, "Vacuum": 600}
const PLACES: Array[float] = [120.0, 40.0]
# the test's own doing (see TestStage.reset_wizard)
const RIG: Array[String] = ["unlimited"]
# a law of the body puts these on with the other: a daze slows, and mud does (see the wizard)
const CARRIES := {"dazed": "slowed", "mired": "slowed"}
# a throw of the dice picks one of the two, and what a panicking wizard casts is their own spell
const CHANCE := {"Fight or Flight": ["confused", "fleeing", "burning"]}


func test_the_data_names_the_states_each_spell_gives() -> void:
	var problems: Array[String] = []
	for spell_name: String in SpellSweep.sorted_spells():
		var data: Spell = SpellData.spells[spell_name]
		var said := {}
		for state: String in data.applies:
			said[state] = true
		for state: String in data.strikes.get("states", {}):
			said[state] = true
		var seen := {}
		for place: float in PLACES:
			await _try(spell_name, place, seen)
			if seen.has_all(said.keys()):
				break
		var excused: Array = CHANCE.get(spell_name, []).duplicate()
		for state: String in CARRIES:
			if said.has(state):
				excused.append(CARRIES[state])
		for state: String in seen:
			if not said.has(state) and not state in excused:
				problems.append("%s: gives '%s', which its data does not say" % [spell_name, state])
		for state: String in said:
			if not seen.has(state) and not state in excused:
				problems.append("%s: says '%s', which it was not seen to give" % [spell_name, state])
	assert_eq(problems.size(), 0, "\n".join(problems))


## A lab each time, so that nothing one spell left behind is laid to the next, with no fire of its
## own to set anyone alight.
func _try(spell_name: String, place: float, seen: Dictionary) -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	for node: Node in get_tree().get_nodes_in_group("fires"):
		node.free()
	var spell: Spell = SpellData.spells[spell_name]
	var spot := TestStage.floor_spot(lab, -20)
	var caster := lab.player
	TestStage.reset_wizard(caster, spot)
	var victim: Wizard = WIZARD_SCENE.instantiate()
	victim.human = false
	victim.position = spot + Vector2(place, 0.0)
	lab.add_child(victim)
	lab.casting.by(spell_name, spell.targeting, SpellSweep.origin_for(spell, spot), 0.0,
		SpellSweep.info_for(spell_name, caster, spot), caster)
	for frame: int in LONGER.get(spell_name, FRAMES):
		await get_tree().physics_frame
		for wizard: Wizard in [caster, victim]:
			if not is_instance_valid(wizard):
				continue
			for state: String in wizard.bubbles.states():
				# (the lab's pond slows whoever wades in it, which is no spell's doing)
				if not state in RIG and not (state == "slowed" and _wading(wizard)):
					seen[state] = true
	TestStage.close(lab)


func _wading(wizard: Wizard) -> bool:
	var pond := PondQueries.water_near(get_tree(), wizard.global_position)
	return pond != null and pond.holds(wizard)


## The AI prices a state by its row in the table: one with no row is worth nothing to it.
func test_every_state_the_ai_is_told_of_is_in_the_table() -> void:
	var missing: Array[String] = []
	for spell_name: String in SpellSweep.sorted_spells():
		for state: String in SpellData.spells[spell_name].strikes.get("states", {}):
			if not BodyStates.TABLE.has(state):
				missing.append("%s: %s" % [spell_name, state])
	assert_eq(missing.size(), 0, ", ".join(missing))
