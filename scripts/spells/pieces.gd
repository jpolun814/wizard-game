class_name Pieces
extends Touching

## A shape put together of many pieces, each lying where it is: a fire's flames, as they are drawn.
## It is asked like any hitbox (`Touching`).

static var _circles := {}  # a radius in half pixels -> a circle of it, to be kept in a set


## Each of its pieces by itself.
func parts() -> Array[Pieces]:
	var out: Array[Pieces] = []
	for k in _shapes.size():
		var one := Pieces.new()
		one.add(_shapes[k], _places[k])
		out.append(one)
	return out


func add(shape: Shape2D, at: Transform2D) -> void:
	_add(shape, at)


## The same for a round piece.
func add_circle(center: Vector2, radius: float) -> void:
	var half := maxi(1, roundi(radius * 2.0))
	if not _circles.has(half):
		var circle := CircleShape2D.new()
		circle.radius = half * 0.5
		_circles[half] = circle
	_add(_circles[half], Transform2D(0.0, center))
