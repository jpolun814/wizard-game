extends Node

## An AI wizard is put at the start of the gauntlet with the brain that plays a match, and left to get to the book at the far end. The run is written to the
## gauntlet's logs, beside a person's (tools/gauntlet_report.py). It prints where it is every ten seconds, and passes if it reaches the book.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/gauntlet_ai_check.tscn -- seconds=900 level=9
##
## Without --headless (add --audio-driver Dummy) the run can be watched. `start=N` begins at column N with the course's pages read, to look at one place.

var seconds := 900.0
var level := BrainLevel.LEVELS
var start_col := -1000


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="):
			seconds = float(arg.substr(8))
		elif arg.begins_with("level="):
			level = int(arg.substr(6))
		elif arg.begins_with("start="):
			start_col = int(arg.substr(6))
	Gauntlet.ai_level = level
	var room: Gauntlet = load("res://scenes/gauntlet.tscn").instantiate()
	add_child(room)
	var wizard: Wizard = room.player
	if start_col > -1000:
		var pages: Array = []
		for spot: Array in Gauntlet.COURSE["pages"]:
			pages.append_array(spot[1])
		wizard.ledger = Ledger.of(pages)  # (the course's own pages and no others)
		wizard.global_position = Vector2(ArenaGen.column_x(start_col), ArenaGen.surface_y(room._cells, start_col) - 20.0)
	var elapsed := 0.0
	var next_report := 0.0
	var said := 0
	var best := start_col
	while elapsed < seconds:
		await get_tree().physics_frame
		elapsed += 1.0 / 60.0
		var column := wizard.global_position.x / 32.0
		best = maxi(best, int(column))
		if room.backs != said:
			said = room.backs
			printerr("SET BACK %d at t=%.0f, place %d" % [said, elapsed, room.station])
		if elapsed >= next_report and wizard.brain != null:
			next_report += 10.0
			printerr("t=%3.0f column %.0f place %d stamina %.0f/%.0f goal %s" % [elapsed, column, room.station, wizard.stamina, wizard.max_stamina, wizard.brain.status()])
		if room.done:
			printerr("PASS  reached the book in %.0f s, set back %d times" % [room.seconds, room.backs])
			_end(0)
			return
	printerr("FAIL  got as far as column %d (place %d), set back %d times" % [best, room.station, room.backs])
	_end(1)


func _end(code: int) -> void:
	for child in get_children():
		remove_child(child)  # (the room closes its record as it goes)
		child.queue_free()
	get_tree().quit(code)
