class_name SpellSweep
extends RefCounted

## Single-pass sweep runner for casting spells and validating invariants in a Lab room.


static func sorted_spells() -> Array[String]:
	var names: Array[String] = []
	for key: Variant in SpellData.spells.keys():
		names.append(String(key))
	names.sort()
	return names


static func info_for(spell_name: String, wizard: Wizard, spot: Vector2) -> Dictionary:
	var spell: Spell = SpellData.spells[spell_name]
	var ahead := spot + Vector2(120.0, -32.0)
	var line := PackedVector2Array([
		spot + Vector2(60.0, -36.0),
		spot + Vector2(120.0, -48.0),
		spot + Vector2(180.0, -36.0),
	])
	if spell.gesture == "icicles":
		var tri := PackedVector2Array([
			spot + Vector2(-14.0, -180.0),
			spot + Vector2(14.0, -180.0),
			spot + Vector2(0.0, -100.0),
		])
		return _base_info(line, ahead, tri)
	if spell.gesture == "stalagmite":
		var spike := PackedVector2Array([
			spot + Vector2(96.0, -6.0),
			spot + Vector2(128.0, -6.0),
			spot + Vector2(112.0, -86.0),
		])
		return _base_info(line, ahead, spike)
	var rect := Rect2(ahead - Vector2(40.0, 90.0), Vector2(80.0, 90.0))
	var out := {
		"scale": 1.0,
		"accuracy": 0.96,
		"length": 140.0,
		"radius": 96.0,
		"spread": 0.6,
		"reach": 180.0,
		"extent": Vector2(140.0, 48.0),
		"line": line,
		"rect": rect,
		"shapes": [],
		"gem": wizard.center() + Vector2(16.0, -8.0),
	}
	return out


static func _base_info(
	line: PackedVector2Array, ahead: Vector2, tri: PackedVector2Array
) -> Dictionary:
	return {
		"scale": 1.0,
		"accuracy": 0.96,
		"length": 140.0,
		"radius": 96.0,
		"spread": 0.6,
		"reach": 180.0,
		"extent": Vector2(140.0, 48.0),
		"line": line,
		"rect": Rect2(ahead - Vector2(40.0, 90.0), Vector2(80.0, 90.0)),
		"shapes": [tri],
	}


static func origin_for(spell: Spell, spot: Vector2) -> Vector2:
	if spell.targeting == "positional" or spell.targeting == "shape":
		return spot + Vector2(120.0, -40.0)
	return spot + Vector2(0.0, -32.0)


static func cast_and_check(
	lab: Lab,
	spell_name: String,
	dummy: Node2D,
	problems: Array[String],
) -> void:
	var spell: Spell = SpellData.spells[spell_name]
	var spot := TestStage.floor_spot(lab, -10)
	if spell.gesture == "icicles":
		spot = TestStage.floor_spot(lab, TestStage.ceiling_center_col())
	elif spell.spell_name == "Lily Pads":
		spot = TestStage.floor_spot(lab, TestStage.pond_col())
	var wizard := lab.player
	TestStage.reset_wizard(wizard, spot)
	if is_instance_valid(dummy):
		dummy.global_position = spot + Vector2(120.0, 0.0)
		# fresh for each spell, as the caster is: it stands in the room's lava, which would use it up
		# before the last of them, and some spells need a living body to be cast at all
		var body := dummy as Wizard
		if body != null:
			body.max_stamina = Wizard.MAX_STAMINA
			body.stamina = Wizard.MAX_STAMINA
	var page: PagePickup = null
	if spell_name == "Bloodhound":
		# refused with nothing to fetch: it needs a book that lacks a page, and that page somewhere
		wizard.ledger = Ledger.of([spell_name])
		page = PagePickup.new()
		page.page = "Ignite"
		page.position = spot + Vector2(240.0, 0.0)
		lab.add_child(page)
	var origin := origin_for(spell, spot)
	var info := info_for(spell_name, wizard, spot)
	lab.casting.by(spell_name, spell.targeting, origin, 0.0, info, wizard)
	if wizard.last_spell != spell_name:
		problems.append("%s: cast refused or did not record last_spell (got '%s')" % [
			spell_name, wizard.last_spell
		])
	if page != null:
		page.queue_free()


static func verify_danger_nodes(tree: SceneTree, problems: Array[String], label: String) -> void:
	for node: Node in tree.get_nodes_in_group("danger"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not node.has_method("danger_at"):
			problems.append("%s: danger node %s missing danger_at()" % [label, node.name])
			continue
		var danger: Variant = node.call("danger_at", Vector2.ZERO)
		if typeof(danger) != TYPE_BOOL:
			problems.append("%s: danger node %s danger_at() returned %s (expected bool)" % [
				label, node.name, type_string(typeof(danger))
			])
