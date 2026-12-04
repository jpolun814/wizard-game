extends SceneTree

## Reads every shape a dragged straight stroke can take, ahead of time (DragReads). Run it after changing a shape's picture, a drawing in data/gestures, how
## strokes are read, or which spells share a straight stroke's buttons. It takes a long while on one core, so it is run in pieces, one process each, and then
## put together:
##     godot --headless --path . -s tools/bake_drag_reads.gd -- part=0 of=6      (and 1 to 5, at once)
##     godot --headless --path . -s tools/bake_drag_reads.gd -- join of=6


func _initialize() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=")
		args[pair[0]] = pair[1] if pair.size() > 1 else ""
	var of := int(args.get("of", "1"))
	if args.has("join"):
		_join(of)
	else:
		_read(int(args.get("part", "0")), of)
	quit()


func _piece(part: int) -> String:
	return "user://drag_reads_%d.part" % part


## Every `of`th shape from `part` on.
func _read(part: int, of: int) -> void:
	var bindings := SpellData.bindings()
	var reader := StrokeReader.new()
	var size := DragReads.TURNS * DragReads.TURNS * DragReads.RATIOS
	var tables := {}
	for spell_name in DragReads.spells():
		var options: Dictionary = bindings[SpellData.SPELLS[spell_name].buttons]
		var out := PackedByteArray()
		out.resize(size)
		var done := 0
		for i in range(part, size, of):
			var shape := Vector3i(i / (DragReads.TURNS * DragReads.RATIOS), (i / DragReads.RATIOS) % DragReads.TURNS, i % DragReads.RATIOS + DragReads.RATIO_FIRST)
			out[i] = int(Caster.reads(reader, options, DragReads.stroke(shape), spell_name, Caster.TOLERANCE))
			done += 1
			if done % 5000 == 0:
				print("%s part %d: %d of %d" % [spell_name, part, done, size / of])
		tables[spell_name] = out
	FileAccess.open(_piece(part), FileAccess.WRITE).store_var({"made_from": DragReads.mark(), "reads": tables})
	print("part %d done" % part)


func _join(of: int) -> void:
	var tables := {}
	for part in of:
		var file := FileAccess.open(_piece(part), FileAccess.READ)
		if file == null:
			push_error("no piece %d" % part)
			return
		var saved: Dictionary = file.get_var()
		if saved["made_from"] != DragReads.mark():
			push_error("piece %d is out of date" % part)
			return
		for spell_name: String in saved["reads"]:
			if not tables.has(spell_name):
				var empty := PackedByteArray()
				empty.resize(saved["reads"][spell_name].size())
				tables[spell_name] = empty
			for i in range(part, tables[spell_name].size(), of):
				tables[spell_name][i] = saved["reads"][spell_name][i]
	DragReads.save(tables)
	for part in of:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_piece(part)))
	print("wrote ", DragReads.FILE)
