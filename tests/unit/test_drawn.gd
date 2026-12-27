extends GutTest

## Drawn: the shape traced from a picture is the picture's own solid part, pixel for pixel but for
## the very edge, for every picture a blow is made of.


func _pictures() -> Dictionary:
	var out := {"the scythe": load("res://art/fx/scythe.png")}
	var bear := CharFrames.build("res://art/chars/bear", Wizard.ANIMATIONS)
	for frame: int in [4, 5, 6]:
		out["the bear's frame %d" % frame] = bear.get_frame_texture("release", frame)
	var golem := CharFrames.build(GolemForm.FRAMES, GolemForm.ANIMATIONS)
	out["the golem's fist"] = golem.get_frame_texture("release", 3)
	out["the golem's smash"] = golem.get_frame_texture("smash", 5)
	# every cut of the arm that any look can wear
	for slot: Dictionary in PartFrames.manifest()["slots"]:
		if slot["name"] in Punch.ARM:
			for variant: String in slot["variants"]:
				var sheet: SpriteFrames = load("%s%s/%s.res" % [PartFrames.DIR, slot["name"], variant])
				out["the punch's %s %s" % [slot["name"], variant]] = sheet.get_frame_texture("punch", 1)
	var blast := PixelFx.frames("blast_small", 20.0)
	for frame in LavaSplash.FIRE_FRAMES:
		out["the burst's frame %d" % frame] = blast.get_frame_texture("default", frame)
	for width: int in WaterPixels.MOUND_WIDTHS:
		out["the geyser's mound %d" % width] = WaterPixels._mound_picture(width)
	return out


## The clear pixels that can be come to from outside the picture: the others are a hole in it, which
## the outline goes round (no body is small enough to sit in one without touching its sides).
static func _outside(solid: BitMap) -> Dictionary:
	var size := solid.get_size()
	var seen := {}
	var next: Array[Vector2i] = [Vector2i(-1, -1)]
	while not next.is_empty():
		var at: Vector2i = next.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var to := at + step
			if to.x < -1 or to.y < -1 or to.x > size.x or to.y > size.y or seen.has(to):
				continue
			if to.x >= 0 and to.y >= 0 and to.x < size.x and to.y < size.y and solid.get_bitv(to):
				continue
			seen[to] = true
			next.append(to)
	return seen


## Whether a pixel of a picture and all round it are alike: inside it, or outside.
static func _plain(solid: BitMap, x: int, y: int) -> bool:
	var size := solid.get_size()
	var here := solid.get_bit(x, y)
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			var at := Vector2i(x + dx, y + dy)
			var there := (at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y
				and solid.get_bitv(at))
			if there != here:
				return false
	return true


func test_the_shape_is_the_picture() -> void:
	var pictures := _pictures()
	for name: String in pictures:
		var picture: Texture2D = pictures[name]
		var image := picture.get_image()
		var trimmed := Vector2.ZERO
		if picture is AtlasTexture:
			trimmed = (picture as AtlasTexture).margin.position
		var solid := BitMap.new()
		solid.create_from_image_alpha(image)
		var pieces := Drawn.traced(picture)
		var outside := _outside(solid)
		var wrong := 0
		var checked := 0
		for y in image.get_height():
			for x in image.get_width():
				if not _plain(solid, x, y) or not (solid.get_bit(x, y) or outside.has(Vector2i(x, y))):
					continue
				checked += 1
				var at := trimmed + Vector2(x + 0.5, y + 0.5)
				var inside := pieces.any(func(piece: PackedVector2Array) -> bool:
					return Geometry2D.is_point_in_polygon(at, piece))
				if inside != solid.get_bit(x, y):
					wrong += 1
		assert_gt(checked, 0, name)
		assert_eq(wrong, 0, "%s: pixels clear of the edge on the wrong side of the shape" % name)


static func _frames_of(who: String) -> SpriteFrames:
	var folder := "res://art/%s/%s" % ["chars" if who == "bear" else "mobs", who]
	return CharFrames.build(folder,
		GolemForm.ANIMATIONS if who == "golem" else Wizard.ANIMATIONS)


## A character is stood on its feet, and cut when it sinks, by the size said of its frames: one that
## is not the pictures' own sinks it into the ground or lifts it off.
func test_the_size_said_of_each_character_is_its_frames() -> void:
	for who: String in PixelArt.CHARACTERS:
		var frames := _frames_of(who)
		var picture := frames.get_frame_texture("idle", 0)
		assert_eq(picture.get_size(), PixelArt.CHARACTERS[who]["size"], who)


## What is cut off at a frame's edge is not drawn, and a blow struck with the picture's shape does
## not strike with it either: every frame of every character has room at its sides and over its top.
## (The bottom row is where the feet stand.)
func test_no_character_is_cut_off_at_its_frames_edge() -> void:
	for who: String in PixelArt.CHARACTERS:
		var frames := _frames_of(who)
		for animation: String in frames.get_animation_names():
			for k in frames.get_frame_count(animation):
				var picture := frames.get_frame_texture(animation, k)
				var solid := _solid_of(picture)
				var whole := Rect2i(Vector2i.ZERO, Vector2i(picture.get_size()))
				var said := "%s, %s %d" % [who, animation, k]
				assert_true(solid.has_area() and solid.position.x > whole.position.x
					and solid.position.y > whole.position.y and solid.end.x < whole.end.x,
					"%s: solid pixels %s in a frame of %s" % [said, solid, whole.size])


## Where a frame's solid pixels lie in the whole frame: a trimmed one holds only a piece of it.
static func _solid_of(picture: Texture2D) -> Rect2i:
	var image := picture.get_image()
	var bits := BitMap.new()
	bits.create_from_image_alpha(image)
	var used := Rect2i()
	for y in image.get_height():
		for x in image.get_width():
			if bits.get_bit(x, y):
				var pixel := Rect2i(x, y, 1, 1)
				used = pixel if not used.has_area() else used.merge(pixel)
	if picture is AtlasTexture:
		used.position += Vector2i((picture as AtlasTexture).margin.position)
	return used
