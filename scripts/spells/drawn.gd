class_name Drawn
extends RefCounted

## The shape of what is drawn, taken from the picture itself: the solid part of a frame as convex
## polygons (`BitMap.opaque_to_polygons`, then `Geometry2D.decompose_polygon_in_convex`), which
## the engine's shapes are made of. A redrawn picture changes the shape with it. A picture is traced
## once and kept, on a machine that draws nothing too (the images load there).
##
## One of these is such a shape laid round a middle of its own (a striker's feet, a scythe's hand),
## ready to be asked about hitboxes.

const EXACT := 0.5  # how far in pixels a traced outline may leave the pixels' own edge

# a picture -> its solid part, in its own pixels from the top-left of the whole frame
static var _traced := {}
# what was asked of `of` -> the shape it made
static var _laid := {}
# what a sprite's frames are cut from -> one picture of all that any of its frames draws
static var _together := {}
# a picture and how many frames it is a strip of -> the box of its solid part (see `solid_box`)
static var _boxes := {}

var outlines: Array[PackedVector2Array] = []  # convex, from the middle it is laid round
var bounds := Rect2()                         # round them all
var _shapes: Array[ConvexPolygonShape2D] = []


func _init(convex: Array[PackedVector2Array] = []) -> void:
	for outline in convex:
		var shape := ConvexPolygonShape2D.new()
		shape.set_point_cloud(outline)
		if shape.points.size() < 3:
			continue  # (a sliver with no inside, from a cut along its edge)
		var box := shape.get_rect()
		bounds = box if _shapes.is_empty() else bounds.merge(box)
		_shapes.append(shape)
		outlines.append(outline)


## The solid part of one picture, in its own pixels, as convex outlines.
static func traced(picture: Texture2D) -> Array[PackedVector2Array]:
	if not _traced.has(picture):
		_traced[picture] = _trace(picture)
	return _traced[picture]


## Pictures drawn over one another, as a sprite draws them: the top-left of each at `corner` from
## the middle, as they are turned to the right; `facing` -1 mirrors them about the middle. With
## `ahead_only`, only what is at the middle or ahead of it.
static func of(pictures: Array[Texture2D], corner: Vector2, facing := 1.0,
	ahead_only := false) -> Drawn:
	var key := [pictures, corner, signf(facing), ahead_only]
	if not _laid.has(key):
		var out: Array[PackedVector2Array] = []
		var ahead := Rect2(0.0, -10000.0, 10000.0, 20000.0)
		for picture in pictures:
			for piece in traced(picture):
				var laid: PackedVector2Array = Transform2D(0.0, corner) * piece
				var parts: Array = (Geometry2D.intersect_polygons(laid, _corners(ahead))
						if ahead_only else [laid])
				for part: PackedVector2Array in parts:
					if signf(facing) < 0.0:
						part = Transform2D.FLIP_X * part
					out.append(part)
		_laid[key] = Drawn.new(out)
	return _laid[key]


## All that a sprite's animation draws where the sprite is, to be laid at the sprite's own
## transform. Every frame of it together: which one is showing is each machine's own (a flame runs
## on the idle clock, from a start of its own).
static func of_sprite(sprite: AnimatedSprite2D) -> Drawn:
	var all := _all_frames(sprite.sprite_frames, sprite.animation)
	return Drawn.of([all], sprite.offset - all.get_size() * 0.5, -1.0 if sprite.flip_h else 1.0)


static func _all_frames(frames: SpriteFrames, animation: StringName) -> Texture2D:
	# (by the pictures, not the frames object: each flame's runs at a speed of its own)
	var key := [frames, animation]
	var first := frames.get_frame_texture(animation, 0) as AtlasTexture
	if first != null:
		key = [first.atlas, first.region, frames.get_frame_count(animation)]
	if not _together.has(key):
		var size := Vector2i(frames.get_frame_texture(animation, 0).get_size())
		var all := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		for k in frames.get_frame_count(animation):
			var picture := frames.get_frame_texture(animation, k)
			var image := picture.get_image()
			image.convert(Image.FORMAT_RGBA8)
			var from := Vector2i.ZERO
			if picture is AtlasTexture:
				from = Vector2i((picture as AtlasTexture).margin.position)
			all.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), from)
		_together[key] = ImageTexture.create_from_image(all)
	return _together[key]


