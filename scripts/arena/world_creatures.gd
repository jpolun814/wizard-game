class_name WorldCreatures
extends RefCounted

## The things that roam a world: the graveyard's dead walk it (skeletons), and the castle world has
## knights on guard and a giant that wanders between
## the castles. They amble about until a wizard comes near, then give chase. They rise from the
## ground at places the seed picks, and (like all of a
## world's mobs) only trouble the player of the machine they stand on. The host moves them and tells
## the others where they are.

const DEAD_HEALTH := 15  # what one of the graveyard's skeletons has: a spell or two puts it down
const DEAD_PER_COLUMNS := 90  # the graveyard has a skeleton for this many columns of its width
const UPPER_KNIGHT_PER_COLUMNS := 160  # and fewer on the floors above, one for this many columns
# the castle world has a knight on guard for this many columns of its width
const KNIGHT_PER_COLUMNS := 80
const GIANT_PER_COLUMNS := 300  # the castle world has a giant for this many columns of its width
# columns from every starting place that none of the dead rise, where a graveyard is wide enough
const DEAD_KEEP_AWAY := 45

# the roaming mobs, in the order the seed raised them: the host's move, the others' show
var dead: Array[Mob] = []
var world: World

var _sent := 0.0


func _init(owner: World) -> void:
	world = owner


## A roaming mob joins the dead: it is named the same on every machine (so that the host's can tell
## the others' puppets what it does) and is kept
## in step across the network.
func enlist(mob: Mob) -> void:
	mob.name = "Dead%d" % dead.size()
	mob.shared = true
	mob.puppet = not Net.is_host()
	dead.append(mob)


## On the host, tells the others a few times a second where each of the dead is, which way it faces
## and whether it is drawing back to strike.
func share(delta: float) -> void:
	if dead.is_empty() or not Net.online() or not Net.is_host():
		return
	_sent += delta
	if _sent < 0.05:
		return
	_sent = 0.0
	var places := PackedVector2Array()
	var faces := PackedFloat32Array()
	var swings := PackedByteArray()
	for mob in dead:
		var here := is_instance_valid(mob) and not mob.is_dead()
		places.append(mob.global_position if here else Vector2.ZERO)
		faces.append(mob.facing if here else 1.0)
		swings.append(1 if here and mob.is_drawing_back() else 0)
	if not Net.netserver:
		Net.send(world, &"_dead_at", [places, faces, swings])
		return
	# under the dedicated server each person is told only of the dead in their window (and its
	# margin); one out of it reads as not here, and keeps the place it was last seen (see Interest)
	var views := Net.interest.views(world, Net.interest.persons)
	for peer: int in Net.peers_here():
		var windows: Array = views.get(peer, [])
		var near := PackedVector2Array()
		for place in places:
			near.append(place if windows.any(func(w: Rect2) -> bool: return w.has_point(place))
				else Vector2.ZERO)
		world.rpc_id(peer, &"_dead_at", near, faces, swings)


## What the host says of the dead: each is put where the host's one is, and faces and strikes as it
## does.
func receive(places: PackedVector2Array, faces: PackedFloat32Array,
	swings: PackedByteArray) -> void:
	for k in mini(places.size(), dead.size()):
		var mob := dead[k]
		# (nothing at the origin means the host's one is gone)
		if is_instance_valid(mob) and not mob.is_dead() and places[k] != Vector2.ZERO:
			mob.net_position = places[k]
			mob.net_facing = faces[k]
			mob.net_swing = swings[k] == 1


## The biome's roamers rise: skeletons in the graveyard, giants and knights in the castle world.
func raise() -> void:
	var biome := SurfaceGen.biome_at(world.graph.surface, world.graph.surface["start"])
	if biome == "graveyard":
		_raise_dead(world.graph.size.x / DEAD_PER_COLUMNS, 4409)
	elif biome == "castle":
		_raise_ground_floor()
		_raise_upper_knights(maxi(2, world.graph.size.x / UPPER_KNIGHT_PER_COLUMNS), 7933)


