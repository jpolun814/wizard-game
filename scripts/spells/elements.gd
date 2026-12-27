class_name Elements
extends Node

## The laws of the world, in one place, so that a thing does what it does because of WHAT it is and
## never because of which spell it came from.
## Water puts fire out, wherever the water came from (a pond, a jet, a geyser, a snowstorm, a wave,
## a splash of ice) and whatever the fire is (a fireball,
## a wall of flame, a breath, a rolling sphere, burning ground, a flare).
##
## How a thing takes part:
## water joins the group "waters" and answers `washes(shape: Touching) -> bool` (does its water, as
## it is drawn or stands, meet this shape, a flame's or a body's?) and `wets(point) -> bool` (is
## there water at this point now? asked of what has no shape of its own, as oil lying on the
## ground). A pool is asked the first through `PondQueries.washes`.
## fire joins the group "fires" and answers `quench()` (it goes out); a shot of fire has no `quench`
## and is simply ended. A fire that is neither (a Supernova's sun) cannot be put out.
## `flame_shape() -> Touching` is the shape of its flames as they are drawn (one without it has its
## own collision shape for one: a shot), and water anywhere on it puts the whole fire out.
## `flame_points() -> PackedVector2Array` says where its flames are, for the rain and for those who
## look for fire (the node's own position when it has none). A burning plant is a fire too.
## The laws are worked here and only here (this node runs in every world), and what a person sees
## and hears of one (the steam, the hiss) is the same
## whoever is the cause. A spell that makes water makes it a source of water: it does not go looking
## for fires. One that happens at a single moment
## (a splash of ice, an eruption) calls `splash`.
## (The coating of a wizard's body is the same kind of law: `Coating`, `Wizard.wet_time`,
## `oiled_time`: the state decides, never the spell that gave it.)


## Rain puts out a fire it falls on (owner, 2026-12-04): a downpour that is on (a squall with
## `rain`, at or above RAIN_LEVEL), where nothing overhead keeps the
## flame dry. Whatever the fire is, as for water.
const RAIN_LEVEL := 0.35  # how strong a downpour must be to put fires out
const SHELTER := 900.0    # how far up the rain is looked for a roof over a flame


func _physics_process(_delta: float) -> void:
	var tree := get_tree()
	_blow(tree)
	_rain_puts_out(tree)
	_rain_washes(tree)
	var sources := tree.get_nodes_in_group("waters")
	if sources.is_empty():
		return
	for fire: Node2D in burning(tree):
		var flame := flames_of(fire)
		if _washes(sources, flame):
			put_out(fire, _met_at(sources, flame))
	for slick: OilSlick in tree.get_nodes_in_group("oil_slicks"):  # water washes oil away
		for point in slick.lies_at():
			if _wet(sources, point):
				slick.wash_away()
				break


## Lightning runs along here: whatever lives in the water it strikes is shocked.
static func lightning(tree: SceneTree, from: Vector2, to: Vector2) -> void:
	var steps := maxi(1, int(from.distance_to(to) / 24.0))
	for shoal: Piranhas in tree.get_nodes_in_group("shoals"):
		for k in steps + 1:
			if is_instance_valid(shoal) and not shoal.is_queued_for_deletion():
				shoal.shock(from.lerp(to, float(k) / steps))


static func rained_on(tree: SceneTree, world: World2D, point: Vector2) -> bool:
	for squall: Squall in tree.get_nodes_in_group("squalls"):
		if squall.rain and squall.level() > RAIN_LEVEL:
			var query := PhysicsRayQueryParameters2D.create(point, point + Vector2(0.0, -SHELTER))
			query.collision_mask = 1 | 16
			if world.direct_space_state.intersect_ray(query).is_empty():
				return true  # nothing over it: the rain falls on it
	return false


func _rain_puts_out(tree: SceneTree) -> void:
	for fire: Node2D in burning(tree):
		for point in points_of(fire):
			if rained_on(tree, fire.get_world_2d(), point):
				put_out(fire, point)
				break


