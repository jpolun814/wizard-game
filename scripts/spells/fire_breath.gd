class_name FireBreath
extends Node2D

## Fire Breath: a cone drawn with its point where the fire leaves you and its mouth the way it
## should spread. Fire
## pours out of the caster's mouth for about a second, like a flamethrower. The breath comes from
## wherever the mouth
## is: jump and it rises with you, turn round and it turns with you. Each puff of flame flies on its
## own once it has
## left the mouth, so the stream trails and bends as you move. It is ordinary fire: the ground and
## stone walls stop it, and it melts ice and snow as any fire does (see Pond, IceSheet, Blizzard),
## so ice on a pond holds it back only until it has melted. A Barrier does not keep it off: a
## Barrier turns away shots, and a breath is not one.

const LIFE := 1.1          # how long the fire pours out
const TICK := 0.2          # how often it burns what it touches
const DAMAGE := 2.4
const MIN_SPREAD := 0.45   # radians: the narrowest and widest a cone can be
const MAX_SPREAD := 1.3
const MIN_REACH := 110.0
const MAX_REACH := 230.0
const PUFF_SPEED := 430.0
const PUFF_RATE := 28.0    # flame puffs per second
# the flame is drawn for several sizes (art/fx/fire_jet_<size>), each this many pixels long for each
# step of size
const FLAME_LENGTH := 40.0
const HIT_GAP := 0.25      # the least time between one splash on a wall and the next
const DRAG := 1.2          # puffs slow as they spread out

# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var dice: RandomNumberGenerator
var caster: Wizard
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var damage: float = DAMAGE  # grown with the level in _ready
var owed := {}  # per body, the fraction of a tick still owed (see WholeHits)
var aim := 0.0             # the drawn direction, for the way the caster faced when casting
var spread := 0.8
var reach := 160.0
var turned_at_cast := 0.0  # which way the caster was turned as it went off (see SpellCast)
var _age := 0.0
var _emit := 0.0
var _way := 1.0  # which way they are turned now, kept for when there is no one to ask
var _mouth := Vector2.ZERO
var _puffs: Array = []     # each is {pos, vel, age, life, size, stopped}
# how far along the breath the nearest wall is: the drawn flame stops there, not at its full length
var _flame_ends_at := INF
var _ended := -1.0         # when the pouring stopped, and the flame began to die out
var _splashed := 0.0       # when a puff last splashed on a wall
var _glow: Node2D          # a warm light under the puffs, as every other fire has
var _light: PointLight2D   # and it lights the dark round the mouth


func _ready() -> void:
	damage = Spell.grown_for("Fire Breath", "damage", DAMAGE, level)
	add_to_group("fires")
	# (a cone drawn with no width or length: it pours straight ahead)
	if is_nan(aim) or is_nan(spread) or is_nan(reach):
		aim = 0.0 if is_nan(aim) else aim
		spread = MIN_SPREAD if is_nan(spread) else spread
		reach = MIN_REACH if is_nan(reach) else reach
	spread = clampf(spread, MIN_SPREAD, MAX_SPREAD)
	# (by the cast and not by the body: the word of its turn may not have come to this machine yet)
	if turned_at_cast == 0.0:
		turned_at_cast = WizardStance.turned(caster) if is_instance_valid(caster) else 1.0
	_way = turned_at_cast
	if is_instance_valid(caster):
		caster.pose.stand_turned(_way)
	reach = clampf(reach, MIN_REACH, MAX_REACH)
	# Drawn as solid color, not light, so the flames stay orange against any backdrop. The puffs live
	# in world
	# space, so this node stays at the world's origin.
	position = Vector2.ZERO
	add_to_group("danger")
	z_index = 4
	# the flame is pixel art, turned and enlarged: no smoothing between its pixels
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mouth = _mouth_position()
	Sfx.cue("Fire Breath", "breath", _mouth)
	_glow = Node2D.new()
	_glow.material = Fx.additive()
	_glow.z_index = 3
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_light = PointLight2D.new()
	Fx.lamp(_light)
	_light.texture_scale = 260.0 * 2.0 / Fx.TEX_SIZE
	_light.color = Color(1.0, 0.6, 0.25)
	_light.energy = 1.1
	_light.shadow_enabled = false
	add_child(_light)


