extends RefCounted

## The bear's and the golem's art measured, for the tests that hold the numbers in FormBody and
## StatusBubbles to it. The game keeps the numbers: reading the pictures to size a body held the
## game up the first time anyone asked.


static func frames(form: String) -> SpriteFrames:
	return (CharFrames.build(GolemForm.FRAMES, GolemForm.ANIMATIONS) if form == FormBody.GOLEM
		else CharFrames.build(WildShape.PICTURES, Wizard.ANIMATIONS))


## The box round all that the frames of one animation of a form draw, from the feet.
static func drawn(form: String, animation: String) -> Rect2:
	var sheet := frames(form)
	var corner := WizardShow.frame_offset(form)
	var box := Rect2()
	for frame in sheet.get_frame_count(animation):
		var picture := sheet.get_frame_texture(animation, frame)
		var used := Rect2(picture.get_image().get_used_rect())
		used.position += corner - picture.get_size() * 0.5 + _trimmed(picture)
		box = used if frame == 0 else box.merge(used)
	return box


## Points round the outline of all that a form is drawn as while it lives, from the feet: every
## animation but its death, and the bear's swipe only until the slash is drawn (which is no part of
## the bear).
static func outline(form: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var sheet := frames(form)
	var corner := WizardShow.frame_offset(form)
	for animation: StringName in sheet.get_animation_names():
		if animation == &"death":
			continue
		var count := sheet.get_frame_count(animation)
		if form == FormBody.BEAR and animation == &"release":
			count = WildShape.CLAW_FIRST
		for frame in count:
			var picture := sheet.get_frame_texture(animation, frame)
			var image := picture.get_image()
			var solid := BitMap.new()
			solid.create_from_image_alpha(image)
			var at := corner - picture.get_size() * 0.5 + _trimmed(picture)
			var all := Rect2i(Vector2i.ZERO, image.get_size())
			for piece in solid.opaque_to_polygons(all, Drawn.EXACT * 2.0):
				out.append_array(Transform2D(0.0, at) * piece)
	return out


## The ellipse's box a form's ring of bubbles has to be: of the shape of the box round its outline
## either way round, passing outside all of it by a bubble's width.
static func ring(form: String) -> Rect2:
	var points := outline(form)
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points:
		box = box.expand(point)
	var half := Vector2(maxf(-box.position.x, box.end.x), box.size.y * 0.5)
	var middle := Vector2(0.0, box.get_center().y)
	var grown := 0.0
	for point in points:
		grown = maxf(grown, ((point - middle) / half).length())
	var radii := half * grown + Vector2.ONE * (StatusBubbles.RADIUS + 1.0)
	return Rect2(middle - radii, radii * 2.0)


## Where a picture cut out of an atlas lay in its frame.
static func _trimmed(picture: Texture2D) -> Vector2:
	return (picture as AtlasTexture).margin.position if picture is AtlasTexture else Vector2.ZERO
