class_name LightShaft
extends Sprite2D

## A slanting shaft of pale light falling through the jungle canopy, which breathes slowly brighter
## and dimmer. Only seen.

var phase := 0.0
var _t := 0.0


func _ready() -> void:
	texture = Fx.tex("light_01")
	material = Fx.additive()
	# Sit behind the trees and horizon ground as a broad soft mist glow instead of foreground bars.
	z_index = -13
	rotation = 0.22
	scale = Vector2(1.8, 3.8)
	modulate = Color(0.75, 1.0, 0.7, 0.055)


func _process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_process_body(delta)
	PerfTimer.end(&"scenery")


## The body of _process (the wrapper above times it for the performance recorder).
func _process_body(delta: float) -> void:
	_t += delta
	modulate.a = 0.1 + 0.07 * sin(_t * 0.5 + phase)