func _physics_process(delta: float) -> void:
	_age += delta
	var pouring := _age < LIFE and _caster_alive()
	if not pouring and _ended < 0.0:
		_ended = _age
	if pouring:
		_way = WizardStance.turned(caster)
		_mouth = _mouth_position()
		_emit += delta * PUFF_RATE
		while _emit >= 1.0:
			_emit -= 1.0
			_spawn_puff()
	_move_puffs(delta)
	_flame_ends_at = _wall_distance()
	_glow.queue_redraw()
	_light.position = _mouth + _puff_middle()
	_light.energy = 1.1 * clampf(float(_puffs.size()) / 6.0, 0.0, 1.0)
	if not _puffs.is_empty():
		_burn()
	if not pouring and _puffs.is_empty():
		queue_free()
	queue_redraw()


## How far from the mouth the flame is drawn: as far as the nearest wall, or its full length when
## nothing is in the way. It is worked out every
## frame, so a turn while the breath pours moves it too.
func drawn_length() -> float:
	return _flame_ends_at


## How far from the mouth, along the breath, the nearest wall is. Nothing in the way gives
## infinity.
func _wall_distance() -> float:
	var query := PhysicsRayQueryParameters2D.create(_mouth, _mouth + _direction() * (reach + 40.0))
	query.collision_mask = 1  # the ground and stone walls
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF
	return _mouth.distance_to(hit["position"])


func _caster_alive() -> bool:
	return is_instance_valid(caster) and not caster.dead


func _mouth_position() -> Vector2:
	return WizardStance.mouth(caster, _way)


## The way the fire leaves the mouth now: the drawn direction, mirrored if the caster has turned
## round since it went off (see `WizardStance.turned`). Flames sent after a turn go the new way.
func _direction() -> Vector2:
	var drawn := Vector2.from_angle(aim)
	return Vector2(drawn.x * turned_at_cast * _way, drawn.y)


func _spawn_puff() -> void:
	var velocity := _direction().rotated(dice.randf_range(-0.5,
		0.5) * spread) * PUFF_SPEED * dice.randf_range(0.85, 1.1)
	var life := reach / PUFF_SPEED * 1.25
	_puffs.append({"pos": _mouth, "vel": velocity, "age": 0.0, "life": life,
		"size": dice.randf_range(0.8, 1.25), "stopped": false})


