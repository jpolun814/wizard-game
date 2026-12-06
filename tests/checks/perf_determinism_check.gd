extends Node

## The performance recorder is read-only: the same seeded world, played for the same physics frames, ends with every wizard in the same place
## with the recorder attached and without it. Each world runs in a process of its own (perf_determinism_world.gd): a second world in one process
## does not repeat the first (the dice of a place that follows another are not the same), so the check starts three processes: the world with no
## recorder, the same again, and the world with the recorder. The two without must agree (else the game is not deterministic here) and the one
## with must agree with them.

const WORLD := "res://tests/checks/perf_determinism_world.tscn"


func _ready() -> void:
	var off := _digest(false)
	var off_again := _digest(false)
	var on := _digest(true)
	var problems := []
	if off.begins_with("no digest") or on.begins_with("no digest"):
		problems.append("a world did not finish: %s / %s" % [off, on])
	elif off != off_again:
		problems.append("two runs with no recorder differ: the game is not deterministic here")
	elif on != off:
		problems.append("with the recorder on the game plays differently")
	print("digests: off %s, off again %s, on %s" % [off.substr(0, 12), off_again.substr(0, 12), on.substr(0, 12)])
	print("PASS the performance recorder does not change how a seeded world plays" if problems.is_empty()
		else "FAIL performance recorder determinism: " + "; ".join(problems))
	CheckEnd.quit(self)


## One world in its own process: the digest it prints, or what it printed if it printed none.
func _digest(track: bool) -> String:
	var output: Array = []
	var project := ProjectSettings.globalize_path("res://")
	OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--path", project, WORLD, "--", "track=%d" % (1 if track else 0)], output, true)
	for text in output:
		for line in String(text).split("\n"):
			if line.begins_with("DIGEST "):
				return line.substr(7).strip_edges()
	return "no digest: %s" % str(output).left(200)