## Knights on guard on the upper floors of the castles, each a few columns from a spot where a page
## may lie (one of Pages.CASTLE_SPOTS above the ground).
func _raise_upper_knights(wanted: int, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + salt
	var castles: Array = world.graph.surface["castles"]
	var spots: Array[Vector2i] = []
	for spot: Vector2i in Pages.CASTLE_SPOTS:
		if spot.y > 0:
			spots.append(spot)
	if castles.is_empty() or spots.is_empty():
		return
	for i in wanted:
		var spot: Vector2i = spots[rng.randi_range(0, spots.size() - 1)]
		var castle_at: int = castles[rng.randi_range(0, castles.size() - 1)]
		var up := Vector2((castle_at + spot.x + 3.5) * World.TILE,
			(WorldGraph.SURFACE_ROW - spot.y) * World.TILE - 40.0)
		var mob: Mob = ArenaSpawns.add_mob(world, "knight", world.floor_under(up))
		mob.guards = true
		mob.post_x = mob.global_position.x
		enlist(mob)


## The giants and the knights on guard of the ground floors, each on a stretch of floor of its own,
## as far from every starting place as the castles have. None starts near enough to someone to
## notice them: where the castles have no more such floor, fewer are raised.
func _raise_ground_floor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + 6143
	# the farthest first, those equally far in an order the seed throws
	var posts: Array[Vector3i] = []
	for castle: int in world.graph.surface["castles"]:
		for stretch in CastleBuilder.clear_floors():
			var best := castle + stretch.x
			for column in range(castle + stretch.x, castle + stretch.y + 1):
				if _columns_from_starts(column) > _columns_from_starts(best):
					best = column
			posts.append(Vector3i(-_columns_from_starts(best), rng.randi_range(0, 9999), best))
	posts.sort()
	var giants := maxi(2, world.graph.size.x / GIANT_PER_COLUMNS)
	var knights := maxi(4, world.graph.size.x / KNIGHT_PER_COLUMNS)
	for post in posts:
		var away := -post.x * World.TILE
		if giants > 0 and away > Mob.ROAM_NOTICE:
			giants -= 1
			_raise_at("giant", post.z).roams = true
		elif knights > 0 and away > Mob.GUARD_NOTICE:
			knights -= 1
			var knight := _raise_at("knight", post.z)
			knight.guards = true
			knight.post_x = knight.global_position.x


## The graveyard's skeletons, at columns the seed picks. A graveyard whose starting places stand too
## close together for DEAD_KEEP_AWAY has them wherever they would not notice someone at one.
func _raise_dead(wanted: int, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + salt
	var first := SurfaceGen.MARGIN + 10
	var last := world.graph.size.x - SurfaceGen.MARGIN - 10
	var keep_away := float(DEAD_KEEP_AWAY)
	if range(first, last + 1).all(func(column: int) -> bool:
			return _columns_from_starts(column) < DEAD_KEEP_AWAY):
		keep_away = Mob.ROAM_NOTICE / World.TILE
	var tries := 0
	while wanted > 0 and tries < 400:
		tries += 1
		var column := rng.randi_range(first, last)
		if _columns_from_starts(column) < keep_away:
			continue
		var mob := _raise_at("basic", column)
		mob.max_hp = DEAD_HEALTH
		mob.hp = DEAD_HEALTH
		mob.roams = true
		wanted -= 1


func _columns_from_starts(column: int) -> int:
	var nearest := world.graph.size.x
	for spawn in world.spawn_tiles:
		nearest = mini(nearest, absi(spawn.x - column))
	return nearest


## A creature on the ground of a column, one of those that are shared.
func _raise_at(kind: String, column: int) -> Mob:
	var mob: Mob = ArenaSpawns.add_mob(world, kind,
		world.floor_under(Vector2((column + 0.5) * World.TILE,
		world.graph.surface["floor"][column] * World.TILE - 40.0)))
	enlist(mob)
	return mob
