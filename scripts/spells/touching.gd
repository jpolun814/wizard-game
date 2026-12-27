class_name Touching
extends RefCounted

## Whether what is drawn has touched a body: the thing's own shape, the size of its picture, against
## the body's hitbox (its own collision shapes), where both are now. The engine is asked, with
## `Shape2D.collide`: it takes the two places as arguments, so it needs no area and no query of the
## physics space, and it reads a body where it stands this instant (in a replay too). Never a
## distance to a middle, and never a number added for the body.
##
## One of these is a body's hitbox, taken once so that many small shapes (the drops of a jet) can be
## asked about it.

# the heights above the feet at which the AI asks whether a place is dangerous (see `would_touch`):
# 6 px where it looks at a landing (BrainSelf._soft_landing), 10 px in BrainThreat.hazard_at
const ASKED_LOW := 6.0
const ASKED_HIGH := 10.0
const HITBOX := preload("res://scenes/wizard_hitbox.tscn")

# the one circle for whatever is round and of a size of its own (a drop, a spark): see `ball`
static var _ball: CircleShape2D
static var _box: RectangleShape2D  # and the one box: see `box`
static var _sizes := {}  # a size -> the box of it that things keep: see `boxed`
# a wizard's hitbox as its scene has it, and where it lies from the feet
static var _standing: Shape2D
static var _standing_at := Transform2D.IDENTITY

var bounds := Rect2()  # round the whole hitbox, in the world: what is farther off is not asked
var _shapes: Array[Shape2D] = []
var _places: Array[Transform2D] = []


## The body's hitbox as it is now: every collision shape it has that is switched on. A wizard's
## capsule, a creature's box of any size, a flipped one.
static func of(body: Node2D) -> Touching:
	var out := Touching.new()
	var object := body as CollisionObject2D
	if object == null:  # (a thing that only carries its hitbox: see `area`)
		for child: Node in body.get_children():
			if child is CollisionObject2D:
				return of(child)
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


## The hitbox of a wizard stood with their feet at a place: what the AI asks about where it saw one.
static func wizard_at(feet: Vector2) -> Touching:
	var out := Touching.new()
	var shape := _wizard()
	var at := Transform2D(0.0, feet) * _standing_at
	out.bounds = at * shape.get_rect()
	out._shapes.append(shape)
	out._places.append(at)
	return out


## The same asked at once, for whoever asks it of many places (the planner's body, every step).
static func stood_in(feet: Vector2, rect: Rect2) -> bool:
	return stood_in_shape(feet, box(rect.size), Transform2D(0.0, rect.get_center()))


## The same for any shape lying at a place.
static func stood_in_shape(feet: Vector2, shape: Shape2D, at: Transform2D) -> bool:
	var body := _wizard()
	var stood := Transform2D(0.0, feet) * _standing_at
	if not (stood * body.get_rect()).intersects(at * shape.get_rect(), true):
		return false
	return body.collide(stood, shape, at)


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


## `would_touch` for a circle and for a box in the world.
static func would_touch_circle(center: Vector2, radius: float, point: Vector2) -> bool:
	return would_touch(ball(radius), Transform2D(0.0, center), point)


static func would_touch_box(rect: Rect2, point: Vector2) -> bool:
	return would_touch(box(rect.size), Transform2D(0.0, rect.get_center()), point)


## Whether a wizard standing where the AI asks about `point` would be touched by a shape lying at a
## place. A danger is asked of points over the ground, not of bodies, so a wizard's own hitbox is
## stood there: its feet as far under the point as the asker's are.
static func would_touch(shape: Shape2D, at: Transform2D, point: Vector2) -> bool:
	var body := _wizard()
	var feet := Transform2D(0.0, point + Vector2(0.0, ASKED_LOW)) * _standing_at
	var motion := Vector2(0.0, ASKED_HIGH - ASKED_LOW)
	var swept := feet * body.get_rect()
	if not swept.merge(Rect2(swept.position + motion, swept.size)).intersects(at * shape.get_rect(),
			true):
		return false
	return body.collide_with_motion(feet, motion, shape, at, Vector2.ZERO)


## Every point `would_touch` can answer true for, round a thing that lies in `reach`.
static func asked_box(reach: Rect2) -> Rect2:
	var body := _standing_at * _wizard().get_rect()  # (with the feet at the origin)
	return reach.grow_individual(body.end.x, body.end.y + ASKED_HIGH, -body.position.x,
		-body.position.y - ASKED_LOW)


static func _wizard() -> Shape2D:
	if _standing == null:
		var holder: CollisionShape2D = HITBOX.instantiate()
		_standing = holder.shape
		_standing_at = holder.transform
		holder.free()
	return _standing


## The hitbox of a thing drawn as a box of its own (`Drawn.solid_box`), laid in it: asked with
## `meets_area`.
static func boxed(picture: Rect2) -> Area2D:
	var size := picture.size
	if not _sizes.has(size):
		var shape := RectangleShape2D.new()
		shape.size = size
		_sizes[size] = shape
	var out := area(_sizes[size])
	out.position = picture.get_center()
	return out


## Whether the one shape of a thing's own area (`boxed`) touches this hitbox, where the thing is.
func meets_area(thing: Area2D) -> bool:
	return meets((thing.get_child(0) as CollisionShape2D).shape, thing.global_transform)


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
