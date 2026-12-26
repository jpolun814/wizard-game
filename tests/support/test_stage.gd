class_name TestStage
extends RefCounted

## Reusable Lab scene wrapper for fast headless integration tests (zero game-code hooks).

const LAB_SCENE := preload("res://scenes/lab.tscn")


static func open(owner: Node) -> Lab:
	var host := MatchHost.new()
	host.state.plain_room = false
	owner.add_child(host)
	var lab: Lab = LAB_SCENE.instantiate()
	lab.host = host
	lab.state = host.state
	host.current = lab
	host.add_child(lab)
	TestWorlds.hold_art(lab.player)
	return lab


static func close(lab: Lab) -> void:
	if lab == null or not is_instance_valid(lab):
		return
	var host := lab.get_parent()
	if host != null and is_instance_valid(host):
		var parent := host.get_parent()
		if parent != null:
			parent.remove_child(host)
		host.free()
	else:
		var parent := lab.get_parent()
		if parent != null:
			parent.remove_child(lab)
		lab.free()


static func floor_spot(lab: Lab, col: int) -> Vector2:
	var cells: Dictionary = lab.map_cells()
	return Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(cells, col))


static func pond_col() -> int:
	return int((Lab.POND.x + Lab.SHIFT + Lab.POND.y + Lab.SHIFT) / 2)


static func ceiling_center_col() -> int:
	return int((Lab.CEILING.x + Lab.SHIFT + Lab.CEILING.y + Lab.SHIFT) / 2)


static func reset_wizard(wizard: Wizard, where: Vector2) -> void:
	wizard.global_position = where
	wizard.velocity = Vector2.ZERO
	wizard.dead = false
	wizard.fainted = false
	wizard.max_stamina = Wizard.MAX_STAMINA
	wizard.stamina = Wizard.MAX_STAMINA
	wizard.untouchable = 0.0
	wizard.frozen_time = 0.0
	wizard.wet_time = 0.0
	wizard.burning_time = 0.0
	wizard.oiled_time = 0.0
	wizard.daze_time = 0.0
	wizard.root_time = 0.0
	wizard.slow_time = 0.0
	wizard.tangle_time = 0.0
	wizard.sink_time = 0.0
	wizard.haste_time = 0.0
	wizard.fade_time = 0.0
	wizard.adrenaline_time = 0.0
	wizard.obsidian_time = 0.0
	wizard.shield_time = 0.0
	wizard.surf_time = 0.0
	wizard.feather_time = 0.0
	wizard.rocket_time = 0.0
	wizard.infinite_time = 1.0e9
	wizard.facing = 1.0
	wizard.last_spell = ""
	wizard.ledger = Ledger.complete()


static func clear_transient(lab: Lab) -> void:
	var tree := lab.get_tree()
	for group_name: String in [
		"danger", "fires", "flares", "clouds", "shots", "boulders", "decoys", "summons",
		"tethers", "snares", "vines", "traps", "walls", "barriers"
	]:
		for node: Node in tree.get_nodes_in_group(group_name):
			if is_instance_valid(node) and node != lab.player and not node is Pond:
				if node.get_parent() == lab:
					node.queue_free()
	var wizard := lab.player
	for spell_name: String in wizard.made:
		for made_node: Variant in wizard.made[spell_name]:
			if is_instance_valid(made_node) and made_node is Node and made_node != wizard:
				(made_node as Node).queue_free()
	wizard.made.clear()
