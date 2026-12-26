class_name Tornado
extends Area2D

## A funnel of wind that touches down on the ground under where it was drawn. It bats shots back the
## way they
## came, and it throws anyone who walks into it up and away. The funnel is a pixel-art tornado from
## the
## Creasta sheet: it is born, then turns on its tip for as long as it lasts.

# the funnel's solid core, in bands, in its own coordinates (its tip on the ground at TIP)
const FUNNEL_BANDS := [Rect2(-99, -117, 174, 36), Rect2(-96, -81, 171, 36),
	Rect2(-84, -45, 129, 36), Rect2(-87, -9, 84, 36), Rect2(-87, 27, 63, 36), Rect2(-63, 63, 48, 36),
	Rect2(-96, 99, 153, 36)]
const WHIRL_TICK := 0.5   # a fire whirl burns this often
const WHIRL_DAMAGE := 4
const TIP := 135.0  # the funnel's narrow end is this far below its middle
# a thing that falls into the funnel is caught this near the ground, before it lands
const FOOT := 40.0
# the last moments: the birth played backwards, the funnel sinks back into the ground
const DIE_TIME := 1.1

# the spell's level when cast (SpellCast.add sets it)
var level := 1
var fling: Dictionary = {}
var life := 0.0
var fling_gap := 0.0  # seconds before it can throw the same one again
# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var dice: RandomNumberGenerator
# a funnel that has drawn up a fire is a fire whirl: it burns, and sets plants alight
var ablaze := false
# where its dice have got to: a copy made late throws on from there, not from the cast's seed
var _dice_state: int:
	get:
		return dice.state
	set(value):
		dice.state = value
var _age := 0.0
var _flung := {}  # who it has thrown lately -> seconds until it can again
var _funnel: AnimatedSprite2D
var _dying := false
var _scorch := 0.0
# a shot in the funnel -> [where it was first seen there, which way it was going, whether it had
# come in from outside], or null once it has been turned
var _shots := {}
var _outside := {}  # the shots (their ids) that have been seen outside the funnel


func _ready() -> void:
	fling = Motion.of_level("Tornado", "throw", level)
	life = fling["for"]
	fling_gap = fling["every"]
	# The funnel's tip rests on the ground.
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -40),
		global_position + Vector2(0, 800))
	query.collision_mask = 1 | 16
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		# with no ground under it a whirlwind has nothing to stand on: it does not hang in the air
		queue_free()
		return
	global_position = hit["position"] - Vector2(0, TIP)
	for band in FUNNEL_BANDS:
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = band.size
		shape.shape = box
		shape.position = band.get_center()
		add_child(shape)
	collision_mask = 7  # enemies, the player, and terrain
	add_to_group("danger")
	add_to_group("winds")
	Sfx.cue("Tornado", "whirl", global_position)
	# Dust kicked up around the base.
	var dust := CPUParticles2D.new()
	dust.amount = 24
	dust.lifetime = 0.8
	dust.position = Vector2(0, TIP - 4.0)
	dust.scale = Vector2.ONE * 1.5
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(22, 2)
	dust.direction = Vector2.UP
	dust.spread = 60.0
	dust.initial_velocity_min = 30.0
	dust.initial_velocity_max = 80.0
	dust.tangential_accel_min = 200.0
	dust.tangential_accel_max = 300.0
	dust.gravity = Vector2(0, 40)
	dust.texture = Fx.tex("smoke_04")
	dust.scale_amount_min = 10.0 / Fx.TEX_SIZE
	dust.scale_amount_max = 20.0 / Fx.TEX_SIZE
	dust.color_ramp = Fx.fade_ramp(Color(0.8, 0.75, 0.6, 0.5))
	add_child(dust)
	dust.emitting = true
	# The funnel itself: the tornado is born (frames 0-15, once), then turns in a loop (frames 16-59)
	# on its tip.
	_funnel = PixelFx.sprite("tornado", 14.0, false, 0, 15)
	_funnel.animation_finished.connect(func() -> void:
		if not _dying:
			_funnel.sprite_frames = PixelFx.frames("tornado", 14.0, true, 16)
			_funnel.play())
	_funnel.offset = Vector2(0, -PixelArt.FX["tornado"]["size"].y * 0.5)
	_funnel.position = Vector2(0, TIP)
	_funnel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_funnel)


func _physics_process(delta: float) -> void:
	_age += delta
	modulate.a = clampf(_age / 0.3, 0.0, 1.0)  # the funnel fades in as it touches down
	if not _dying and _age >= life - DIE_TIME:
		_dying = true
		_funnel.sprite_frames = PixelFx.frames("tornado", 14.0, false, 0, 15)
		_funnel.play_backwards("default")
	if not ablaze and _age > 0.4 and FireQueries.fire_heat_near(get_tree(),
		Rect2(global_position + Vector2(-70.0, -110.0), Vector2(140.0, 240.0)), 10.0) > 0.0:
		_catch_fire()
	if ablaze:
		_scorch -= delta
		if _scorch <= 0.0:
			_scorch = WHIRL_TICK
			for body in get_overlapping_bodies():
				SpellTargets.hurt(body, WHIRL_DAMAGE, "Fire", false, false, self)
	for body in _flung.keys():
		_flung[body] -= delta
		if _flung[body] <= 0.0 or not is_instance_valid(body):
			_flung.erase(body)
	for body in get_overlapping_bodies():
		if SpellTargets.affects(body) and not _flung.has(body):
			_flung[body] = fling_gap
			# upward, to either side by chance
			var impulse := Vector2(dice.randf_range(-1.0, 1.0) * float(fling["aside"]),
				0.0) + Motion.thrown(fling, Vector2.UP) * dice.randf_range(fling["least"], 1.0)
			if body is Mob:
				body.knock_back(impulse)
			else:
				body.push(impulse)
			Fx.burst(get_parent(), SpellTargets.center_of(body), Color(0.85, 0.9, 0.95), 8, 140.0, 0.4)
	_catch_shots()
	_turn_far_side_shots()
	if _age >= life:
		queue_free()


