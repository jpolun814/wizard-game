extends GutTest


func test_all_spells_have_valid_metadata_and_unique_gestures() -> void:
	assert_gt(SpellData.spells.size(), 50, "Expected full spell roster")
	var problems: Array[String] = []
	var seen_bindings := {}
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		_check_spell_fields(spell_name, spell, problems)
		var bind_key := "%d:%s" % [spell.buttons, spell.gesture]
		if seen_bindings.has(bind_key):
			problems.append("%s duplicates (%s) of %s" % [
				spell_name, bind_key, seen_bindings[bind_key]
			])
		else:
			seen_bindings[bind_key] = spell_name
	assert_eq(problems.size(), 0, "Spell audit failed:\n%s" % "\n".join(problems))


func test_all_spell_effect_paths_and_sounds_resolve() -> void:
	var problems: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		if spell.effect_path != "":
			if not ResourceLoader.exists(spell.effect_path):
				problems.append("%s: missing effect_path %s" % [spell_name, spell.effect_path])
			elif ResourceLoader.load(spell.effect_path) == null:
				problems.append("%s: failed to load %s" % [spell_name, spell.effect_path])
		for event: String in spell.sounds:
			if Sfx.sound_of(spell_name, event) == "":
				problems.append("%s: sound event '%s' not resolved by Sfx" % [spell_name, event])
	assert_eq(problems.size(), 0, "Spell resource audit failed:\n%s" % "\n".join(problems))


func test_all_spell_text_lines_format_cleanly() -> void:
	var problems: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		if spell.cost_line(1) == "":
			problems.append("%s: empty cost_line(1)" % spell_name)
		var _dmg := spell.damage_line(1)
		var _heal := spell.heal_line(1)
		var _lvl := spell.level_lines(2)
	assert_eq(problems.size(), 0, "Spell text audit failed:\n%s" % "\n".join(problems))


## The shared list of sounds holds no entry that nothing can play: a spell's sounds are its own data
## file's (Sfx.sound_of reads no other), and a creature's are those of a kind in data/mobs/.
func test_the_shared_sound_list_names_only_what_can_be_heard() -> void:
	var owners: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Sfx.REGISTRY))
	var problems: Array[String] = []
	for owner: String in owners:
		if SpellData.spells.has(owner):
			problems.append("%s: a spell, whose sounds are in its own file" % owner)
		if owner.begins_with("mob_") and not Mob.kinds.has(owner.trim_prefix("mob_")):
			problems.append("%s: no such creature" % owner)
	assert_gt(owners.size(), 0)
	assert_eq(problems.size(), 0, "Sound list audit failed:\n%s" % "\n".join(problems))


## A spell with no row is drawn by the AI mid-jump and misread (#111), and nothing else says so.
## A row whose size is not its stroke's was measured before the gesture or its drawn size changed.
func test_every_spell_has_a_current_stroke_drift_row() -> void:
	var table: Dictionary = BrainStrokes.drift_table()
	var problems: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		var size := GestureTemplates.bounds(BrainShapes.drawn(spell)).size.length()
		if not table.has(spell_name):
			problems.append("%s: no row" % spell_name)
		elif absf(float(table[spell_name]["size"]) - size) > 1.0:
			problems.append("%s: measured for another stroke" % spell_name)
		elif BrainShapes.ways(spell).size() > 1 and not table[spell_name].has("leftward"):
			problems.append("%s: not measured leftward" % spell_name)
	assert_eq(problems.size(), 0,
		"Run godot --headless --path . -s ai_tools/measure_drift.gd\n%s" % "\n".join(problems))


func _check_spell_fields(spell_name: String, spell: Spell, problems: Array[String]) -> void:
	if spell.spell_name != spell_name:
		problems.append("%s: mismatched spell_name '%s'" % [spell_name, spell.spell_name])
	if spell.effect.strip_edges() == "":
		problems.append("%s: empty effect description" % spell_name)
	if spell.cost < 0.0:
		problems.append("%s: negative cost %s" % [spell_name, str(spell.cost)])
	if not SpellData.SCHOOL_COLORS.has(spell.school):
		problems.append("%s: unknown school '%s'" % [spell_name, spell.school])
	if not SpellData.SCHOOL_BUTTONS.has(spell.school):
		problems.append("%s: school '%s' missing button mapping" % [spell_name, spell.school])
	elif spell.buttons != SpellData.SCHOOL_BUTTONS[spell.school]:
		problems.append("%s: buttons %d != school mapping %d" % [
			spell_name, spell.buttons, SpellData.SCHOOL_BUTTONS[spell.school]
		])
	if spell.gesture == "":
		problems.append("%s: empty gesture" % spell_name)
	elif GestureTemplates.preview_points(spell.gesture).is_empty():
		problems.append("%s: missing preview_points for gesture '%s'" % [spell_name, spell.gesture])


func test_black_hole_promises_no_state() -> void:
	# it only pulls, and the AI counts on whatever state a spell's data promises
	var black_hole: Spell = SpellData.spells["Black Hole"]
	assert_false(black_hole.strikes.has("states"), str(black_hole.strikes))
	assert_gt(float(black_hole.strikes["pull"]), 0.0)
