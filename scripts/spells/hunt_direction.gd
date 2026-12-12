class_name HuntDirection
extends Node2D

## What the edge arrow of a Hunter's Mark points at on a person's machine under the dedicated
## server: not the hunted wizard (the server does not send them) but a point far off in the way the
## server said. It is in the "hunts" group like a mark, and goes if the server stops saying.

const FAR := 3000.0  # px: far enough that the way to it is the way the server said
const LAPSE := 0.5  # seconds without word before the arrow goes

var target: Node2D = self  # (what EdgeArrows reads)
var _quiet := 0.0


func _ready() -> void:
	add_to_group("hunts")


## The server said the way: from here, at this angle.
func point(from: Vector2, angle: float) -> void:
	global_position = from + Vector2.from_angle(angle) * FAR
	_quiet = 0.0


func _process(delta: float) -> void:
	_quiet += delta
	if _quiet > LAPSE:
		queue_free()
