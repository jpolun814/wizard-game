class_name Fist
extends RefCounted

## What a blow of the body reaches (a punch, a bear's claws, a golem's fists): a box from the middle
## of the striker's hitbox forward by the blow's reach. It meets whoever's hitbox it touches, seen
## or not, and it ends at the first stone, asked as a beam asks it (`Beam.to_stone`).
##
## A blow's `height` is how far apart in height the middles of two wizards may be and still be
## struck; the box is that less half a wizard. It is one box, whoever it meets: a tall body is met
## wherever the box meets it.


## Whether a blow of one who stands at `feet`, turned to `facing` (1 or -1), meets a hitbox.
static func meets(world: World2D, feet: Vector2, facing: float, reach: float, height: float,
	hitbox: Touching) -> bool:
	var own := Touching.wizard_at(feet).bounds
	var middle := own.get_center()
	var half := height - own.size.y * 0.5
	if not hitbox.meets_box(_box(middle, facing, reach, half)):
		return false
	var open := Beam.to_stone(world, middle, Vector2(facing, 0.0), reach)
	return open >= reach or hitbox.meets_box(_box(middle, facing, open, half))


## Everyone but the striker whom their blow meets, the way their body is turned.
static func struck(by: Wizard, reach: float, height: float) -> Array[Node2D]:
	var out: Array[Node2D] = []
	var world := by.get_world_2d()
	var way := WizardStance.turned(by)
	for body: Node2D in SpellTargets.all(by.get_tree()):
		if body != by and meets(world, by.global_position, way, reach, height, Touching.of(body)):
			out.append(body)
	return out


static func _box(middle: Vector2, facing: float, reach: float, half: float) -> Rect2:
	var long := maxf(reach, 1.0)  # (stone against the striker: still where their own body is)
	return Rect2(minf(middle.x, middle.x + facing * long), middle.y - half, long, half * 2.0)
