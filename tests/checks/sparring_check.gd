extends Check

## The level of the sparring room is said in the waiting room, and the portal to the room opens at it and stays open. The room holds a partner at that level, and whoever
## falls there is back on their feet beside the portal back. The walk through the portal is the last thing checked: it changes the scene.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/sparring_check.tscn
## It prints PASS or FAIL for each check and exits with code 1 if any failed.


var _host := MatchHost.new()


func _ready() -> void:
	GameSettings.path = "user://sparring_check_options.cfg"  # (a test keeps its own settings, never the player's)
	GameSettings.values = GameSettings.DEFAULTS.duplicate()
	Library.use_file("user://sparring_check.json")
	Library.clear()
	state.level = 0
	var lab: Lab = load("res://scenes/lab.tscn").instantiate()
	lab.state = state
	add_child(lab)
	for k in 30:
		await get_tree().physics_frame
	var player: Wizard = lab.player
	_verdict(_portals().size() == 1 and is_inf(_portals()[0].lifetime) and _portals()[0].monitoring, "the portal to the sparring room is open on arrival, and it takes the person at once")
	# Said from the spawn, away from the zone: the level is heard anywhere in the room, and the portal is replaced by one at that level.
	_verdict(lab.ritual.level_listens, "the level words are listened for anywhere in the room")
	lab.ritual._on_submit("quinque")
	for k in 3:
		await get_tree().physics_frame
	_verdict(int(GameSettings.get_value("wall_level")) == 5, "the level said, five, is kept")
	_verdict(_portals().size() == 1 and _portals()[0].monitoring, "the portal is replaced by one at five, and it takes the person at once")
	# Walking to the zone by the wall shows the words; a level said there leaves the portal unarmed until they step out.
	player.global_position = Vector2(ArenaGen.column_x(-31), ArenaGen.surface_y(lab._cells, -31) - 40.0)
	for k in 5:
		await get_tree().physics_frame
	_verdict(_guides(lab) == 1, "by the wall, the page with the words comes up")
	lab.ritual._on_submit("tres")
	for k in 3:
		await get_tree().physics_frame
	var portal: FieldPortal = _portals()[0]
	_verdict(int(GameSettings.get_value("wall_level")) == 3 and _portals().size() == 1, "a level said there is kept, and the portal is at three")
	_verdict(not portal.monitoring, "standing in the zone, the portal takes no one")
	player.global_position = Vector2(ArenaGen.column_x(-22), player.global_position.y)
	for k in 3:
		await get_tree().physics_frame
	_verdict(portal.monitoring, "stepping out of the zone arms it")
	# The waiting room keeps the portal open when the person comes back, at the level kept.
	lab.queue_free()
	await get_tree().process_frame
	var again: Lab = load("res://scenes/lab.tscn").instantiate()
	again.state = state
	add_child(again)
	for k in 30:
		await get_tree().physics_frame
	_verdict(_portals().size() == 1, "a visit later the portal is open at once, at the level kept")
	again.queue_free()
	await get_tree().process_frame
	# The sparring room: a partner at that level, the portal back, and a fall brings the person back beside the portal.
	state.sparring_level = 5
	var room: Sparring = load("res://scenes/sparring.tscn").instantiate()
	room.state = state
	room.host = _host  # (the way out asks it to show the waiting room; the check ends before it does)
	add_child(room)
	for k in 30:
		await get_tree().physics_frame
	var partner: Wizard = room._partner
	_verdict(partner != null and partner.brain.level == 5, "the partner plays at the level chosen")
	var back := _portals()
	_verdict(back.size() == 1 and is_inf(back[0].lifetime), "the portal back is open")
	var rest: Vector2 = back[0].global_position
	_verdict(room.player.global_position.distance_to(rest) < ArenaGen.TILE * 6.0 and room.player.global_position.distance_to(rest) > 8.0, "the person arrives a few steps from the portal back, not on it")
	room.player.max_stamina = 0.0  # a fall
	var waited := 0
	while (room.player.dead or waited < 2) and waited < 400:
		waited += 1
		await get_tree().physics_frame
	_verdict(not room.player.dead, "a fall in the sparring room is not the end")
	_verdict(room.player.global_position.distance_to(rest) < ArenaGen.TILE * 6.0, "and the person comes back beside the portal back")
	# The walk through the portal back is the last check: it changes the scene.
	room._on_exit_entered(back[0], room.player)
	_verdict(room._leaving, "walking into the portal back leaves the room")
	print("the sparring room holds" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## The portals of the room (the level's, or the portal back).
func _portals() -> Array:
	return get_tree().get_nodes_in_group("field_portals").filter(func(n: Node) -> bool: return n is FieldPortal and not n.is_queued_for_deletion())


## The pages with the words of the level, on the screen now.
func _guides(lab: Node) -> int:
	return lab.find_children("*", "LikenessGuide", true, false).filter(func(n: Node) -> bool: return n.heading == "Chant of the Levels").size()
