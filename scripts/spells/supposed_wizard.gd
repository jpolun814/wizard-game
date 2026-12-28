class_name SupposedWizard
extends RefCounted

## A wizard supposed to stand somewhere, where none need be: what the AI and its planner ask of a
## place, and every `danger_at`. The hitbox is the wizard's own shape as its scene has it (or a
## bear's or a golem's), stood with its feet there. What meets a body that is really there is
## `Touching`.

# the heights above the feet at which the AI asks whether a place is dangerous (see `would_touch`):
# 6 px where it looks at a landing (BrainSelf._soft_landing), 10 px in BrainThreat.hazard_at
const ASKED_LOW := 6.0
const ASKED_HIGH := 10.0
const HITBOX := preload("res://scenes/wizard_hitbox.tscn")

# a wizard's hitbox as its scene has it, and where it lies from the feet
static var _standing: Shape2D
static var _standing_at := Transform2D.IDENTITY


## The hitbox of a wizard stood with their feet at a place: what the AI asks about where it saw one.
## `form` is the body it was seen to have (see FormBody).
static func wizard_at(feet: Vector2, form := "") -> Touching:
	var out := Pieces.new()
	var shape := _wizard() if form == "" else FormBody.shape(form)
	var at := Transform2D(0.0, feet) * (_standing_at if form == ""
		else Transform2D(0.0, FormBody.place(form)))
	out.add(shape, at)
	return out


## The same asked at once, for whoever asks it of many places (the planner's body, every step).
static func stood_in(feet: Vector2, rect: Rect2) -> bool:
	return stood_in_shape(feet, Touching.box(rect.size), Transform2D(0.0, rect.get_center()))


## The same for any shape lying at a place.
static func stood_in_shape(feet: Vector2, shape: Shape2D, at: Transform2D) -> bool:
	var body := _wizard()
	var stood := Transform2D(0.0, feet) * _standing_at
	if not (stood * body.get_rect()).intersects(at * shape.get_rect(), true):
		return false
	return body.collide(stood, shape, at)


## `would_touch` for a circle and for a box in the world.
static func would_touch_circle(center: Vector2, radius: float, point: Vector2) -> bool:
	return would_touch(Touching.ball(radius), Transform2D(0.0, center), point)


static func would_touch_box(rect: Rect2, point: Vector2) -> bool:
	return would_touch(Touching.box(rect.size), Transform2D(0.0, rect.get_center()), point)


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
	var box := _wizard().get_rect()  # (first: it is what reads where the shape lies)
	var body := _standing_at * box  # (with the feet at the origin)
	return reach.grow_individual(body.end.x, body.end.y + ASKED_HIGH, -body.position.x,
		-body.position.y - ASKED_LOW)


## The shape of a wizard's own body, as its scene has it.
static func standing_shape() -> Shape2D:
	return _wizard()


static func _wizard() -> Shape2D:
	if _standing == null:
		var holder: CollisionShape2D = HITBOX.instantiate()
		_standing = holder.shape
		_standing_at = holder.transform
		holder.free()
	return _standing
