class_name WaterPixels
extends RefCounted

## Water drawn from real pixel art (art/fx/water_*.png, made by tools/wizard_parts/water.py in the
## colors of the ponds) instead of shapes filled in with code: a stream
## is a chain of short tiles laid along a path, each turned to the way the path runs, and the
## Geyser's mound is a sprite.

const STREAM := preload("res://art/fx/water_stream.png")
const MOUND := preload("res://art/fx/water_mound.png")
const TILE_LONG := 8.0
const MAX_WIDTH := 48.0
const WIDTHS := 12     # the stream tiles come in widths of 4, 8 ... 48
const FRAMES := 4
const FPS := 10.0
const MOUND_WIDTHS := [24, 48, 72]
const MOUND_TALL := 14.0
const MOUND_RISE := 13.0  # how far over its foot a mound's top row is drawn
const SIDES := 8          # the stretches each side of a column is shaped in

# mound width -> its picture, and [wide, high, narrows] -> the shape of a column
static var _mounds := {}
static var _columns := {}


## How wide a stream asked to be `width` across is drawn: the nearest of the tiles.
static func tile_width(width: float) -> float:
	return float(clampi(roundi(width / 4.0), 1, WIDTHS)) * 4.0


## Lays a stream along a path. `widths` and `alphas` say how wide (pixels across) and how solid it
## is at each point of the path. `both` lights both sides (a column
## of water standing up) and otherwise the upper side is the lit one (a jet flying along).
static func stream(canvas: CanvasItem, points: PackedVector2Array, widths: PackedFloat32Array,
	alphas: PackedFloat32Array, age: float, both := false) -> void:
	if points.size() < 2:
		return
	var frame := int(age * FPS) % FRAMES
	var carried := 0.0
	for k in points.size() - 1:
		var from := points[k]
		var way := points[k + 1] - from
		var length := way.length()
		if length < 0.001:
			continue
		var angle := way.angle()
		var flip := -1.0 if cos(angle) < 0.0 and not both else 1.0
		var along := carried
		while along < length:
			var t := along / length
			var width := lerpf(widths[k], widths[k + 1], t)
			var alpha := lerpf(alphas[k], alphas[k + 1], t)
			var w := tile_width(width)
			var row := int(w / 4.0) - 1 + (WIDTHS if both else 0)
			var source := Rect2(frame * TILE_LONG, row * MAX_WIDTH + (MAX_WIDTH - w) * 0.5, TILE_LONG, w)
			canvas.draw_set_transform((from + way * t).round(), angle, Vector2(1.0, flip))
			canvas.draw_texture_rect_region(STREAM,
				Rect2(Vector2(-TILE_LONG * 0.5 - 1.0, -w * 0.5), Vector2(TILE_LONG + 2.0, w)),
				Rect2(source.position, Vector2(TILE_LONG, w)), Color(1.0, 1.0, 1.0, alpha))
			along += TILE_LONG - 2.0
		carried = along - length
	canvas.draw_set_transform(Vector2.ZERO)


## How wide the mound under a column `wide` across is, `swell` of the way to its burst.
static func mound_for(wide: float, swell: float) -> float:
	return wide * (0.6 + 0.5 * swell) * 1.4


## Water welling up on the ground, standing on `foot`: the size of mound nearest to `width`.
static func mound(canvas: CanvasItem, foot: Vector2, width: float, alpha: float) -> void:
	var picture := _mound_picture(width)
	var size := picture.get_size()
	canvas.draw_texture_rect(picture,
		Rect2((foot + Vector2(-size.x * 0.5, -MOUND_RISE)).round(), size), false,
		Color(1.0, 1.0, 1.0, alpha))


## The shape of a column of water as it is drawn, from its foot: `high` up, `wide` across at the
## foot and `narrows` of that at the top, on the mound it has burst out of. (The ripple along its
## edges and the steps of its tiles move them about a pixel to either side of this.)
static func column(wide: float, high: float, narrows: float) -> Drawn:
	var up := roundf(high)
	var key := [wide, up, narrows]
	if not _columns.has(key):
		var picture := _mound_picture(mound_for(wide, 1.0))
		var corner := Vector2(-picture.get_width() * 0.5, -MOUND_RISE)
		var out := Drawn.of([picture], corner).outlines.duplicate()
		if up > 0.0:
			var left := PackedVector2Array()
			var right := PackedVector2Array()
			for k in SIDES + 1:
				var t := float(k) / SIDES
				var half := column_width(wide, narrows, t) * 0.5
				left.append(Vector2(-half, -up * t))
				right.append(Vector2(half, -up * t))
			right.reverse()
			out.append(left + right)
		_columns[key] = Drawn.new(out)
	return _columns[key]


## How wide such a column is a share `t` of the way up it.
static func column_width(wide: float, narrows: float, t: float) -> float:
	return wide * lerpf(1.0, narrows, t * t)


static func _mound_picture(width: float) -> AtlasTexture:
	var best := 0
	for k in MOUND_WIDTHS.size():
		if absf(MOUND_WIDTHS[k] - width) < absf(MOUND_WIDTHS[best] - width):
			best = k
	var w: int = MOUND_WIDTHS[best]
	if not _mounds.has(w):
		var x := 0
		for k in best:
			x += MOUND_WIDTHS[k]
		var cut := AtlasTexture.new()
		cut.atlas = MOUND
		cut.region = Rect2(x, 0.0, w, MOUND_TALL)
		_mounds[w] = cut
	return _mounds[w]
