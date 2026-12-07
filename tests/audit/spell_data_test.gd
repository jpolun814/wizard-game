extends GdUnitTestSuite
## Layer: audit (a loop over every item of a kind, so an item added later is covered the day it is added).
## Here: every fast spell's data is complete. Rules, not numbers: nothing here pins a cost or a damage figure.
## A failing line names the spell and says what is missing.

const SCHOOLS := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood"]
const TARGETING := ["directional", "pointed", "raised", "positional", "shape", "cone", "angled"]


func _spells() -> Array:
	var all := []
	for spell_name: String in SpellData.spells:
		all.append(SpellData.spells[spell_name])
	return all


func test_there_are_spells() -> void:
	assert_int(SpellData.spells.size()).override_failure_message("SpellData.spells is empty").is_greater(0)


func test_every_spell_is_named_as_its_key_says() -> void:
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		assert_str(spell.spell_name) \
			.override_failure_message("the spell stored as '%s' calls itself '%s'" % [spell_name, spell.spell_name]) \
			.is_equal(spell_name)


func test_every_spell_has_a_school_with_buttons_and_a_name() -> void:
	for spell: Spell in _spells():
		assert_bool(spell.school in SCHOOLS) \
			.override_failure_message("%s: school '%s' is not one of %s" % [spell.spell_name, spell.school, SCHOOLS]) \
			.is_true()
		assert_bool(SpellData.SCHOOL_BUTTONS.has(spell.school) and SpellData.SCHOOL_NAMES.has(spell.school)) \
			.override_failure_message("%s: its school '%s' has no buttons or no player-facing name" % [spell.spell_name, spell.school]) \
			.is_true()


func test_every_spell_has_a_gesture_and_a_targeting_kind() -> void:
	for spell: Spell in _spells():
		assert_str(spell.gesture) \
			.override_failure_message("%s: no gesture" % spell.spell_name) \
			.is_not_empty()
		assert_bool(spell.targeting in TARGETING) \
			.override_failure_message("%s: targeting '%s' is not one of %s" % [spell.spell_name, spell.targeting, TARGETING]) \
			.is_true()


func test_every_spell_costs_something() -> void:
	for spell: Spell in _spells():
		assert_float(spell.cost) \
			.override_failure_message("%s: its cost is %s, not above zero" % [spell.spell_name, spell.cost]) \
			.is_greater(0.0)


func test_every_spell_says_what_it_does() -> void:
	for spell: Spell in _spells():
		assert_str(spell.effect.strip_edges()) \
			.override_failure_message("%s: the book has no description for it" % spell.spell_name) \
			.is_not_empty()


func test_every_spells_effect_script_loads() -> void:
	for spell: Spell in _spells():
		if spell.effect_path == "":
			continue  # (a spell made by a recipe in scripts/spells/, not by one script)
		assert_bool(ResourceLoader.exists(spell.effect_path)) \
			.override_failure_message("%s: its effect script '%s' does not exist" % [spell.spell_name, spell.effect_path]) \
			.is_true()
		var script := load(spell.effect_path)
		assert_bool(script is GDScript and (script as GDScript).can_instantiate()) \
			.override_failure_message("%s: its effect script '%s' does not load as a script that can be made" % [spell.spell_name, spell.effect_path]) \
			.is_true()
