extends Node

## The gauntlet room itself (not how anyone does in it): its pages lie at the start, the other wizard waits, whoever falls is back at the start of that place,
## and touching the book ends the run.

var _bad := 0


func _verdict(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good:
		_bad += 1


func _frames(count: int) -> void:
	for k in count:
		await get_tree().physics_frame


func _ready() -> void:
	Gauntlet.ai_level = 0
	var room: Gauntlet = load("res://scenes/gauntlet.tscn").instantiate()
	add_child(room)
	await _frames(30)
	var wizard := room.player
	var course: Dictionary = Gauntlet.COURSE
	_verdict(course["places"].size() == course["starts"].size(), "every place has a name and a start")
	_verdict(get_tree().get_nodes_in_group("pages").size() == course["pages"].size(), "the pages lie at the start (%d fans)" % course["pages"].size())
	_verdict(is_instance_valid(room.rival) and room.rival.brain.dormant, "the other wizard waits")
	var exit := get_tree().get_first_node_in_group("exit_points") as Node2D
	_verdict(exit != null and absf(exit.global_position.y - ArenaGen.surface_y(room._cells, floori(exit.global_position.x / ArenaGen.TILE))) < 1.0, "the book stands on the ground")
	wizard.global_position = Vector2(ArenaGen.column_x(235), ArenaGen.surface_y(room._cells, 235) - 20.0)
	await _frames(10)
	wizard.take_damage(1000, false)
	await _frames(20)
	_verdict(not wizard.dead and room.backs == 1 and absf(wizard.global_position.x / ArenaGen.TILE - 222.0) < 3.0, "whoever falls is back at the start of that place (column %.0f)" % (wizard.global_position.x / ArenaGen.TILE))
	wizard.global_position = exit.global_position + Vector2(-120.0, -20.0)
	await _frames(10)
	wizard.global_position = exit.global_position + Vector2(0.0, -20.0)
	await _frames(20)
	_verdict(room.done, "touching the book ends the run")
	print("%d failed" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)
