class_name Sight
extends RefCounted

## Whether one thing can be made out from another: the one measure of what is covered, asked by the
## screen's rules (the smoke veil), the brains' eyes, the creatures, the spells that need to see
## their mark, and the dedicated server. (A blow of the body needs no sight.) (Whether stone stands between is another question,
## and whoever needs it asks the ground itself.)

# how far apart the points of a covered body are asked: the openings in a strand of kelp are up to
# 9 px across (art/props/kelp.png), and every one of 4 px or more is found
const FILL := 4


## True when what is at one point cannot be made out from another: more smoke lies between than
## sight goes through, or too little of it shows through everything drawn over it (a cloud, kelp,
## the dark of an eclipse). `looker` is who is looking (null when it is not known): their own
## Darkvision widens what is close to them, as it does on a person's screen (see Eclipse), and
## nobody else's does. `z` is the drawing order of what is looked at (a wizard's unless said): a
## picture covers only what is drawn under it. `covers` are the pictures to ask, for a caller that
## has already left out those nowhere near (see any_of_body); null asks them all.
static func blocked(tree: SceneTree, from: Vector2, to: Vector2, looker: Node,
	z := 0, covers: Variant = null) -> bool:
	if smoke_between(tree.get_nodes_in_group("smoke_plumes"), from, to) > SmokePlume.DEPTH:
		return true
	var through := 1.0
	for cover: Node2D in (tree.get_nodes_in_group("covers") if covers == null else covers):
		if cover.z_index > z:
			through *= cover.lets_through(to)
			if through < Eyes.SEEN_UNLIT:
				return true
	for eclipse: Eclipse in tree.get_nodes_in_group("eclipses"):
		through *= eclipse.lets_through(to, from, Eclipse.sees(tree, looker))
	return through < Eyes.SEEN_UNLIT


## How much smoke lies on the line from one point to another, of all the plumes and banks together
## (the group "smoke_plumes"): what a person's screen is hazed by too (SmokeVeil).
static func smoke_between(plumes: Array, from: Vector2, to: Vector2) -> float:
	var smoke := 0.0
	for plume: Node2D in plumes:
		smoke += plume.smoke_along(from, to)
	return smoke


## True when `shows` says so of any point of a body. It is asked, as `shows(point, covers)`, of the
## middle first, then of the head, the feet and the two sides of its hitbox, a pixel inside it, and
## only when all of those are covered of the rest, every FILL pixels: it stops at the first point
## that shows. `covers` are the pictures that come near the body at all. The rest is looked over for
## the gaps in them: with none near, what hides the five points (smoke, the dark) has hidden it.
static func any_of_body(body: Node2D, shows: Callable) -> bool:
	var middle := SpellTargets.center_of(body)
	var hitboxes: Array[CollisionShape2D] = []
	var box := Rect2(middle, Vector2.ZERO)
	for child in body.get_children():
		var hitbox := child as CollisionShape2D
		if hitbox != null and not hitbox.disabled and hitbox.shape != null:
			hitboxes.append(hitbox)
			box = box.merge(hitbox.global_transform * hitbox.shape.get_rect())
	var covers := body.get_tree().get_nodes_in_group("covers").filter(
		func(cover: Node2D) -> bool: return cover.drawn_box().intersects(box, true))
	if shows.call(middle, covers):
		return true
	for hitbox in hitboxes:
		var rect := hitbox.shape.get_rect().grow(-1.0)
		var at := rect.get_center()
		for end: Vector2 in [Vector2(at.x, rect.position.y), Vector2(at.x, rect.end.y),
			Vector2(rect.position.x, at.y), Vector2(rect.end.x, at.y)]:
			if shows.call(hitbox.global_transform * end, covers):
				return true
	if covers.is_empty():
		return false
	for hitbox in hitboxes:
		var rect := hitbox.shape.get_rect()
		for y in range(FILL / 2, int(rect.size.y), FILL):
			for x in range(FILL / 2, int(rect.size.x), FILL):
				var local := rect.position + Vector2(x, y)
				if (_inside(hitbox.shape, local)
						and shows.call(hitbox.global_transform * local, covers)):
					return true
	return false


## True when a point of a hitbox's own space is in the shape, not just in the box round it.
static func _inside(shape: Shape2D, point: Vector2) -> bool:
	if shape is CapsuleShape2D:
		var capsule := shape as CapsuleShape2D
		var spine := capsule.height * 0.5 - capsule.radius
		return point.distance_to(Vector2(0.0, clampf(point.y, -spine, spine))) <= capsule.radius
	if shape is ConvexPolygonShape2D:
		return Geometry2D.is_point_in_polygon(point, (shape as ConvexPolygonShape2D).points)
	return shape.get_rect().has_point(point)


## True when none of a body can be made out (any_of_body).
static func body_hidden(tree: SceneTree, from: Vector2, body: Node2D, looker: Node) -> bool:
	return not any_of_body(body, func(point: Vector2, covers: Array) -> bool:
		return not blocked(tree, from, point, looker, body.z_index, covers))
