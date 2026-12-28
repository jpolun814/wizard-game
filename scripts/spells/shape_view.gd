class_name ShapeView
extends RefCounted

## Passive debug-view holder for a Shape2D so it can be seen with "Visible Collision Shapes".
## The Area2D monitors nothing and is never queried by physics (see Touching for collision checks).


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