## Rain washes oil away, as other water does.
func _rain_washes(tree: SceneTree) -> void:
	for slick: OilSlick in tree.get_nodes_in_group("oil_slicks"):
		for point in slick.lies_at():
			# (looked for from just over the ground the oil lies on, which is no roof over it)
			if rained_on(tree, slick.get_world_2d(), point + Vector2(0.0, -6.0)):
				slick.wash_away()
				break


## True when something that puts fire out is at this point: any source of water.
static func wet_at(tree: SceneTree, point: Vector2) -> bool:
	return _wet(tree.get_nodes_in_group("waters"), point)


## The shape of a fire's flames as they are now.
static func flames_of(fire: Node2D) -> Pieces:
	return fire.flame_shape() if fire.has_method("flame_shape") else Pieces.of_hitbox(fire)


## Where water meets a flame it washes: the middle of the first piece of it that is wet, which is
## where the steam goes up.
static func _met_at(sources: Array, flame: Pieces) -> Vector2:
	for part: Pieces in flame.parts():
		if _washes(sources, part):
			return part.bounds.get_center()
	return flame.bounds.get_center()


## Whether water or rain would put a fire out as it is now.
static func douses(tree: SceneTree, fire: Node2D) -> bool:
	if washed(tree, flames_of(fire)):
		return true
	return Array(points_of(fire)).any(func(point: Vector2) -> bool:
		return rained_on(tree, fire.get_world_2d(), point))


## Whether any water meets a flame's shape.
static func washed(tree: SceneTree, flame: Touching) -> bool:
	return _washes(tree.get_nodes_in_group("waters"), flame)


static func _washes(sources: Array, flame: Touching) -> bool:
	for source: Node in sources:
		if is_instance_valid(source) and _washes_one(source, flame):
			return true
	return false


static func _washes_one(source: Node, shape: Touching) -> bool:
	return PondQueries.washes(source, shape) if source is Pond else source.washes(shape)


## Moving air (the group "winds", each answering `blows_at(point)`) thins every cloud it passes
## through away (smoke, snow, spores, a storm: anything that
## answers `dissipate()`, and `extent()` (its rectangle) or `span()`) and puts a flare out.
func _blow(tree: SceneTree) -> void:
	var winds := tree.get_nodes_in_group("winds")
	if winds.is_empty():
		return
	for cloud: Node2D in tree.get_nodes_in_group("clouds"):
		if not is_instance_valid(cloud) or not cloud.has_method("dissipate"):
			continue
		if _cloud_blown(winds, cloud):
			cloud.dissipate()
	for flare: Node2D in tree.get_nodes_in_group("flares"):
		if is_instance_valid(flare) and can_go_out(flare) and _blown(winds, flare.global_position):
			put_out(flare, flare.global_position)


## Where a thing that hangs or lies in the world is: a cloud, a danger, what a spell put down.
## It says with `extent()` (a rectangle in the world); one that does not is taken to lie along its
## `span()` at the height of its own node, or where its `peril_box()` is, or at its node. (A node's
## own place alone will not do: spores, thorns and breathed fire keep theirs at the origin.)
static func box_of(thing: Node2D) -> Rect2:
	if thing.has_method("extent"):
		return thing.extent()
	if thing.has_method("span"):
		var edges: Vector2 = thing.span()
		return Rect2(edges.x, thing.global_position.y, edges.y - edges.x, 0.0)
	if thing.has_method("peril_box"):
		return thing.peril_box()
	return Rect2(thing.global_position, Vector2.ZERO)


## Where a thing harms, which may reach past where it is (hail falls far under its cloud):
## its `peril_box()`, or else where it is.
static func harm_box(thing: Node2D) -> Rect2:
	return thing.peril_box() if thing.has_method("peril_box") else box_of(thing)


