class_name OpenGround
extends RefCounted

## What of the ground is open: how far a pool laid on it runs, and whether something solid stands on
## a floor that a ray has found.

## How far a pool's ground may step up or down between two neighboring points, in pixels.
const RUN_STEP_UP := 26.0
const RUN_STEP_DOWN := 34.0


## The ground a pool lies on (oil, mud), read across its width from its middle outward, the way a
## person would walk it: each next point is found a step up or down from the
## last one, so the pool follows a slope or a small step and stops at a wall or at the edge of a
## drop (a platform's end, a cliff, a pit) and does not hang in the air past it,
## or jump down to a floor below. Gives the height of the ground at `samples` points evenly across
## `width` (relative to `origin`), and NAN for the points it did not reach.
static func run(world: World2D, origin: Vector2, width: float,
	samples: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(samples)
	out.fill(NAN)
	var middle := samples / 2
	out[middle] = 0.0
	var here := PhysicsRayQueryParameters2D.create(origin + Vector2(0.0, -RUN_STEP_UP),
		origin + Vector2(0.0, RUN_STEP_DOWN))
	here.collision_mask = 1
	if world.direct_space_state.intersect_ray(here).is_empty():
		# no ground under the middle of it at all (it was cast over open air): a level pool, as wide as it
		# was drawn
		out.fill(0.0)
		return out
	for direction in [-1, 1]:
		var last := origin.y
		var last_x := origin.x
		var i: int = middle + direction
		while i >= 0 and i < samples:
			var x := origin.x + lerpf(-width * 0.5, width * 0.5, float(i) / float(samples - 1))
			# a wall between the last point and this one, a step's height over the ground. (The ray down
			# cannot tell: one that starts inside a solid slab, such as a Stone Wall, passes out of it and
			# finds the floor under it.)
			var across := PhysicsRayQueryParameters2D.create(Vector2(last_x, last - RUN_STEP_UP),
				Vector2(x, last - RUN_STEP_UP), 1)
			if not world.direct_space_state.intersect_ray(across).is_empty():
				break
			var query := PhysicsRayQueryParameters2D.create(Vector2(x, last - RUN_STEP_UP),
				Vector2(x, last + RUN_STEP_DOWN))
			query.collision_mask = 1
			var hit := world.direct_space_state.intersect_ray(query)
			if hit.is_empty():
				break  # a drop, or deep in rock (nothing under it): the pool ends here
			last = hit["position"].y
			last_x = x
			out[i] = last - origin.y
			i += direction
	return out


## Whether something solid stands on a floor that a ray down has found. A ray that starts inside a
## solid slab, such as a tall Stone Wall, passes out of it and finds the floor under it: that floor
## is not open ground.
static func built_over(world: World2D, floor_at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = floor_at + Vector2(0.0, -2.0)
	query.collision_mask = 1
	return not world.direct_space_state.intersect_point(query, 1).is_empty()
