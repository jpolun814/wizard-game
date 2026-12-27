class_name BodyShares
extends RefCounted

## The points a body is looked for at, each with how much of it the pictures drawn over it let
## through. That is a fact about the body and not about who looks, so it is worked out once and
## every looker goes through the same list (see Sight.any_of_body). It holds for one physics tick
## and one place of the body, is kept on the body itself, so it goes when the body does, and holds
## no node.

# how far apart the points of a covered body are asked: the openings in a strand of kelp are up to
# 9 px across (art/props/kelp.png), and every one of 4 px or more is found
const FILL := 4
const KEPT := &"body_shares"  # the body's metadata

## The middle, head, feet and sides of the hitbox, a pixel inside it: each as [point, share]. Those
## no one could make out are left out.
var ends: Array = []

var _stamp: Array  # the tick and the place this is true of
var _box: Rect2  # round the whole body
var _near := false  # a picture comes near it
var _rest: Variant = null  # the other points, once someone has needed them


## The points of a body as it stands now.
static func of(body: Node2D) -> BodyShares:
	var stamp := [Engine.get_physics_frames(), SpellTargets.center_of(body), body.z_index]
	for hitbox in _hitboxes(body):
		stamp.append(hitbox.global_transform)
		stamp.append(hitbox.shape)
	if body.has_meta(KEPT):
		var kept: BodyShares = body.get_meta(KEPT)
		if kept._stamp == stamp:
			return kept
	var made := BodyShares.new()
	made._stamp = stamp
	made._find_ends(body)
	body.set_meta(KEPT, made)
	return made


## The rest of the body, every FILL pixels, to be looked over for the gaps in a picture: with none
## near, what hides the five points (smoke, the dark) has hidden it all.
func rest(body: Node2D) -> Array:
	if _rest != null:
		return _rest
	var found: Array = []
	if _near:
		var covers := _covers(body)
		for hitbox in _hitboxes(body):
			var rect := hitbox.shape.get_rect()
			for y in range(FILL / 2, int(rect.size.y), FILL):
				for x in range(FILL / 2, int(rect.size.x), FILL):
					var local := rect.position + Vector2(x, y)
					if _inside(hitbox.shape, local):
						_add(found, covers, hitbox.global_transform * local, body.z_index)
	_rest = found
	return found


func _find_ends(body: Node2D) -> void:
	var middle := SpellTargets.center_of(body)
	var hitboxes := _hitboxes(body)
	_box = box_of(body)
	var covers := _covers(body)
	_near = not covers.is_empty()
	_add(ends, covers, middle, body.z_index)
	for hitbox in hitboxes:
		var rect := hitbox.shape.get_rect().grow(-1.0)
		var at := rect.get_center()
		for end: Vector2 in [Vector2(at.x, rect.position.y), Vector2(at.x, rect.end.y),
			Vector2(rect.position.x, at.y), Vector2(rect.end.x, at.y)]:
			_add(ends, covers, hitbox.global_transform * end, body.z_index)


## The box round the middle and the hitboxes of a body as it stands: every point it is looked for at
## is in it.
static func box_of(body: Node2D) -> Rect2:
	var box := Rect2(SpellTargets.center_of(body), Vector2.ZERO)
	for hitbox in _hitboxes(body):
		box = box.merge(hitbox.global_transform * hitbox.shape.get_rect())
	return box


## The pictures that come near the body at all.
func _covers(body: Node2D) -> Array:
	return body.get_tree().get_nodes_in_group("covers").filter(
		func(cover: Node2D) -> bool: return cover.drawn_box().intersects(_box, true))


## Takes a point into a list, unless the pictures leave too little of it for anyone.
static func _add(list: Array, covers: Array, point: Vector2, z: int) -> void:
	var through := Sight.shown_through(covers, point, z)
	if through >= Eyes.SEEN_UNLIT:
		list.append([point, through])


static func _hitboxes(body: Node2D) -> Array[CollisionShape2D]:
	var hitboxes: Array[CollisionShape2D] = []
	for child in body.get_children():
		var hitbox := child as CollisionShape2D
		if hitbox != null and not hitbox.disabled and hitbox.shape != null:
			hitboxes.append(hitbox)
	return hitboxes


## True when a point of a hitbox's own space is in the shape, not just in the box round it.
static func _inside(shape: Shape2D, point: Vector2) -> bool:
	if shape is CapsuleShape2D:
		var capsule := shape as CapsuleShape2D
		var spine := capsule.height * 0.5 - capsule.radius
		return point.distance_to(Vector2(0.0, clampf(point.y, -spine, spine))) <= capsule.radius
	if shape is ConvexPolygonShape2D:
		return Geometry2D.is_point_in_polygon(point, (shape as ConvexPolygonShape2D).points)
	return shape.get_rect().has_point(point)