## Whether any wind blows at any part of a cloud (see `box_of`).
static func _cloud_blown(winds: Array, cloud: Node2D) -> bool:
	var area := box_of(cloud)
	var y := area.position.y
	while y <= area.end.y + 0.01:
		var x := area.position.x
		while x <= area.end.x + 40.0:
			if _blown(winds, Vector2(minf(x, area.end.x), y)):
				return true
			x += 40.0
		y += 40.0
		if area.size.y == 0.0:
			break
	return false


static func _blown(winds: Array, point: Vector2) -> bool:
	for wind: Node in winds:
		if is_instance_valid(wind) and wind.has_method("blows_at") and wind.blows_at(point):
			return true
	return false


## True when water that soaks a body meets its hitbox: any liquid water, wherever on the body it
## is, as it is drawn or stands. (Snow puts out a fire but does not soak a body: a source says so
## with `soaks`.)
static func soaked(tree: SceneTree, hitbox: Touching) -> bool:
	for source: Node in tree.get_nodes_in_group("waters"):
		if (is_instance_valid(source) and (not source.has_method("soaks") or source.soaks())
				and _washes_one(source, hitbox)):
			return true
	return false


static func _wet(sources: Array, point: Vector2) -> bool:
	for source: Node in sources:
		if is_instance_valid(source) and source.wets(point):
			return true
	return false


## A burst of water or cold at one moment (ice shattering, an eruption): every fire whose flame
## comes within `radius` goes out. True if any did.
static func splash(tree: SceneTree, at: Vector2, radius: float) -> bool:
	var out := false
	for fire: Node2D in burning(tree):
		var flame := flames_of(fire)
		if flame.meets(Touching.ball(radius), Transform2D(0.0, at)):
			put_out(fire, flame.bounds.get_center())
			out = true
	return out


## Every flame in the world that can be put out: fires, and the small flames of flares (which light
## nothing, so they are not "fires").
static func burning(tree: SceneTree) -> Array[Node2D]:
	var all: Array[Node2D] = []
	for group in ["fires", "flares"]:
		for node: Node in tree.get_nodes_in_group(group):
			if is_instance_valid(node) and node is Node2D and can_go_out(node):
				all.append(node)
	for plant: FloraSpell in tree.get_nodes_in_group("flora"):
		# (a copy's is put out when the machine that decides for it says so: see FloraSpell.heard)
		if plant.is_burning() and ThingNet.decides(plant):
			all.append(plant)
	return all


## A Barrier turns away every shot that meets it, whatever the shot is (anything in the group
## "shots"). The shot says how it is turned: it can `reflect(heading)`
## (sent off in a random direction) or be `deflected()` (stopped dead). True when the body had a
## shield and the shot was dealt with.
static func shield_turns(shot: Node, body: Node) -> bool:
	if not (body.is_in_group("wizards") and WizardStatus.has_shield((body as Wizard))):
		return false
	if shot.has_method("reflect"):
		shot.reflect(Vector2.from_angle(WizardNet.dice((body as Wizard)).randf() * TAU))
	elif shot.has_method("deflected"):
		shot.deflected()
	else:
		shot.queue_free()
	return true


## Whether a fire can be put out at all: it knows how to go out, or it is a shot, which is simply
## ended.
static func can_go_out(fire: Node) -> bool:
	if fire.has_method("is_flame") and not fire.is_flame():
		return false  # a light that is no flame (the sight a chant gives) has nothing to go out
	return fire.has_method("quench") or fire.is_in_group("shots")


static func points_of(fire: Node2D) -> PackedVector2Array:
	if fire.has_method("flame_points"):
		return fire.flame_points()
	return PackedVector2Array([fire.global_position])


## Puts a fire out where its flame is: the same steam and the same hiss whatever did it.
static func put_out(fire: Node2D, at: Vector2) -> void:
	Fx.smoke(fire.get_parent(), at, Color(0.88, 0.92, 0.96, 0.7), 5, 22.0, 50.0)
	Sfx.cue("quench", "steam", at)
	if fire.has_method("quench"):
		fire.quench()
	elif fire.has_method("end"):
		fire.end()  # a spell's effect ends where it is; judged by what it can do, not by its class
	else:
		fire.queue_free()
