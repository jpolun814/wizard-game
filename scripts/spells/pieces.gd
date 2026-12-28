class_name Pieces
extends Touching

## A shape put together of many pieces, each lying where it is: a fire's flames, as they are drawn.
## It is asked like any hitbox (`Touching`).

static var _circles := {}  # a radius in half pixels -> a circle of it, to be kept in a set


## A body's own collision shapes as pieces: a shot of fire is its own flame.
static func of_hitbox(body: Node2D) -> Pieces:
	var hitbox := Touching.of(body)
	var out := Pieces.new()
	for k in hitbox._shapes.size():
		out.add(hitbox._shapes[k], hitbox._places[k])
	return out


## Whether a wizard standing where the AI asks of `point` would be touched by any piece.
func would_touch(point: Vector2) -> bool:
	if not SupposedWizard.asked_box(bounds).grow(1.0).has_point(point):
		return false
	for k in _shapes.size():
		if SupposedWizard.would_touch(_shapes[k], _places[k], point):
			return true
	return false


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