## The box round the solid part of a picture, about the middle of the picture (of a frame, for a
## strip of `frames` side by side, all of them together): where a centered sprite draws it.
static func solid_box(picture: Texture2D, frames := 1) -> Rect2:
	var key := [picture, frames]
	if not _boxes.has(key):
		var image := picture.get_image()
		var size := Vector2i(image.get_width() / frames, image.get_height())
		var box := Rect2i()
		for k in frames:
			var used := image.get_region(Rect2i(Vector2i(k * size.x, 0), size)).get_used_rect()
			box = used if k == 0 else box.merge(used)
		_boxes[key] = Rect2(Vector2(box.position) - Vector2(size) * 0.5, box.size)
	return _boxes[key]


## The one convex shape round the solid pixels of some frames of a strip, all of them together,
## from a frame's top-left corner; `mirrored` for the frames drawn turned about. For a small thing
## of which many fly (an insect, a bat), where one plain shape serves.
static func hull(image: Image, frames: Array[Rect2i], mirrored := false) -> ConvexPolygonShape2D:
	var corners := PackedVector2Array()
	for frame in frames:
		for x in frame.size.x:
			for y in frame.size.y:
				if image.get_pixelv(frame.position + Vector2i(x, y)).a > 0.0:
					for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
						var at := Vector2(x, y) + corner
						if mirrored:
							at.x = frame.size.x - at.x
						corners.append(at)
	var out := ConvexPolygonShape2D.new()
	out.set_point_cloud(corners)
	return out


## Its convex pieces, for what is struck one shape at a time.
func shapes() -> Array[ConvexPolygonShape2D]:
	return _shapes


## Puts its pieces, laid at a place, into a set of shapes.
func lay_into(out: Pieces, at: Transform2D) -> void:
	for shape in _shapes:
		out.add(shape, at)


## Whether a point is in it, laid at a place.
func has_point(at: Transform2D, point: Vector2) -> bool:
	var local := at.affine_inverse() * point
	return outlines.any(func(outline: PackedVector2Array) -> bool:
		return Geometry2D.is_point_in_polygon(local, outline))


## What of this shape is no farther than `reach` from the middle toward `side` (1 right, -1 left),
## and all of it behind.
func cut(reach: float, side: float) -> Drawn:
	var out: Array[PackedVector2Array] = []
	var left := -10000.0 if side > 0.0 else -reach
	var near := _corners(Rect2(left, -10000.0, reach + 10000.0, 20000.0))
	for outline in outlines:
		out.append_array(Geometry2D.intersect_polygons(outline, near))
	return Drawn.new(out)


## Whether it, laid at a place, touches a hitbox.
func meets(hitbox: Touching, at: Transform2D) -> bool:
	if not hitbox.bounds.intersects(at * bounds, true):
		return false
	for shape in _shapes:
		if hitbox.meets(shape, at):
			return true
	return false


## Whether a wizard stood with their feet at a place would touch it, laid at another: asked every
## step of the planner's body.
func stood_in(feet: Vector2, at: Transform2D) -> bool:
	for shape in _shapes:
		if SupposedWizard.stood_in_shape(feet, shape, at):
			return true
	return false


## Whether a wizard standing where the AI asks of `point` would be touched by it, laid at a place.
func would_touch(at: Transform2D, point: Vector2) -> bool:
	if not SupposedWizard.asked_box(at * bounds).grow(1.0).has_point(point):
		return false
	for shape in _shapes:
		if SupposedWizard.would_touch(shape, at, point):
			return true
	return false


## The height of its lowest point, laid at a place.
func foot(at: Transform2D) -> float:
	var low := -INF
	for outline in outlines:
		for corner in outline:
			low = maxf(low, (at * corner).y)
	return low


## The farthest any of it is from the middle.
func radius() -> float:
	var far := 0.0
	for outline in outlines:
		for corner in outline:
			far = maxf(far, corner.length())
	return far


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])


static func _trace(picture: Texture2D) -> Array[PackedVector2Array]:
	var image := picture.get_image()
	# (a frame cut out of an atlas gives its trimmed picture alone, and where that lay in the frame)
	var trimmed := Vector2.ZERO
	if picture is AtlasTexture:
		trimmed = (picture as AtlasTexture).margin.position
	var solid := BitMap.new()
	solid.create_from_image_alpha(image)
	var out: Array[PackedVector2Array] = []
	for outline in solid.opaque_to_polygons(Rect2i(Vector2i.ZERO, image.get_size()), EXACT):
		for piece in Geometry2D.decompose_polygon_in_convex(outline):
			out.append(Transform2D(0.0, trimmed) * piece)
	return out
