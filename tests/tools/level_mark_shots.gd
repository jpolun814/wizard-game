extends Node
## Tool, not a test: draws the Frostbolt page at a level (level=N, 4 by default) with the level mark (the arrow) beside the foot
## lines, and saves a window screenshot to out=DIR (docs/handoff/32b_levels_build.md step 7).
## Run:  godot --path . --audio-driver Dummy res://tests/tools/level_mark_shots.tscn -- out=DIR [level=N]

func _ready() -> void:
	var out := ""
	var level := 4
	var spell := "Frostbolt"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
		elif arg.begins_with("level="):
			level = int(arg.substr(6))
		elif arg.begins_with("spell="):
			spell = arg.substr(6)
	run(out, level, spell)


func run(out: String, level: int, spell: String = "Frostbolt") -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, 30)
	var arena: Arena = host.current
	var book := arena.spellbook
	arena.player.ledger.learn(spell)
	arena.player.ledger.set_test_level(spell, level)
	book.refresh()
	book.show_page(spell)
	await SuiteRoom.frames(self, 90)
	get_viewport().get_texture().get_image().save_png("%s/level_mark_L%d.png" % [out, level])
	print("SHOT level %d" % level)
	get_tree().quit()
