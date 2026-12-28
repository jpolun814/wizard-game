class_name FlamingSphere
extends CharacterBody2D

## Flaming Sphere: a ball of fire that rolls along the ground the way the stroke ran. It follows
## slopes, falls into pits, climbs a wall that stands in its way and rolls on over the top, burns
## whoever it touches (the caster too, once it has rolled out of them), and goes out in water, in
## rain, or after a long roll.
## It is drawn as a swirling ball of fire that turns as it rolls, that leaves licks of flame behind
## it. It is a fire like any other: it lights, melts and is avoided by everything else (see
## FireQueries.fire_points), and water quenches it.
## It is a "ground_watchers" thing, so the world keeps the rock round it made even when no wizard is
## near (see World._process).

const SPEED := 170.0
const GRAVITY := 1500.0
const FALL_MAX := 900.0
const CLIMB := 130.0           # how fast it goes up a wall
# seconds up a wall before it gives up and turns back (a wall with no top)
const CLIMB_LIMIT := 4.0
const RADIUS := 14.0  # its picture, and so its hitbox
# the ball is a sun, which turns as it rolls; the 2x art, shown at half size
const SUN: Texture2D = preload("res://art/fx/sun_x2.png")
# how far it rolls before it burns out: about a hundred and thirty tiles
const REACH := 4300.0
# a knock and a blow, and they burn on after it: the sphere rolls on and leaves them behind
const BURN := 10
# seconds before it can strike the same one again: a victim thrown up lands in its path and meets it
# again
const BURN_GAP := 1.5
# how it throws whoever it strikes, away from the way it rolls and up
const KNOCK := Vector2(430.0, -430.0)
# a face whose normal is this sideways or more is a wall to climb, not a slope to roll up
const STEEP := 0.8
const PUFF_GAP := 0.07         # seconds between the licks of flame it leaves behind
const DIE := 0.4               # seconds it takes to go out

# the spell's level when cast (SpellCast.add sets it), and its burn grown with it in _ready
var level := 1
var burn := BURN

var direction := 1.0
var caster: Wizard
# the ball's radius at its level: RADIUS grown by the size step (set in _ready). The shape is
# sized, not the body scaled.
var radius := RADIUS
var _circle: CircleShape2D     # its own hitbox: it rolls on it, and burns what it meets
var _rolled := 0.0
var _climbing := 0.0
var _burnt := {}               # who it has burned lately -> seconds until it can again
var _clear := false            # it has rolled out of its caster: from then on it burns them too
# the ticks of a person's own wizard that it struck: their machine plays them over (see touch)
var _struck := {}
# counts down from DIE once it is going out: a clock, so a latecomer is told how far it is
var _fading := -1.0
var _turn := 0.0               # the turn of the ball, for the glow of its heart
var _sun: Sprite2D
var _age := 0.0
var _puff := 0.0
var _drag := 1.0               # how much of its way it covers this frame (a wind holds it back)
var _gained := 0.0             # the sideways speed pulls have given it, on top of its own roll


func _ready() -> void:
	burn = roundi(Spell.grown_for("Flaming Sphere", "burn", BURN, level))
	# the size step grows the collision circle and the picture together; the body itself is not scaled
	radius = RADIUS * Spell.grown_for("Flaming Sphere", "size", 1.0, level)
	# fire adds light to what is behind it: its glow is drawn on this node, as the Firewall's and the
	# lava's are
	material = Fx.additive()
	add_to_group("fires")
	# a ball rolling at someone is a shot like any other: wind slows it, a hole pulls it, a Barrier
	# turns it
	add_to_group("shots")
	add_to_group("danger")
	add_to_group("ground_watchers")
	add_to_group("touchers")
	collision_layer = 0
	collision_mask = 1 | 16
	floor_snap_length = 14.0
	floor_max_angle = deg_to_rad(65.0)
	motion_mode = CharacterBody2D.MOTION_MODE_GROUNDED
	var shape := CollisionShape2D.new()
	_circle = CircleShape2D.new()
	_circle.radius = radius
	shape.shape = _circle
	add_child(shape)
	_sun = Sprite2D.new()
	_sun.texture = SUN
	_sun.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sun.material = Fx.additive()  # it adds light to what is behind it, so it blazes
	add_child(_sun)
	Sfx.cue("Flaming Sphere", "fire", global_position, -8.0)


