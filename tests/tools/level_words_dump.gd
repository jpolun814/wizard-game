extends Node
## Tool, not a test: writes every spell's levelled wording to out=FILE, for the owner to confirm: the seal's tooltip
## lines at level 4, and the damage and cost lines at levels 1 and 4 (docs/handoff/32b_levels_build.md step 7).
## Run:  godot --path . --audio-driver Dummy res://tests/tools/level_words_dump.tscn -- out=FILE


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	var lines := PackedStringArray()
	for spell_name in SpellData.spells:
		var s: Spell = SpellData.spells[spell_name]
		if s.levels.is_empty():
			continue
		lines.append("%s | damage %s -> %s | cost %s -> %s" % [spell_name, s.damage_line(1), s.damage_line(4),
			s.cost_line(1), s.cost_line(4)])
		for line in s.level_lines(4):
			lines.append("    " + line)
	FileAccess.open(out, FileAccess.WRITE).store_string("\n".join(lines) + "\n")
	print("WORDS wrote %d lines" % lines.size())
	get_tree().quit()
