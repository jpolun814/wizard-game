class_name WalkerShape
extends RefCounted

## The shape of a body that walks the ground: a box with its bottom corners cut off. A square corner
## catches where two stretches of the ground's outline meet, and the walker stands there for good.

const BEVEL := 3.0  # pixels cut off each bottom corner


## A shape of this size, about its middle.
static func of(size: Vector2) -> ConvexPolygonShape2D:
	var half := size * 0.5
	var shape := ConvexPolygonShape2D.new()
	shape.points = PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
		Vector2(half.x, half.y - BEVEL), Vector2(half.x - BEVEL, half.y),
		Vector2(BEVEL - half.x, half.y), Vector2(-half.x, half.y - BEVEL)])
	return shape