func _physics_process(delta: float) -> void:
	if _fading >= 0.0:
		_fading = maxf(_fading - delta, 0.0)
		modulate.a = _fading / DIE
		if _fading == 0.0:
			queue_free()
		return
	_age += delta
	var rain := _under_rain()
	var wet := _in_water()
	if (rain or wet or _rolled >= REACH
			or (ArenaGen.of(self).world_size.y > 0 and global_position.y > ArenaGen.of(self).world_size.y
			* float(ArenaGen.TILE))):
		_go_out(rain or wet)
		return
	for who in _burnt.keys():
		_burnt[who] -= delta
		if _burnt[who] <= 0.0:
			_burnt.erase(who)
	_move(delta)
	_burn()
	_turn += direction * delta * SPEED / radius
	_sun.rotation = _turn
	_puff -= delta
	if _puff <= 0.0:
		_puff = PUFF_GAP
		# a lick of flame is left behind it
		PixelFx.play(get_parent(), global_position + Vector2(-direction * 7.0, radius * 0.5), "fire_32",
			14.0, 1.0, Color(1.0, 1.0, 1.0, 0.9), true, false, true)
	# it flares and sinks; the 2x picture is shown at half size, times the size step
	_sun.scale = Vector2.ONE * 0.5 * (radius / RADIUS) * (1.0 + 0.07 * sin(_age * 17.0))
	queue_redraw()


## Rolls on for ticks it has missed, without striking anyone on the way: it is played forward on a
## person's machine to where the server's is (see CastSpawn), and the person is not where they were.
func catch_up(ticks: int) -> void:
	for tick in ticks:
		_age += WizardPredict.DELTA
		_move(WizardPredict.DELTA)


## Rolls on, climbs a wall that blocks it, falls when there is nothing under it.
func _move(delta: float) -> void:
	var before := global_position
	_turn_if_pulled_back()
	var wall := KinematicCollision2D.new()
	var blocked := test_move(global_transform, Vector2(direction * 3.0, 0.0),
		wall) and absf(wall.get_normal().x) >= STEEP
	if blocked and _gained * direction > 0.0:
		_gained = 0.0  # the wall takes the speed that was carrying it into the wall
	if blocked and not test_move(global_transform, Vector2(0.0, -4.0)):
		_climbing += delta
		if _climbing > CLIMB_LIMIT:
			direction = -direction  # it cannot find the top: it turns back
			_climbing = 0.0
			return
		velocity = Vector2(direction * 20.0, -CLIMB * _drag)  # up the face, pressed to it
	else:
		_climbing = 0.0
		velocity.x = (direction * SPEED + _gained) * _drag
		velocity.y = minf(velocity.y + GRAVITY * delta, FALL_MAX)
		if is_on_floor():
			velocity.y = maxf(velocity.y, 0.0)
			_gained *= 1.0 - _ground_loss() * delta
	_drag = 1.0
	move_and_slide()
	_rolled += global_position.distance_to(before)


## A pull that has beaten its own roll turns it round: it goes on at the speed it really has, and
## what is left over its own roll the new way is what it has gained.
func _turn_if_pulled_back() -> void:
	var going := direction * SPEED + _gained
	if going * direction < 0.0:
		direction = -direction
		_gained = going - direction * SPEED


## The share of its gained speed the ground takes each second: what the engine's damping takes from
## a boulder rolling on it (a solid disc, whose turning is half as hard to stop as its travel).
static func _ground_loss() -> float:
	var travel: float = ProjectSettings.get_setting("physics/2d/default_linear_damp")
	var turning: float = ProjectSettings.get_setting("physics/2d/default_angular_damp")
	return (travel + 0.5 * turning) / 1.5


## The knock on a person's own wizard in a replay (the group "touchers"): this node does not run
## there, so a blow it struck on a tick of theirs is struck again on that tick, or the replay would
## play the walk without it and the next word from the server would take the body back.
func touch(body: Wizard) -> void:
	if body.replaying and _struck.has(body.input_tick - body.replay_back):
		body.push(Vector2(direction * KNOCK.x, KNOCK.y))


