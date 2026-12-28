class_name Touching
extends RefCounted

## Whether what is drawn has touched a body: the thing's own shape, the size of its picture, against
## the body's hitbox (its own collision shapes), where both are now. The engine is asked, with
## `Shape2D.collide`: it takes the two places as arguments, so it needs no area and no query of the
## physics space, and it reads a body where it stands this instant (in a replay too). Never a
## distance to a middle, and never a number added for the body.
##
## One of these is a body's hitbox, taken once so that many small shapes (the drops of a jet) can be
## asked about it. A wizard only supposed to stand somewhere is `SupposedWizard`.

# the one circle for whatever is round and of a size of its own (a drop, a spark): see `ball`
static var _ball: CircleShape2D
static var _box: RectangleShape2D  # and the one box: see `box`

var bounds := Rect2()  # round the whole hitbox, in the world: what is farther off is not asked
var _shapes: Array[Shape2D] = []
var _places: Array[Transform2D] = []


## The body's hitbox as it is now: every collision shape it has that is switched on. A wizard's
## capsule, a creature's box of any size, a flipped one.
static func of(body: Node2D) -> Touching:
	var out := Touching.new()
	var object := body as CollisionObject2D
	if object == null:  # (a thing that only carries its hitbox: see `area`; a decoy, the shape alone)
		for child: Node in body.get_children():
			if child is CollisionObject2D:
				return of(child)
			if child is CollisionShape2D and not child.disabled:
				out._add(child.shape, child.global_transform)
		return out
	for owner: int in object.get_shape_owners():
		if object.is_shape_owner_disabled(owner):
			continue
		var at := object.global_transform * object.shape_owner_get_transform(owner)
		for k: int in object.shape_owner_get_shape_count(owner):
			var shape := object.shape_owner_get_shape(owner, k)
			out._add(shape, at)
	return out


func _add(shape: Shape2D, at: Transform2D) -> void:
	var box := at * shape.get_rect()
	bounds = box if _shapes.is_empty() else bounds.merge(box)
	_shapes.append(shape)
	_places.append(at)


## Whether a shape lying at a place touches this hitbox.
func meets(shape: Shape2D, at: Transform2D) -> bool:
	if not bounds.intersects(at * shape.get_rect(), true):
		return false
	for k in _shapes.size():
		if shape.collide(at, _shapes[k], _places[k]):
			return true
	return false


## Whether any shape of another set of them (a body's hitbox, a fire's flames) touches this one.
func meets_any(other: Touching) -> bool:
	if not bounds.intersects(other.bounds, true):
		return false
	for k in other._shapes.size():
		if meets(other._shapes[k], other._places[k]):
			return true
	return false


## The same for a circle: a drop or a spark, of which there are many.
func meets_circle(center: Vector2, radius: float) -> bool:
	if center.distance_squared_to(center.clamp(bounds.position, bounds.end)) > radius * radius:
		return false
	return meets(ball(radius), Transform2D(0.0, center))


## The same for a box in the world, square to it.
func meets_box(rect: Rect2) -> bool:
	if not bounds.intersects(rect, true):
		return false
	return meets(box(rect.size), Transform2D(0.0, rect.get_center()))


## The box of a column that stands on a foot, `wide` across and `high` up (an Updraft, a Geyser).
static func column(foot: Vector2, wide: float, high: float) -> Rect2:
	return Rect2(foot.x - wide * 0.5, foot.y - high, wide, high)


## Whether a shape lying at a place touches a body's hitbox.
static func touches(shape: Shape2D, at: Transform2D, body: Node2D) -> bool:
	return of(body).meets(shape, at)


## The same for a shape that moves by `motion` from there (a dash).
static func sweeps(shape: Shape2D, at: Transform2D, motion: Vector2, body: Node2D) -> bool:
	var hitbox := of(body)
	for k in hitbox._shapes.size():
		if shape.collide_with_motion(at, motion, hitbox._shapes[k], hitbox._places[k], Vector2.ZERO):
			return true
	return false


## Every body a spell can reach that a shape lying at a place touches.
static func touched(tree: SceneTree, shape: Shape2D, at: Transform2D) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for body: Node2D in SpellTargets.all(tree):
		if touches(shape, at, body):
			out.append(body)
	return out


## Whether this hitbox, carried by `motion` from where it is, meets a body's: a dash of the body.
func passes(motion: Vector2, body: Node2D) -> bool:
	for k in _shapes.size():
		if sweeps(_shapes[k], _places[k], motion, body):
			return true
	return false


## A circle of a size, to ask with at once: it is the same one every time, set to the size.
static func ball(radius: float) -> CircleShape2D:
	if _ball == null:  # (made when first asked for, not as the script is loaded)
		_ball = CircleShape2D.new()
	_ball.radius = radius
	return _ball


## A box of a size, to ask with at once, as `ball` is.
static func box(size: Vector2) -> RectangleShape2D:
	if _box == null:
		_box = RectangleShape2D.new()
	_box.size = size
	return _box


## A thing that is drawn as its own object carries its hitbox, to be seen with "Visible Collision
## Shapes". The area watches nothing and nothing finds it: the engine is asked about its shape.
static func area(shape: Shape2D) -> Area2D:
	var out := Area2D.new()
	out.collision_layer = 0
	out.collision_mask = 0
	out.monitoring = false
	out.monitorable = false
	var holder := CollisionShape2D.new()
	holder.shape = shape
	out.add_child(holder)
	return out
