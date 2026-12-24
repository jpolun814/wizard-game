class_name SpellTargets
extends RefCounted

## Who a spell can hurt. A spell has no side: once it is cast it hurts whoever it touches, the
## caster and its own
## allies included. The few shots that pass their caster by are handled by the shot itself (see
## Projectile).

## The surface a point sits on. A point under the ground is moved up to the ground above it, so a
## drawn spell that
## starts underground still lands on top of the earth.
## How far a pool's ground may step up or down between two neighboring points, in pixels.
const RUN_STEP_UP := 26.0
const RUN_STEP_DOWN := 34.0


## True when a light shines on a place: a flare close enough to light it, or a fire burning near it.
const LIT_SHARE := 0.6  # the share of a light's reach within which a thing counts as plainly lit


## True when a spell can hurt the body: a wizard, or an enemy, still standing.
# (no type: a body freed a moment ago must reach the check below, and a typed argument refuses it
# before that, as an error every frame)
static func affects(body) -> bool:
	if not is_instance_valid(body):
		return false
	if body.is_in_group("wizards"):
		return not body.dead
	return body.is_in_group("mobs") and not body.is_dead()


## The node, or nothing once it has been freed. A spell may outlive its caster, and a freed node
## may not be handed on (to a typed parameter, a typed variable or a typed array): that is an
## error. It takes a Variant because a typed parameter here would be that very error.
static func still_here(thing: Variant) -> Node:
	return thing if is_instance_valid(thing) else null


## The wizard whose blow this is: the wizard themselves, or the one whose spell (it knows its
## caster) did it. Nothing for an enemy's or the world's.
static func striker_of(by: Node) -> Wizard:
	if not is_instance_valid(by):
		return null  # (a spell whose caster has left the world)
	if by is Wizard:
		return by
	var owner: Variant = by.get("caster")
	if not is_instance_valid(owner) and by.has_meta("caster"):
		owner = by.get_meta("caster")  # (the mark a cast puts on what it made: see Arena.spawn_spell)
	# (a caster gone from the world is asked after first: "is" on a freed one is an error)
	if is_instance_valid(owner) and owner is Wizard:
		return owner
	return null


## What a blow counts as having come from, for the safety that follows it (see Wizard.take_damage):
## the thing that struck, when it says it is one whole
## cast by having a `hit_source()` (a spell that is a single node, or one that shares a source among
## the many nodes of one cast); otherwise nothing, and
## the blow works under the one safety every blow without a source shares. A spell is moved over by
## giving it that method.
static func hit_source_of(by: Node) -> Object:
	if is_instance_valid(by) and by.has_method("hit_source"):
		return by.hit_source()
	return null


## Whether this machine decides what a spell does to the world. On a person's machine under the
## dedicated server it does not: the server's spell does the harm and the person's copy is only
## the picture of it (a puppet), so a blow is never dealt twice.
static func decides() -> bool:
	return not (Net.server_drives and not Net.is_host())


## What a blow of a school comes to on this body, once the one who struck it and the world's laws
## have had their say, and what else the laws do to the body (it is set alight, or shattered out of
## the ice). Every blow of a spell goes through here once, on its way to `take_damage`: those that
## `hurt` lands, and a shot's, which says for itself how a body is safe after it.
static func under_the_laws(body: Node, amount: int, school: String, by: Node) -> int:
	var striker := striker_of(by)
	if striker != null and striker.adrenaline_time > 0.0:
		amount = roundi(amount * Wizard.ADRENALINE_DEALT)  # blood racing in the one who struck
	var kind := Damage.kind_of(school, by)
	# what a blow of this kind does besides harm: any body
	amount = Damage.laws(body, amount, kind, by)
	# (a creature breaks out of its ice in its own `take_damage`)
	if body is Wizard and decides() and Damage.shatters(kind) and body.is_frozen():
		amount = roundi(amount * Damage.SHATTER)
		body.thaw()
		Shatter.spawn(body.get_parent(), body.center(), Color("#cdeeff"))
		Sfx.cue("ice_block", "shatter", body.center())
	return amount


