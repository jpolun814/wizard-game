class_name MenuSign
extends Control

## A sign, as a picture in ink: drawn whole, or drawn out stroke by stroke again and again to show
## how. It is laid in whole pixels on the grid of the book's own
## art (`PixelInk`; `cell` is the size of one, which the menu sets to the pixel of the book it is
## drawn on), as the strokes on a spell's page are.

var gesture := ""
var animated := false
var cell := Spellbook.CELL   # screen pixels to one pixel of the art
var hover := 0.0             # 0..1: how brightly the hovered choice's sign kindles
var tint := Menu.GLOW        # the school color for hover glow and animated pen halo
var _clock := 0.0
var _pulse := 0.0
var _flare := 0.0

func restart() -> void:
	_clock = 0.0
	queue_redraw()

func flare() -> void:
	_flare = 1.0

func _process(delta: float) -> void:
	if animated and visible:
		_clock += delta
		queue_redraw()
	if hover > 0.01 and visible:
		_pulse += delta
		queue_redraw()
	if _flare > 0.0:
		_flare = maxf(_flare - delta * 2.0, 0.0)
		queue_redraw()

func _draw() -> void:
	var points := (PackedVector2Array(Menu.SHAPES[gesture]) if Menu.SHAPES.has(gesture)
			else GestureTemplates.preview_points(gesture))
	if points.size() < 2:
		return
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points:
		box = box.expand(point)
	var fit := minf(size.x * 0.84 / maxf(box.size.x, 1.0), size.y * 0.84 / maxf(box.size.y, 1.0))
	var fitted := PackedVector2Array()
	for point in points:
		fitted.append((point - box.get_center()) * fit + size * 0.5)
	var shown := fitted
	var head := fitted[fitted.size() - 1]
	if animated:
		# drawn out over two seconds, held a moment, then again
		var share := clampf(fposmod(_clock, 3.2) / 2.2, 0.0, 1.0)
		shown = _part(fitted, share)
		head = shown[shown.size() - 1]
	if shown.size() >= 2:
		var line := PixelInk.along(shown, cell)
		if hover > 0.01:
			var beat := 0.8 + 0.2 * sin(_pulse * 5.0)
			var glow_a := hover * beat
			var halo_in := PixelInk.bleed(line)
			PixelInk.fill(self, PixelInk.bleed(halo_in), cell, Color(tint, glow_a * 0.28), halo_in)
			PixelInk.fill(self, halo_in, cell, Color(tint, glow_a * 0.65), line)
			PixelInk.fill(self, line, cell, Color(Menu.INK, 0.82).lerp(
				Color(tint.lightened(0.45), 1.0), hover * 0.65))
		else:
			if animated:
				# the drawn-out sign is a cell broader
				PixelInk.fill(self, PixelInk.bleed(line), cell, Color(tint, 0.32))
			PixelInk.fill(self, line, cell, Color(Menu.INK, 0.82))
	if animated:
		# the pen: a luminous ember of the hovered choice's school color
		var dot := PixelInk.block(head, 1, cell)
		var ring := PixelInk.bleed(dot)
		PixelInk.fill(self, PixelInk.bleed(ring), cell, Color(tint, 0.28), ring)
		PixelInk.fill(self, ring, cell, Color(tint, 0.62), dot)
		PixelInk.fill(self, dot, cell, Color(1.0, 0.96, 0.78, 0.95))
	if _flare > 0.0:
		var whole := PixelInk.along(fitted, cell)
		var halo := PixelInk.bleed(whole)
		PixelInk.fill(self, PixelInk.bleed(halo), cell, Color(Menu.GLOW, _flare * 0.35), halo)
		PixelInk.fill(self, halo, cell, Color(Menu.GLOW, _flare * 0.8), whole)
		PixelInk.fill(self, whole, cell, Color(1.0, 0.95, 0.75, _flare))

## The first share of a line, by its length.
static func _part(line: PackedVector2Array, share: float) -> PackedVector2Array:
	var left := StrokeMeasure.length(line) * share
	var out := PackedVector2Array([line[0]])
	for k in range(1, line.size()):
		var step := line[k - 1].distance_to(line[k])
		if step >= left:
			out.append(line[k - 1].lerp(line[k], left / maxf(step, 0.001)))
			return out
		out.append(line[k])
		left -= step
	return out
