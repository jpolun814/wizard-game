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


## The point just over the ground at a distance sideways from the wizard.
func over_ground(dx: float) -> Vector2:
	var from := Vector2(wizard.global_position.x + dx, wizard.global_position.y - 140.0)
	var ground := SpellTargets.ground_below(wizard.get_world_2d(), from, 420.0)
	return Vector2(from.x, ground.y - 10.0)


## Whether something solid stands over a point, so that what comes from the sky stops short of it.
func covered_at(middle: Vector2) -> bool:
	var top := middle + Vector2(0, -50)
	var query := PhysicsRayQueryParameters2D.create(top + Vector2(0, -240), top)
	query.collision_mask = 1 | 16
	return not wizard.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Whether there is a ceiling over a point that an icicle could hang from.
func ceiling_over(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(point,
		point + Vector2(0.0, -ShapeSpells.ICICLE_REACH))
	query.collision_mask = 1
	var hit := wizard.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["normal"].y > 0.3


## How far it would fall from here before it met ground or a platform.
func drop_below() -> float:
	var from := wizard.global_position
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 2000.0), 1 | 16)
	query.exclude = [wizard.get_rid()]
	var hit := wizard.get_world_2d().direct_space_state.intersect_ray(query)
	return 2000.0 if hit.is_empty() else from.distance_to(hit["position"])


## Whether stepping off that way leads where there is no way to stand and so none back (no fall
## hurts; what lies at the bottom is scored with the place).
func bad_drop(dx: float) -> bool:
	var ground := over_ground(dx)
	if ground.y - wizard.global_position.y <= jump_rise():
		return false
	return wizard.nav != null and not wizard.nav.can_stand(brain.tile_of(ground))


## Whether lava or burning ground lies within `far` past someone, on the side away from here.
func lava_beyond(feet: Vector2, far: float) -> bool:
	var away := signf(feet.x - wizard.global_position.x)
	for k in range(1, int(far / ArenaGen.TILE) + 1):
		if away != 0.0 and brain.danger.lethal_at(Vector2(feet.x + away * k * ArenaGen.TILE,
			feet.y - 6.0)):
			return true
	return false


## Whether what someone stands on is a thing a flame takes from under them (ice over water, lily
## pads).
func on_a_bridge(other: Wizard) -> bool:
	if not wizard.eyes.sees_node(other):  # what carries them is seen with them, or not at all
		return false
	for pond: Pond in wizard.get_tree().get_nodes_in_group("ponds"):
		if pond.carries(other):
			return true
	for pads: LilyPads in wizard.get_tree().get_nodes_in_group("lily_pads"):
		if pads.carries(other):
			return true
	return false


## Whether there is a thicket of thorns along the ground at a point.
func thicket_at(at: Vector2) -> bool:
	for node in brain.notice.bearing_on(&"danger", at):
		if (node is Bramble and not node.line.is_empty()
				and GestureTemplates.bounds(node.line).grow(40.0).has_point(at)):
			return true
	return false


## Whether a body can be walked along the ground to a distance sideways without a wall in the way
## that no jump clears, or a bad drop.
func walkable(dx: float) -> bool:
	var side := signf(dx)
	var x := 32.0
	var height := wizard.global_position.y
	var rise := jump_rise()
	while x <= absf(dx):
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
