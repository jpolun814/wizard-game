extends SceneTree

## Turns each wizard part's texture atlas (art/parts/<slot>/<variant>.png, imported) and its frame table (art_source/parts_sheets/<slot>/<variant>.json, written by
## tools/wizard_parts/atlas.py) into the SpriteFrames the game loads (art/parts/<slot>/<variant>.res): every frame an AtlasTexture whose margin puts the trimmed
## picture back where it was in the whole frame. Run after an import: godot --headless --path . -s tools/make_part_frames.gd [-- slot slot ...]

const SOURCE := "res://art_source/parts_sheets/"
const OUT := "res://art/parts/"


func _init() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "manifest.json"))
	var only := OS.get_cmdline_user_args()
	var made := 0
	for slot: Dictionary in manifest["slots"]:
		if not only.is_empty() and not only.has(slot["name"]):
			continue
		for variant: String in slot["variants"]:
			var stem: String = "%s/%s" % [slot["name"], variant]
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + stem + ".json"))
			var texture := load(OUT + stem + ".png") as Texture2D
			if texture == null:
				push_error("no imported atlas " + stem + " (run godot --headless --path . --import first)")
				quit(1)
				return
			var error := ResourceSaver.save(_frames(data, texture, manifest["animations"]), OUT + stem + ".res", ResourceSaver.FLAG_COMPRESS)
			if error != OK:
				push_error("could not save %s: %s" % [stem, error_string(error)])
				quit(1)
				return
			made += 1
		print("frames made: ", slot["name"])
	print(made, " SpriteFrames saved")
	quit()


func _frames(data: Dictionary, texture: Texture2D, animations: Dictionary) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var pieces := {}  # the same picture in several frames is one AtlasTexture
	for tag: Dictionary in data["meta"]["frameTags"]:
		var anim: String = tag["name"]
		frames.add_animation(anim)
		frames.set_animation_speed(anim, animations[anim]["fps"])
		frames.set_animation_loop(anim, animations[anim]["loop"])
		for k in range(int(tag["from"]), int(tag["to"]) + 1):
			var row: Dictionary = data["frames"][str(k)]
			var at: Dictionary = row["frame"]
			var off: Dictionary = row["spriteSourceSize"]
			var full: Dictionary = row["sourceSize"]
			var region := Rect2(at["x"], at["y"], at["w"], at["h"])
			var margin := Rect2(off["x"], off["y"], full["w"] - at["w"], full["h"] - at["h"])
			var key := [region, margin]
			if not pieces.has(key):
				var piece := AtlasTexture.new()
				piece.atlas = texture
				piece.region = region
				piece.margin = margin
				pieces[key] = piece
			frames.add_frame(anim, pieces[key])
	return frames