## Each puff flies on until its time is up, or until it hits something solid, where it stops and
## flares.
func _move_puffs(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	for puff in _puffs:
		puff["age"] += delta
		if puff["stopped"]:
			continue
		var step: Vector2 = puff["vel"] * delta
		var query := PhysicsRayQueryParameters2D.create(puff["pos"], puff["pos"] + step)
		query.collision_mask = 1  # the ground and stone walls
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			puff["pos"] += step
			puff["vel"] *= 1.0 - DRAG * delta
		else:
			puff["pos"] = hit["position"]
			puff["stopped"] = true
			if _age - _splashed >= HIT_GAP:
				_splashed = _age
				# it splashes on the wall
				PixelFx.play_square(self, puff["pos"], "fire_jet_hit", 16.0, 1.0, hit["normal"].angle())
			puff["age"] = maxf(puff["age"], puff["life"] * 0.6)  # flame splashed on a wall dies quickly
	_puffs = _puffs.filter(func(puff: Dictionary) -> bool: return puff["age"] < puff["life"])


## The radius a puff burns within: it grows as it spreads.
func _radius(puff: Dictionary) -> float:
	return lerpf(8.0, 30.0, clampf(puff["age"] / puff["life"], 0.0, 1.0)) * puff["size"]


## Burns everything a puff of flame is touching, as it gets into the flames and again each `TICK`
## it stays in them. The caster is never burnt by their own breath.
func _burn() -> void:
	for body in SpellTargets.all(get_tree()):
		if body == caster or not HarmClock.is_ready(self, body):
			continue
		var hitbox := Touching.of(body)
		for puff in _puffs:
			if hitbox.meets_circle(puff["pos"], _radius(puff)):
				HarmClock.count_from(self, body, TICK)
				_lash(body)
				break


func _lash(body: Node2D) -> void:
	var whole := WholeHits.take(owed, body, damage)
	if whole > 0:
		# (no safety follows a tick: every one of them counts)
		SpellTargets.hurt(body, whole, "Fire", false, false, self, false)
	# and the flame lashes the one it burns
	PixelFx.play_square(self, SpellTargets.center_of(body), "fire_jet_hit", 16.0, 1.0,
		_direction().angle())


## Where it is (`Elements.box_of`; the node stays at the world's origin): the box round everywhere
## `danger_at` answers for.
func extent() -> Rect2:
	var box := Rect2(_mouth, Vector2.ZERO)
	if _age < LIFE:
		box = box.merge(Rect2(_mouth + _direction() * reach * 0.5, Vector2.ZERO).grow(reach * 0.55))
	for puff in _puffs:
		var radius := _radius(puff)
		box = box.merge(SupposedWizard.asked_box(Rect2(puff["pos"], Vector2.ZERO).grow(radius)))
	return box


## Near any flame, or just in front of the mouth while it pours, is dangerous.
func danger_at(point: Vector2) -> bool:
	if _age < LIFE and point.distance_to(_mouth + _direction() * reach * 0.5) < reach * 0.55:
		return true
	for puff in _puffs:
		if SupposedWizard.would_touch(Touching.ball(_radius(puff)), Transform2D(0.0, puff["pos"]), point):
			return true
	return false


## Each puff is a pixel-art flame, growing as it spreads and dying out at the end of its flight.
func _draw() -> void:
	# One flame, from the mouth the way the breath goes: it takes light, burns steadily while the
	# breath pours, and dies out when it stops.
	if not _puffs.is_empty():
		var flames := PixelFx.square_frames("fire_jet_%d" % _flame_size())
		var frame := flames.get_frame_texture("default", _flame_frame(flames.get_frame_count("default")))
		var heading := _direction()
		draw_set_transform(_mouth, heading.angle(), Vector2(1.0, 1.0 if heading.x >= 0.0 else -1.0))
		# Its tail is 1 px in from the left of the frame, halfway down. The flame is drawn only as far as
		# the wall it meets, never through it.
		var drawn := minf(float(frame.get_width()), _flame_ends_at + 1.0)
		if drawn > 0.0:
			draw_texture_rect_region(frame,
				Rect2(-1.0, -frame.get_height() * 0.5, drawn, frame.get_height()),
				Rect2(0.0, 0.0, drawn, frame.get_height()))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _age < LIFE and _caster_alive():
		Fx.draw_glow(self, _mouth, 12.0, Color(1.0, 0.8, 0.35, 0.8))


## Which size of flame is drawn: the one that comes nearest to the reach of the breath.
func _flame_size() -> int:
	return clampi(roundi(reach / FLAME_LENGTH), 3, 6)


## Which frame of the flame to show: the first two as it takes light, four that go round while it
## pours, and the rest as it dies out.
func _flame_frame(count: int) -> int:
	if _ended >= 0.0:
		return mini(6 + int((_age - _ended) * 14.0), count - 1)
	if _age < 0.15:
		return int(_age / 0.075)
	return 2 + int(_age * 12.0) % 4


## The glow of each flame, hot at the mouth and fainter as it spreads.
func _draw_glow() -> void:
	for puff in _puffs:
		var t: float = clampf(puff["age"] / puff["life"], 0.0, 1.0)
		Fx.draw_glow(_glow, puff["pos"], 18.0 + 14.0 * t, Color(1.0, 0.5, 0.15, 0.4 * (1.0 - t)))


## Where the light sits: partway along the flames from the mouth.
func _puff_middle() -> Vector2:
	if _puffs.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for puff in _puffs:
		sum += puff["pos"] - _mouth
	return sum / _puffs.size()


## Put out by water: the flames go out in steam where they were.
func quench() -> void:
	_age = LIFE
	for puff in _puffs:
		Fx.smoke(get_parent(), puff["pos"], Color(0.88, 0.92, 0.96, 0.5), 1, 16.0, 30.0)
	_puffs.clear()


func flame_shape() -> Pieces:
	var out := Pieces.new()
	for puff in _puffs:
		out.add_circle(puff["pos"], _radius(puff))
	return out


## Where each puff of flame is now, in the world.
func flame_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for puff in _puffs:
		points.append(puff["pos"])
	return points


## What this fire is to everything else that cares about fire (FireQueries.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	var fires := []
	for point in flame_points():
		fires.append({"at": point, "heat": 1.0, "size": -10.0, "shot": false})
	return fires
