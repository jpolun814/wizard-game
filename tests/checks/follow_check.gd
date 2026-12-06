extends Check
## Things that live in a pool follow its liquid as it flows: the piranhas keep to the water that is left (and are stranded when it is gone), and
## Frost Bridge lays ice on the surface where it is now.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/follow_check.tscn -- seed=0
## It prints PASS or FAIL for each and exits with code 1 if any failed.



func _ready() -> void:
	var seed_value := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seed="):
			seed_value = int(argument.substr(5))
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = seed_value
	state.hurry = 100.0
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard.brain != null:
			wizard.brain.dormant = true  # (the rivals would cast their own Geysers to cross walls, and each brings water up from below: this is a check of one pool and one geyser)
	var shoals := get_tree().get_nodes_in_group("shoals").filter(func(n: Node) -> bool: return n.pond != null)
	if shoals.is_empty():
		print("SKIP  seed %d has no pond with piranhas" % seed_value)
		CheckEnd.quit(self, 0)
		return
	var shoal: Piranhas = shoals[0]
	var pond: Pond = shoal.pond
	pond.ensure_grid()
	for k in 30:
		await get_tree().physics_frame
	var in_water := 0
	for fish in shoal._fish:
		if pond.wet_at(fish["pos"]):
			in_water += 1
	_verdict(in_water == shoal._fish.size(), "the fish swim in the water (%d of %d)" % [in_water, shoal._fish.size()])

	# Ice lies on the surface where it is now: dig a pit beside the pool so its level falls, and freeze it.
	var middle := pond.global_position.x + pond.width * 0.5
	var original := pond.surface_at(middle)
	var shore := Vector2(pond.global_position.x - 40.0, pond.global_position.y)
	world._ground.watch([shore], true)
	world._ground.dig(shore + Vector2(0.0, 4.0), 130.0, 96.0)
	for k in 600:
		await get_tree().physics_frame
	var level_before := pond.surface_at(middle)
	_verdict(level_before > original + 2.0, "the pool's level falls when a pit is dug beside it (%.0f to %.0f)" % [original, level_before])
	var froze := pond.freeze_span(middle - 40.0, middle + 40.0)
	_verdict(froze, "a stretch of the water freezes")
	var slab: Dictionary = pond._slabs[pond._slabs.size() - 1] if not pond._slabs.is_empty() else {}
	_verdict(not slab.is_empty() and absf(slab["y"] - level_before) < 1.0, "the ice lies on the surface of the water (%.0f, the water is at %.0f)" % [slab.get("y", 0.0), level_before])

	_verdict(IceSheet.under(get_tree(), Vector2(middle, slab["y"])) and not IceSheet.under(get_tree(), Vector2(middle, slab["y"] + 60.0)), "and ice on water is slippery, as ice on the ground is")
	# A Geyser standing in the pool lifts its water and lets it fall back: the pool loses none.
	for k in 120:
		await get_tree().physics_frame
	var water_before := _all_water()  # (the whole of it, in this pool and in whatever has spilled loose: some already lay loose, and the check is that none is lost or made)
	var geyser := Geyser.new()
	geyser.ground = world._ground
	geyser.position = Vector2(middle + 60.0, pond.global_position.y + pond.depth - 10.0)
	world.add_child(geyser)
	for k in int((Geyser.LIFE + 1.0) * 60.0):
		await get_tree().physics_frame
	var water_after := _all_water()
	var sprang := geyser.sprang()  # (where the pool had drawn back from its foot, a burst brings a little up from below, once: that much is new, by design, and nothing else may be)
	var expected := water_before + (Geyser.SPRING if sprang else 0.0)
	_verdict(absf(water_after - expected) < 0.1, "a geyser in the pool gives back the water it lifts (%.2f of water before, %.2f after, %s)" % [water_before, water_after, "it brought %.1f up from below" % Geyser.SPRING if sprang else "it lifted from the pool"])
	geyser.queue_free()

	# Lily Pads drawn a little above the water float on it.
	var pads := LilyPads.new()
	pads.line = PackedVector2Array([Vector2(middle - 60.0, level_before - 50.0), Vector2(middle + 60.0, level_before - 50.0)])
	world.add_child(pads)
	await get_tree().physics_frame
	var floating := pads._pads.size() > 0
	for pad: Node2D in pads._pads:
		floating = floating and absf(pad.position.y - (pond.grid.surface_at(pad.position.x) - 2.0)) < 1.0
	_verdict(floating, "lily pads drawn above the water settle on its surface (%d pads)" % pads._pads.size())
	pads.queue_free()
	# Lily Pads drawn with no water under them (or only above them) lay no leaves.
	var dry := LilyPads.new()
	dry.line = PackedVector2Array([Vector2(middle - 60.0, level_before - 700.0), Vector2(middle + 60.0, level_before - 700.0)])
	world.add_child(dry)
	await get_tree().physics_frame
	_verdict(not is_instance_valid(dry) or dry.is_queued_for_deletion(), "lily pads drawn far over the water, out of reach of it, lay no leaves and are gone")
	var under := LilyPads.new()
	under.line = PackedVector2Array([Vector2(middle - 60.0, level_before + 40.0), Vector2(middle + 60.0, level_before + 40.0)])
	world.add_child(under)
	await get_tree().physics_frame
	_verdict(not is_instance_valid(under) or under.is_queued_for_deletion(), "and none are laid under the water, where the line was drawn below its surface")

	# Drain the pool: the fish are stranded.
	pond.grid.settle()
	for k in pond.grid.mass.size():
		pond.grid.mass[k] = 0.0
	pond.grid.wake()
	pond.grid.version += 1
	for k in int((Piranhas.STRANDED + 2.0) * 60.0):
		await get_tree().physics_frame
	_verdict(not is_instance_valid(shoal) or shoal.is_queued_for_deletion(), "the fish are stranded when the water is gone")
	print("the fish follow the water" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## All the water in every pool of the world, the pools that have spilled loose included.
func _all_water() -> float:
	var total := 0.0
	for each: Pond in get_tree().get_nodes_in_group("ponds"):
		if each.grid != null:
			total += each.grid.total()
	return total