## Strikes every wizard and enemy it touches, hard, and throws them off ahead of it. Once in a while
## for each.
func _burn() -> void:
	if not _clear:
		_clear = (not is_instance_valid(caster)
			or not Touching.touches(_circle, global_transform, caster))
	for body: Node2D in SpellTargets.all(get_tree()):
		if not SpellTargets.affects(body) or _burnt.has(body.get_instance_id()):
			continue
		if body == SpellTargets.still_here(caster) and not _clear:
			continue
		if Touching.touches(_circle, global_transform, body):
			if body is Wizard and Elements.shield_turns(self, body):  # a Barrier turns it away, as any shot
				_burnt[body.get_instance_id()] = BURN_GAP
				continue
			_burnt[body.get_instance_id()] = BURN_GAP
			SpellTargets.hurt(body, burn, "Fire", false, true, self)
			var throw := Vector2(direction * KNOCK.x, KNOCK.y)
			if body is Mob:
				body.knock_back(throw)
			elif body is Wizard:
				body.push(throw)
				if WizardNet.is_mine(body):
					_struck[body.input_tick] = true
					_struck.erase(body.input_tick - WizardPredict.KEPT)


func _under_rain() -> bool:
	return Elements.rained_on(get_tree(), get_world_2d(), global_position)


func _in_water() -> bool:
	var pond := PondQueries.water_near(get_tree(), global_position)
	return pond != null and pond.wet_at(global_position)


func flame_shape() -> Pieces:
	var out := Pieces.new()
	out.add(_circle, global_transform)
	return out


## Put out by water or cold.
func quench() -> void:
	_go_out(true)


func _go_out(steam: bool) -> void:
	if _fading >= 0.0:
		return
	_fading = DIE
	_leave_the_groups()
	Fx.smoke(get_parent(), global_position,
		Color(0.88, 0.92, 0.96, 0.7) if steam else Color(0.3, 0.25, 0.25, 0.6), 5, 22.0,
		60.0 if steam else 20.0)


## What is going out is no fire any more, to anything.
func _leave_the_groups() -> void:
	for group: String in ["fires", "shots", "danger", "ground_watchers"]:
		remove_from_group(group)


func danger_at(point: Vector2) -> bool:
	return _fading < 0.0 and SupposedWizard.would_touch(_circle, global_transform, point)


func _draw() -> void:
	Fx.draw_glow(self, Vector2.ZERO, radius * 3.0, Color(1.0, 0.45, 0.1, 0.28))
	Fx.draw_glow(self, Vector2.ZERO, radius * 1.7, Color(1.0, 0.6, 0.2, 0.55))
	Fx.draw_glow(self, Vector2.from_angle(_turn) * radius * 0.35, radius * 0.8,
		Color(1.0, 0.9, 0.5, 0.8))


## What this fire is to everything else that cares about fire (FireQueries.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	return [{"at": global_position, "heat": 2.0, "size": 16.0, "shot": false}]


## A wind holds it back: for this frame it covers only this much of its way.
func hinder(pace: float) -> void:
	_drag = minf(_drag, pace)


## Which way it is rolling.
func heading() -> Vector2:
	return Vector2(direction, 0.0)


## A pull on it (a hole). It rolls on the ground, so only the sideways part moves it.
func pull(force: Vector2, delta: float) -> void:
	_gained += force.x * delta


## How fast it is going along the ground, whichever way.
func rolling_speed() -> float:
	return absf(direction * SPEED + _gained)


## A Barrier or a gust sends it back the other way, or on, along the ground.
func reflect(way: Vector2) -> void:
	if absf(way.x) > 0.1 and signf(way.x) != direction:
		direction = -direction
		_gained = -_gained  # what a pull gave it goes back with it


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## Rewind: its own record (`_struck`) says on which ticks it struck.


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_fading", "_clear", "_climbing", "_rolled",
		"_gained", "direction", "velocity"])


func show_standing(_said: Dictionary) -> void:
	if _fading >= 0.0:
		_leave_the_groups()
