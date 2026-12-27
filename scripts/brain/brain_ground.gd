class_name BrainGround
extends RefCounted

## What the ground and the roof are like about a place: plain looks at the world's geometry, which
## every score that cares about terrain asks.


var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## How high a jump goes, in pixels. A drop deeper than this is not got back up by one.
func jump_rise() -> float:
	return Wizard.JUMP_VELOCITY * Wizard.JUMP_VELOCITY / (2.0 * wizard.gravity)


## A line along the ground or up a wall, as far as the screen shows it and no farther: a person sees
## the ground only where it is on the screen (docs/handoff/28_server_bot_audit.md, R50 to R54, R93).
## The hit as the physics gives it, or an empty one when nothing solid is seen along it. The line
## starts at `from` (moved to the screen's edge when it lies beyond) and ends at `to` or where the
## screen ends.
func look_along(from: Vector2, to: Vector2, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var view := wizard.eyes.rect()
	var start := from.clamp(view.position, view.end)
	var end := to.clamp(view.position, view.end)
	if start.is_equal_approx(end):
		return {}
	var query := PhysicsRayQueryParameters2D.create(start, end, mask)
	query.exclude = exclude
	return wizard.get_world_2d().direct_space_state.intersect_ray(query)


## The point just over the ground at a distance sideways from the wizard (where the screen ends, the
## ground of the last column it shows; where it sees none, the foot of the screen).
func over_ground(dx: float) -> Vector2:
	var from := Vector2(wizard.global_position.x + dx, wizard.global_position.y - 140.0)
	var seen := wizard.eyes.rect()
	var column := clampf(from.x, seen.position.x, seen.end.x)
	var down := Vector2(column, clampf(from.y, seen.position.y, seen.end.y))
	var hit := look_along(down, down + Vector2(0.0, 420.0), 1 | 16)
	var ground_y: float = hit["position"].y if not hit.is_empty() else minf(down.y + 420.0, seen.end.y)
	return Vector2(from.x, ground_y - 10.0)


## How far over the middle of a body the first of each kind of solid thing is: "rock", and under it
## "platforms" and the "leaves" of a great tree (a kind is left out where there is none on the
## screen). See `falls_on`.
func overhead(middle: Vector2) -> Dictionary:
	var over := {}
	if not wizard.eyes.on_screen(middle):
		return over
	var top := Vector2(middle.x, wizard.eyes.rect().position.y)
	var passed: Array[RID] = []
	while not over.has("rock"):
		var hit := look_along(middle, top, 1 | 16, passed)
		if hit.is_empty():
			break
		var body: CollisionObject2D = hit["collider"]
		var kind := "platforms"
		if body.collision_layer & 1:
			kind = "rock"
		elif body.is_in_group("canopy"):
			kind = "leaves"
		if not over.has(kind):
			over[kind] = middle.y - hit["position"].y
		passed.append(hit["rid"])
	return over


## Whether what strikes from overhead (`strikes` "sky") comes down on a body with this over it (see
## `overhead`): it begins some way over them, so what is solid higher up does not stop it, but a
## spell that comes down out of the rock is stopped by a platform between.
static func falls_on(does: Dictionary, over: Dictionary) -> bool:
	var begins: float = does["begins"]
	for kind: String in over:
		var clear := begins + (0.0 if kind == "rock" else float(does.get("from_rock", 0.0)))
		if over[kind] < clear and not kind in does.get("passes", []):
			return false
	return true


## Whether what stands at these feet stands on what can be dug, the rock or a ridge of the peaks,
## not on a bough or a plank over it (a Sinkhole drawn there opens below them). The first thing met
## from just over the feet down, over the depth of a plank's wood; with nothing there, the rock is
## taken to be under them.
func on_rock(feet: Vector2) -> bool:
	var depth := Vector2(0.0, SpellTargets.IN_WOOD)
	var hit := look_along(feet - depth, feet + depth, SpellTargets.STANDS)
	if hit.is_empty():
		return true
	var body: CollisionObject2D = hit["collider"]
	return body.collision_layer & 1 != 0 or body.get_parent() is MountainRidges


## Whether there is a ceiling over a point that an icicle could hang from.
func ceiling_over(point: Vector2) -> bool:
	if not wizard.eyes.on_screen(point):
		return false
	var hit := look_along(point, point + Vector2(0.0, -ShapeSpells.ICICLE_REACH), 1)
	return not hit.is_empty() and hit["normal"].y > 0.3


## How far it would fall from here before it met ground or a platform.
func drop_below() -> float:
	var from := wizard.global_position
	var hit := look_along(from, from + Vector2(0.0, 2000.0), 1 | 16, [wizard.get_rid()])
	return 2000.0 if hit.is_empty() else from.distance_to(hit["position"])


## Whether stepping off that way leads where there is no way to stand and so none back (no fall
## hurts; what lies at the bottom is scored with the place).
func bad_drop(dx: float) -> bool:
	var ground := over_ground(dx)
	if ground.y - wizard.global_position.y <= jump_rise():
		return false
	return wizard.nav != null and not wizard.nav.can_stand(brain.tile_of(ground))


## Whether what someone stands on is a thing a flame takes from under them (ice over water, lily
## pads). A flame's throw asks it at every place weighed, and within a frame the answer stands,
## as what it has worked out about places does (`BrainNotice.worked`).
func on_a_bridge(other: Wizard) -> bool:
	var worked: Dictionary = brain.notice.worked()
	var bridged: Dictionary = worked.get_or_add("bridged", {})
	if not bridged.has(other):
		bridged[other] = _carried(other)
	return bridged[other]


func _carried(other: Wizard) -> bool:
	# what carries them is seen with them, or not at all
	if brain.sight.is_lure(other) or not wizard.eyes.sees_node(other):
		return false
	for pond: Pond in wizard.get_tree().get_nodes_in_group("ponds"):
		if pond.carries(other):
			return true
	for pads: LilyPads in wizard.get_tree().get_nodes_in_group("lily_pads"):
		if pads.carries(other):
			return true
	return false


## Whether there is a thicket of thorns along the ground at a point.
func thicket_at(at: Vector2, wider := 0.0) -> bool:
	var worked: Dictionary = brain.notice.worked()
	if not worked.has("thickets"):
		worked["thickets"] = _thickets()
	for box: Rect2 in worked["thickets"]:
		if box.grow_individual(wider, 0.0, wider, 0.0).has_point(at):
			return true
	return false


## Where the thickets it knows of are. A flame's throw asks at every place weighed, and every thing
## that harms was gone through for each: they are picked out once, for as long as what it has seen
## stands.
func _thickets() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for node in brain.notice.bearing_on(&"danger", Vector2.ZERO):
		if node is Bramble and not node.line.is_empty():
			boxes.append(GestureTemplates.bounds(node.line).grow(40.0))
	return boxes


## Whether a body can be walked along the ground to a distance sideways without a wall in the way
## that no jump clears, or a bad drop.
func walkable(dx: float) -> bool:
	var side := signf(dx)
	var x := 32.0
	var height := wizard.global_position.y
	var rise := jump_rise()
	while x <= absf(dx):
		var abeam := Vector2(wizard.global_position.x + side * x, wizard.global_position.y)
		if not wizard.eyes.on_screen(abeam):
			break  # (what lies past the screen is not seen: nothing there is known to bar the way)
		var spot := over_ground(side * x)
		if height - spot.y > rise or (spot.y - height > jump_rise() and bad_drop(side * x)):
			return false
		# (a jump's height up: what is solid there is not got over)
		var over := Vector2(wizard.global_position.x + side * (x - 32.0), height - rise)
		if not brain.danger.clear_line(over, Vector2(wizard.global_position.x + side * x, over.y)):
			return false
		height = spot.y + 10.0
		x += 32.0
	return true