## Wind that meets fire carries it up: the funnel glows and burns whoever it holds.
func _catch_fire() -> void:
	ablaze = true
	add_to_group("fires")
	_funnel.self_modulate = Color(1.7, 0.8, 0.35)
	var embers := Fx.trail(Color(1.0, 0.55, 0.2), 30, 0.9, 40.0, Vector2(0, -80), "spark_01", 6.0)
	PixelFx.wear_ember(embers)
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(40, 90)
	embers.position = Vector2(0, 20)
	add_child(embers)


## Points up the funnel, for the flames of a fire whirl.
func flame_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in 4:
		points.append(global_position + Vector2(0.0, -90.0 + k * 70.0))
	return points


## A shot that enters the funnel keeps going until it reaches the far side, and only then is turned
## back the way it came. (Every shot is asked where it is: some are bodies, or have no shape for an
## area to meet.)
func _catch_shots() -> void:
	for shot: Node2D in get_tree().get_nodes_in_group("shots"):
		if not _inside(shot.global_position):
			_outside[shot.get_instance_id()] = true
		elif not _shots.has(shot):
			_shots[shot] = [shot.global_position, shot.heading(),
				_outside.has(shot.get_instance_id())]


## Turns every shot that has reached the far side of the funnel back the way it came.
func _turn_far_side_shots() -> void:
	for shot in _shots.keys():
		if not is_instance_valid(shot):
			_shots.erase(shot)
			continue
		if _shots[shot] == null:
			continue
		var back := _way_back(shot.global_position, _shots[shot])
		if back == Vector2.ZERO:
			continue
		_shots[shot] = null
		shot.reflect(back)


## Which way to send back a shot that is at `at` and came in as `first` says (see _shots): nowhere
## (zero) while it has not reached the far side. The funnel is so tall that a low shot is, seen
## from its middle, still on the side it came in by long after it has left. So a shot going across
## is at its far side once it is out with no more of the funnel ahead of it. One that rises or
## falls into it is there once it is out past the middle, and one that came down to the funnel's
## foot too: under it there is only the ground. One that began in the funnel, cast by somebody
## standing in it, came in by no side: it too is turned only once it is out past the middle.
func _way_back(at: Vector2, first: Array) -> Vector2:
	var way: Vector2 = first[1]
	var from_center := at - global_position
	var came_in: Vector2 = first[0] - global_position
	var came_down := came_in.y <= TIP - FOOT and from_center.y > TIP - FOOT
	if first[2] and absf(way.x) >= absf(way.y):
		var through := not _inside(at) and not _more_ahead(at, way)
		return -way if through or came_down else Vector2.ZERO
	var past := (not _inside(at) or came_down) and from_center.dot(came_in) < 0.0
	return -from_center.normalized() if past else Vector2.ZERO


## Whether a shot at `at`, going `way`, has any of the funnel still in front of it: its sides are
## stepped, and a slanting shot can clip one step, come out and go in again.
func _more_ahead(at: Vector2, way: Vector2) -> bool:
	var whole: Rect2 = FUNNEL_BANDS[0]
	for band: Rect2 in FUNNEL_BANDS:
		whole = whole.merge(band)
	var from := at - global_position
	var to := from + way.normalized() * whole.size.length()
	for band: Rect2 in FUNNEL_BANDS:
		var box := AABB(Vector3(band.position.x, band.position.y, -1.0),
			Vector3(band.size.x, band.size.y, 2.0))
		if box.intersects_segment(Vector3(from.x, from.y, 0.0), Vector3(to.x, to.y, 0.0)) != null:
			return true
	return false


func danger_at(point: Vector2) -> bool:
	return _inside(point)


## True while a point is within the funnel's solid core.
func _inside(point: Vector2) -> bool:
	for band in FUNNEL_BANDS:
		if band.has_point(point - global_position):
			return true
	return false


## Whether the funnel's wind blows at a point: in or under it, from a little above to well below
## (Elements: wind thins clouds away and puts small flames out).
func blows_at(point: Vector2) -> bool:
	var below := global_position.y - point.y
	return absf(point.x - global_position.x) <= 40.0 and below >= -220.0 and below <= 140.0


## What this fire is to everything else that cares about fire (FireQueries.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	var fires := []
	for point in flame_points():
		fires.append({"at": point, "heat": 1.0, "size": 30.0, "shot": false})
	return fires


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "ablaze", "_dice_state"])


func show_standing(_said: Dictionary) -> void:
	if ablaze:
		_catch_fire()
