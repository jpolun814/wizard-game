class_name RopeLadder
extends Node2D

## A rope or vine hanging from a place above down to the ground, climbed like a ladder (W climbs, S
## goes down, a sideways key or Space lets
## go). Its origin is at its foot, in the middle.

const GRAB_WIDTH := 22.0

var height := 352.0  # from the lower floor up to the upper one
# the picture of what it is made of, tiled down its length: set by whoever hangs it
var texture: Texture2D

var sway := false  # a jungle vine swings a little in the wind
var overhang := 56.0  # how far its picture goes on above the upper floor
var _sprite: Sprite2D
var _t := Dice.looks.randf() * TAU
var _top := Vector2.ZERO
var _bottom := Vector2.ZERO


func _ready() -> void:
	add_to_group("climbables")
	z_index = 1
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sprite.region_enabled = true
	sprite.region_rect = Rect2(0, 0, texture.get_width(), height + overhang)
	sprite.centered = false
	sprite.position = Vector2(-texture.get_width() * 0.5, -height - overhang)
	add_child(sprite)
	_sprite = sprite
	set_process(sway)
	# the climber lets go with their feet just over the upper floor
	_top = global_position + Vector2(0, -height - 24.0)
	_bottom = global_position


func _process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_process_body(delta)
	PerfTimer.end(&"scenery")


## The body of _process (the wrapper above times it for the performance recorder).
func _process_body(delta: float) -> void:
	_t += delta
	_sprite.skew = sin(_t * 0.9) * 0.025  # the picture hangs from its top, so the foot of it swings


## True when a point (the climber's hands) is on the ladder: close enough across, and between its
## top and the lower floor.
func can_grab(point: Vector2) -> bool:
	return (absf(point.x - _top.x) <= GRAB_WIDTH and point.y >= _top.y - 4.0 and point.y <= _bottom.y
		+ 12.0)


func vine_x() -> float:
	return _top.x
