class_name OpenGround
extends RefCounted

## What of the ground is open: how far a pool laid on it runs, and whether something solid stands on
## a floor that a ray has found.

## How far a pool's ground may step up or down between two neighboring points, in pixels.
const RUN_STEP_UP := 26.0
const RUN_STEP_DOWN := 34.0
## How far apart the points are that a look ahead for a wall walks.
const WALL_STEP := 8.0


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
	# what the middle lies on says what the pool may run over: one on a bough or a plank goes on over
	# wood and rock, and one on the rock does not climb a mountain ridge that rises from beside it
	var mask := SpellTargets.STANDS if on_wood(world, origin) else 1
	var here := PhysicsRayQueryParameters2D.create(origin + Vector2(0.0, -RUN_STEP_UP),
		origin + Vector2(0.0, RUN_STEP_DOWN))
	here.collision_mask = mask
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
			query.collision_mask = mask
			var hit := world.direct_space_state.intersect_ray(query)
			if hit.is_empty():
				break  # a drop, or deep in rock (nothing under it): the pool ends here
			last = hit["position"].y
			last_x = x
			out[i] = last - origin.y
			i += direction
	return out


## Whether what lies at this point of a surface is a bough or a plank and not the rock.
static func on_wood(world: World2D, at: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(at + Vector2(0.0, -3.0), at + Vector2(0.0, 3.0), 1)
	if not world.direct_space_state.intersect_ray(query).is_empty():
		return false
	query.collision_mask = SpellTargets.STANDS
	return not world.direct_space_state.intersect_ray(query).is_empty()


## Whether a wall stands within `reach` of the feet at `feet`, this way (1 or -1): a face more than
## a step high and too steep to be floor (`floor_angle` is the steepest floor). A slope is walked
## up, however long, and a step no higher than a pool runs over is no wall.
static func wall_ahead(world: World2D, feet: Vector2, direction: float, reach: float,
	floor_angle: float) -> bool:
	var space := world.direct_space_state
	var last := feet
	var walked := WALL_STEP
	while walked <= reach:
		var next := Vector2(feet.x + direction * walked, last.y)
		var over := Vector2(0.0, -RUN_STEP_UP)
		var face := space.intersect_ray(
			PhysicsRayQueryParameters2D.create(last + over, next + over, 1))
		if not face.is_empty() \
				and absf(Vector2.UP.angle_to(face["normal"])) > floor_angle:
			return true
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(next + over, next, 1))
		if not floor_hit.is_empty():
			next.y = floor_hit["position"].y  # (up a slope or a step: the look goes on from there)
		last = next
		walked += WALL_STEP
	return false


## Whether something solid stands on a floor that a ray down has found. A ray that starts inside a
## solid slab, such as a tall Stone Wall, passes out of it and finds the floor under it: that floor
## is not open ground.
static func built_over(world: World2D, floor_at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = floor_at + Vector2(0.0, -2.0)
	query.collision_mask = 1
	return not world.direct_space_state.intersect_point(query, 1).is_empty()


## Reads the ground a pool lies on and trims it to the connected stretch under its middle: returns
## {"surface": PackedFloat32Array, "left": float, "right": float}.
static func lay_pool(world: World2D, origin: Vector2, width: float, samples: int) -> Dictionary:
	var run_pts := run(world, origin, width, samples)
	var first := samples / 2
	var last := samples / 2
	for i in samples:
		if not is_nan(run_pts[i]):
			first = mini(first, i)
			last = maxi(last, i)
	var surface := PackedFloat32Array()
	surface.resize(samples)
	for i in samples:
		# what lies past either end is the end's height, so the pool's edge is level
		surface[i] = run_pts[clampi(i, first, last)]
	var left := lerpf(-width * 0.5, width * 0.5, float(first) / (samples - 1))
	var right := lerpf(-width * 0.5, width * 0.5, float(last) / (samples - 1))
	if right - left < 24.0:  # nowhere to lie: a small patch where it was cast
		left = -12.0
		right = 12.0
	return {"surface": surface, "left": left, "right": right}


## The sampled ground height (relative to the pool's origin) at `local_x` across `width`.
static func surface_at(surface: PackedFloat32Array, width: float, local_x: float) -> float:
	var count := surface.size()
	var t := clampf((local_x + width * 0.5) / width, 0.0, 1.0) * (count - 1)
	var i := mini(int(t), count - 2)
	return lerpf(surface[i], surface[i + 1], t - i)