## Hurts the body. Enemies take school damage (weak, resisted); a wizard, whoever plays it, takes it
## plain. A shot's hurt
## (shot true) is stopped by a wizard's Barrier, as every shot is. With `grace_hit` false a wizard
## has no moment of safety after it, for harm that comes in many small hits which all count.
static func hurt(body: Node, amount: int, school: String, shot := false, lava := false,
	by: Node = null, grace_hit := true) -> void:
	if not affects(body):
		return
	if not decides():
		return  # (a puppet's blow: the server deals the real one)
	if lava and body.has_method("lava_proof") and body.lava_proof():
		return  # black glass: the lava runs off it
	amount = under_the_laws(body, amount, school, by)
	if body.is_in_group("wizards"):
		MatchStats.of(body).strike(by)  # (whose blow it is, for the count of what each wizard has done)
		body.take_damage(amount, grace_hit, shot, hit_source_of(by), by)
	else:
		MatchStats.of(body).strike(by)
		body.take_damage(amount, school, shot, by)
	MatchStats.of(body).strike(null)


## Every body a spell can reach: every enemy, and every wizard while alive.
static func all(tree: SceneTree) -> Array:
	var out := []
	out.append_array(tree.get_nodes_in_group("mobs"))
	out.append_array(wizards(tree))
	return out


## The one of these bodies whose middle is nearest a point, if it is nearer than `within`; null when
## none is.
static func nearest_to(bodies: Array, point: Vector2, within := INF) -> Node2D:
	var best: Node2D = null
	var best_distance := within
	for body: Node2D in bodies:
		var distance := center_of(body).distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = body
	return best


## The wizards still standing that this machine can make out: the player, and every other wizard
## that is not beaten. A likeness the dedicated server has stopped telling this machine of is left
## out (`Wizard.out_of_sight`): its copy stands where it was last seen, and nothing here may pick it
## as a target or point at it. What counts who is left is `standing`.
static func wizards(tree: SceneTree) -> Array:
	var out := []
	for wizard: Wizard in tree.get_nodes_in_group("wizards"):
		if not wizard.dead and not wizard.out_of_sight:
			out.append(wizard)
	return out


## Every wizard that has not fallen, seen or not: who is left in the match.
static func standing(tree: SceneTree) -> Array:
	var out := []
	for wizard: Wizard in tree.get_nodes_in_group("wizards"):
		if not wizard.dead:
			out.append(wizard)
	return out


static func surface_over(world: World2D, point: Vector2) -> Vector2:
	# A point in the open is over the first ground below it, not a ceiling above it.
	var inside := PhysicsPointQueryParameters2D.new()
	inside.position = point
	inside.collision_mask = 1
	if world.direct_space_state.intersect_point(inside, 1).is_empty():
		# the ground just under the point, and failing that a rise a little above it (a slope that climbs)
		for lift in [6.0, 40.0]:
			var down := PhysicsRayQueryParameters2D.create(point + Vector2(0.0, -lift),
				point + Vector2(0.0, 800.0))
			down.collision_mask = 1
			var below := world.direct_space_state.intersect_ray(down)
			if not below.is_empty():
				return below["position"]
		# No ground below: the point is inside a hill (a world's rock is outlines, which have no inside
		# for the query above to find), whose surface is over it.
		for reach in [64.0, 800.0]:
			var up := PhysicsRayQueryParameters2D.create(point + Vector2(0.0, -reach), point)
			up.collision_mask = 1
			var above := world.direct_space_state.intersect_ray(up)
			if not above.is_empty():
				return above["position"]
		return Vector2(point.x, ArenaGen.GROUND_Y)
	# A point inside the ground is over the nearest surface above it (the ground it is in), and only
	# failing that the first one far above (never a platform overhead
	# when the ground right here is near).
	for reach in [64.0, 800.0]:
		var query := PhysicsRayQueryParameters2D.create(Vector2(point.x, point.y - reach), point)
		query.collision_mask = 1
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			return hit["position"]
	return solid_below(world, point + Vector2(0, -6))


