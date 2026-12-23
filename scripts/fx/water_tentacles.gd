class_name WaterTentacles
extends Node2D

## Tentacles of water standing in a pool on the ground: what the Octopus looks like. Each is one
## whole picture (art/fx/water_tentacle.png) bent along a curve by the engine's Line2D, in the
## ponds' colors and banded by the ponds' own shader, so it is the same water as theirs. Half
## stand behind whoever is in the pool and half in front.

const ART := preload("res://art/fx/water_tentacle.png")
const POOL := preload("res://art/fx/water_pool.png")
const BANDS := preload("res://scripts/terrain/pixel_liquid.gdshader")
const POOL_FRAMES := 4
const SLICE := 8           # the pool is laid in slices this wide, only where there is floor
const POINTS := 18         # points along a tentacle's curve
const LENGTH := 100.0
const SHORT := 70.0        # the ones in front are shorter, so as not to hide who is in the pool
const CURL := 3.0          # radians the tip curls through, give or take CURL_SPREAD
const CURL_SPREAD := 1.3

static var _flipped: Texture2D

var _lines: Array[Line2D] = []
var _pool: Node2D
var _foot := Vector2.ZERO
var _slices: Array = []    # offsets from the pool's middle that have floor under them
var _age := 0.0
var _alpha := 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pool = Node2D.new()
	_pool.z_as_relative = false
	_pool.z_index = 1
	_pool.material = _banded()
	_pool.draw.connect(_draw_pool)
	add_child(_pool)


## Where the pool lies (in the world) and which slices of it have floor.
func lay(foot: Vector2, slices: Array) -> void:
	_foot = foot
	_slices = slices


static func pool_half() -> float:
	return POOL.get_width() / float(POOL_FRAMES) * 0.5


## `arms`: {root (world), front, used, lash, to (world), phase}. `out` is how long a lash takes,
## `sink` runs from 0 to 1 as it all melts back down.
func pose(arms: Array, age: float, out: float, sink: float) -> void:
	_age = age
	_alpha = 1.0 - sink * sink
	_pool.queue_redraw()
	while _lines.size() < arms.size():
		_lines.append(_new_line())
	var rise := ease(clampf(age / 0.45, 0.0, 1.0), 0.5)
	for k in arms.size():
		var arm: Dictionary = arms[k]
		var line := _lines[k]
		var lash: float = arm["lash"]
		# a used arm strikes, draws back and drops into the pool
		var back := clampf((lash - out) / out, 0.0, 1.0) if arm["used"] else 0.0
		var drop := clampf((lash - out * 2.0) / 0.25, 0.0, 1.0) if arm["used"] else 0.0
		line.visible = drop < 1.0
		if not line.visible:
			continue
		line.z_index = 1 if arm["front"] else -1
		var reach := clampf(lash / out, 0.0, 1.0) * (1.0 - back) if arm["used"] else 0.0
		var points := _curve(arm, rise * (1.0 - maxf(sink, drop)), reach)
		line.texture = ART if arm["root"].x >= _foot.x else _mirrored()
		line.points = points
		line.modulate.a = _alpha


func _curve(arm: Dictionary, grown: float, reach: float) -> PackedVector2Array:
	var root: Vector2 = arm["root"]
	var side := 1.0 if root.x >= _foot.x else -1.0
	var phase: float = arm["phase"]
	# no two stand alike: their length, their curl and where their bend lies differ
	var long := (SHORT if arm["front"] else LENGTH) * (0.82 + 0.18 * sin(phase * 2.3))
	var curl := CURL + CURL_SPREAD * sin(phase * 3.7 + _age * 1.1)
	var step := long * maxf(grown, 0.06) / (POINTS - 1)
	var at := root + Vector2(0.0, 4.0)
	var out := PackedVector2Array()
	var target: Vector2 = arm["to"]
	var bend := Vector2(root.x, minf(target.y, root.y) - 30.0)
	for i in POINTS:
		var u := float(i) / (POINTS - 1)
		# a wave running up it, which makes the S of a tentacle
		var sway := sin(_age * 3.4 + phase - u * 5.5) * 0.75 * sin(u * PI)
		var lean := sin(_age * 1.3 + phase * 1.9) * 0.22 + side * 0.3
		var angle := -PI * 0.5 + lean * u + sway + side * curl * u * u * u
		var point := at
		if reach > 0.0:
			var struck := root.lerp(bend, u).lerp(bend.lerp(target, u), u)
			point = point.lerp(struck, reach)
		out.append(to_local(point))
		at += Vector2.from_angle(angle) * step
	return out


func _new_line() -> Line2D:
	var line := Line2D.new()
	line.width = ART.get_height()
	line.texture = ART
	line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.z_as_relative = false
	line.material = _banded()
	line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(line)
	return line


## The same picture with its suckers on the other side, for an arm that curls the other way.
static func _mirrored() -> Texture2D:
	if _flipped == null:
		var image := ART.get_image()
		image.flip_y()
		_flipped = ImageTexture.create_from_image(image)
	return _flipped


func _banded() -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = BANDS
	made.set_shader_parameter("levels", 14.0)
	return made


func _draw_pool() -> void:
	var wide := int(POOL.get_width() / float(POOL_FRAMES))
	var high := POOL.get_height()
	var frame := int(_age * 7.0) % POOL_FRAMES
	var corner := (_pool.to_local(_foot) + Vector2(-wide * 0.5, -high + 4.0)).round()
	for offset: int in _slices:
		var x := offset + wide / 2
		_pool.draw_texture_rect_region(POOL, Rect2(corner + Vector2(x, 0), Vector2(SLICE, high)),
			Rect2(frame * wide + x, 0, SLICE, high), Color(1, 1, 1, _alpha))