## The ground a pool lies on (oil, mud), read across its width from its middle outward, the way a
## person would walk it: each next point is found a step up or down from the
## last one, so the pool follows a slope or a small step and stops at a wall or at the edge of a
## drop (a platform's end, a cliff, a pit) and does not hang in the air past it,
## or jump down to a floor below. Gives the height of the ground at `samples` points evenly across
## `width` (relative to `origin`), and NAN for the points it did not reach.
static func ground_run(world: World2D, origin: Vector2, width: float,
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


## The middle of a body, for distance checks. Enemies and the player both have center(); anything
## else uses its
## position.
static func center_of(body: Node2D) -> Vector2:
	return body.center() if body.has_method("center") else body.global_position


## Hurts every affected body within a radius of a point, and returns how many it hit.
static func hurt_within(tree: SceneTree, point: Vector2, radius: float, amount: int, school: String,
	shot := false, lava := false, by: Node = null) -> int:
	var hit := 0
	for body in all(tree):
		if center_of(body).distance_to(point) <= radius:
			hurt(body, amount, school, shot, lava, by)
			hit += 1
	return hit


## The surface directly below a point (the floor or a platform), or the point itself pushed down a
## little if
## there is nothing below.
static func ground_below(world: World2D, point: Vector2, reach := 800.0,
	through_canopy := false) -> Vector2:
	var query := PhysicsRayQueryParameters2D.create(point, point + Vector2(0, reach))
	query.collision_mask = 1 | 16
	if through_canopy:  # (a bolt from the sky passes the leaves of a great tree)
		var leaves: Array[RID] = []
		for body: CollisionObject2D in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("canopy"):
			leaves.append(body.get_rid())
		query.exclude = leaves
	var hit := world.direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else Vector2(point.x, ArenaGen.GROUND_Y)


## The solid ground surface below a point, ignoring platforms.
static func solid_below(world: World2D, point: Vector2, reach := 800.0) -> Vector2:
	var query := PhysicsRayQueryParameters2D.create(point, point + Vector2(0, reach))
	query.collision_mask = 1
	var hit := world.direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else Vector2(point.x, ArenaGen.GROUND_Y)


## Whether something solid stands on a floor that a ray down has found. A ray that starts inside a
## solid slab, such as a tall Stone Wall, passes out of it and finds the floor under it: that floor
## is not open ground.
static func built_over(world: World2D, floor_at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = floor_at + Vector2(0.0, -2.0)
	query.collision_mask = 1
	return not world.direct_space_state.intersect_point(query, 1).is_empty()


## True when smoke or darkness stops someone at one point from seeing another. A bank of smoke
## blocks any line of sight
## through it. Inside an eclipse you only see what is close, unless a flare lights the spot.
static func sight_blocked(tree: SceneTree, from: Vector2, to: Vector2) -> bool:
	for smoke in tree.get_nodes_in_group("sight_blockers"):
		if smoke.blocks(from, to):
			return true
	for eclipse in tree.get_nodes_in_group("eclipses"):
		if eclipse.covers(from) and from.distance_to(to) > Eclipse.SIGHT and not _lit_by_flare(tree,
			from):
			return true
	return false


static func lit_near(tree: SceneTree, point: Vector2, reach: float) -> bool:
	for flare in tree.get_nodes_in_group("flares"):
		if flare.global_position.distance_to(point) < flare.light_radius * LIT_SHARE + reach:
			return true
	# a Glowcap or a Moonbeam: dimmer, so they show less
	for light in tree.get_nodes_in_group("lights"):
		if light.global_position.distance_to(point) < light.light_radius * LIT_SHARE + reach:
			return true
	for fire in FireQueries.fire_points(tree):
		if fire["at"].distance_to(point) < 160.0 + reach + maxf(fire["size"], 0.0):
			return true
	return false


static func _lit_by_flare(tree: SceneTree, point: Vector2) -> bool:
	for flare in tree.get_nodes_in_group("flares"):
		if flare.global_position.distance_to(point) < flare.light_radius:
			return true
	for light in tree.get_nodes_in_group("lights"):
		if light.global_position.distance_to(point) < light.light_radius:
			return true
	return false


## How much a shot that touched something hurts it: an enemy's bolt or one of the spell projectiles.
## Anything else, 0.
static func shot_damage(area: Area2D) -> int:
	if area is EnemyBolt:
		return area.damage
	if area is Projectile or area is LavaBall:
		return area.damage()
	return 0
