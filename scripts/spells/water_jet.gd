class_name WaterJet
extends Node2D

## Water Jet: a cone drawn like Fire Breath's, with its point where the water leaves you and its
## mouth the way it should spray. A hard stream pours from the
## end of the caster's staff for a moment, like a hose. It does no harm. It pushes back whatever it
## hits (wizards, creatures, loose rocks, shots), leaves a wizard wet, puts
## out flames, and washes an oil slick away. The ground and stone walls stop it.

const LIFE := 1.4          # how long the water pours
const TICK := 0.1          # how often it works on what it touches
const MIN_SPREAD := 0.12   # a hose: far narrower than a breath
const MAX_SPREAD := 0.5
const MIN_REACH := 220.0
const MAX_REACH := 420.0
const DROP_SPEED := 980.0
const DROP_RATE := 220.0   # drops a second: a solid stream, not a spray of drops
const DRAG := 0.5
const DROPLET := Vector2(4.0, 5.0)  # the picture of a drop (Fx.pixel_drop)
const STRETCHES := 18            # the stretches the stream is laid and drawn in
const FADE := 0.35               # seconds the stream takes to fade once it stops pouring
# the speed it shoves a wizard along: a wizard on the ground can only just walk against it, one in
# the air is carried
const PUSH := 760.0
const PUSH_UP := 140.0      # and a little up, so a wizard is lifted off the ground
const MOB_PUSH := 620.0

# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var dice: RandomNumberGenerator
var caster: Wizard
var aim := 0.0
var spread := 0.5
var reach := 190.0
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var turned_at_cast := 0.0  # which way the caster was turned as it went off (see SpellCast)
var push := PUSH  # grown with the level in _ready
var _age := 0.0
var _tick := 0.0
var _emit := 0.0
var _way := 1.0  # which way they are turned now, kept for when there is no one to ask
var _mouth := Vector2.ZERO
var _drops: Array = []  # each is {pos, vel, age, life, size, stopped}
# the stream as it was last laid: its path, its width along it, and whether stone stops it
var _centers := PackedVector2Array()
var _widths := PackedFloat32Array()
var _blocked := false
var _turned := {}       # the shots already turned, so each is turned once
var _ended := -1.0

func _ready() -> void:
	push = Spell.grown_for("Water Jet", "push", PUSH, level)
	if not (is_finite(aim) and is_finite(spread) and is_finite(reach)):
		aim = 0.0 if not is_finite(aim) else aim
		spread = MIN_SPREAD if not is_finite(spread) else spread
		reach = MIN_REACH if not is_finite(reach) else reach
	spread = clampf(spread, MIN_SPREAD, MAX_SPREAD)
	reach = clampf(reach, MIN_REACH, MAX_REACH)
	# (by the cast and not by the body: the word of its turn may not have come to this machine yet)
	if turned_at_cast == 0.0:
		turned_at_cast = WizardStance.turned(caster) if is_instance_valid(caster) else 1.0
	_way = turned_at_cast
	if is_instance_valid(caster):
		caster.pose.stand_turned(_way)
	position = Vector2.ZERO  # the drops live in world space
	add_to_group("lasting")
	add_to_group("waters")
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mouth = (SpellCast.start_of(SpellData.spells["Water Jet"], caster, aim,
			WizardStance.launch_tip(caster, _way)) if is_instance_valid(caster) else global_position)
	Sfx.cue("Water Jet", "jet", _mouth)


func _physics_process(delta: float) -> void:
	_age += delta
	var pouring := _age < LIFE and is_instance_valid(caster) and not caster.dead
	if not pouring and _ended < 0.0:
		_ended = _age
	if pouring:
		_way = WizardStance.turned(caster)
		WizardShow.thrust(caster, 0.15)  # the staff stays pointed out while the water pours
		_mouth = SpellCast.start_from(caster, WizardStance.tip(caster))
		_emit += delta * DROP_RATE
		var born := int(_emit)
		for k in born:
			# spread along the way it has flown since the last frame: a stream, not clumps
			_spawn_drop(delta * (1.0 - float(k) / born))
		_emit -= born
	_move_drops(delta)
	_lay_stream()
	_tick -= delta
	if _tick <= 0.0 and not _drops.is_empty():
		_tick = TICK
		_work()
	if not pouring and _drops.is_empty():
		queue_free()
	queue_redraw()


## The way the water leaves the staff now: the drawn direction, mirrored if the caster has turned
## round since it went off (see `WizardStance.turned`).
func _direction() -> Vector2:
	var drawn := Vector2.from_angle(aim)
	return Vector2(drawn.x * turned_at_cast * _way, drawn.y)


func _spawn_drop(head_start: float) -> void:
	var velocity := _direction().rotated(dice.randf_range(-0.5,
		0.5) * spread) * DROP_SPEED * dice.randf_range(0.85, 1.1)
	_drops.append({"pos": _mouth + velocity * head_start, "vel": velocity, "age": 0.0,
		"life": reach / DROP_SPEED * 1.3, "size": dice.randf_range(0.8, 1.3), "stopped": false})


func _move_drops(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	for drop in _drops:
		drop["age"] += delta
		if drop["stopped"]:
			continue
		var step: Vector2 = drop["vel"] * delta
		var query := PhysicsRayQueryParameters2D.create(drop["pos"], drop["pos"] + step)
		query.collision_mask = 1  # the ground and stone walls
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			drop["pos"] += step
			drop["vel"] *= 1.0 - DRAG * delta
			drop["vel"].y += 200.0 * delta  # water falls
		else:
			drop["pos"] = hit["position"]
			drop["stopped"] = true
			drop["age"] = maxf(drop["age"], drop["life"] * 0.7)
			if Dice.looks.randf() < 0.25:
				Fx.burst(get_parent(), drop["pos"], Color(0.75, 0.9, 1.0, 0.9), 3, 70.0, 0.3, false)
	_drops = _drops.filter(func(drop: Dictionary) -> bool: return drop["age"] < drop["life"])


## How many times its size a drop's droplet is drawn (whole times, so the pixels stay pixels).
static func _scale_of(drop: Dictionary) -> float:
	return 1.0 if drop["size"] < 1.1 else 2.0


## Half the height of the droplet's picture: how far a drop reaches.
static func _radius(drop: Dictionary) -> float:
	return DROPLET.y * 0.5 * _scale_of(drop)


## Lays the stream as it runs now: the path the water takes from the staff (it sags a little), as
## far as the foremost drop, stopping at the ground or a wall, and how wide it is along the way. It
## begins as a point at the gem, swells, and thins away at its free end. What is drawn of it and
## what it touches are both read from this.
func _lay_stream() -> void:
	_centers = PackedVector2Array()
	_widths = PackedFloat32Array()
	_blocked = false
	if _ended >= 0.0 and _age - _ended >= FADE:
		return  # (it has faded from sight: only the droplets still fly)
	var front := 0.0
	for drop in _drops:
		if not drop["stopped"]:
			front = maxf(front, (drop["pos"] - _mouth).length())
	front = minf(front, reach)
	if front <= 6.0:
		return
	var heading := _direction().normalized()
	var space := get_world_2d().direct_space_state
	var spot := _mouth
	var step := front / STRETCHES
	_centers.append(spot)
	for k in STRETCHES:
		var u := float(k + 1) / STRETCHES
		var next := _mouth + heading * step * (k + 1) + Vector2(0.0, u * u * front * 0.045)
		var query := PhysicsRayQueryParameters2D.create(spot, next)
		query.collision_mask = 1  # the ground and stone walls
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			_centers.append(hit["position"])
			_blocked = true
			break
		_centers.append(next)
		spot = next
	var count := _centers.size()
	for k in count:
		var u := float(k) / maxf(count - 1, 1)
		var span := float(k) / STRETCHES
		var width := (4.0 + 26.0 * pow(span,
			0.5)) + sin(_age * 30.0 + span * 8.0) * 2.0 * minf(span * 4.0, 1.0)
		if not _blocked:
			width *= 1.0 - 0.75 * smoothstep(0.7, 1.0, u)  # the free end thins away
		_widths.append(maxf(width, 4.0))


## Each stretch of the stream as it is drawn: a box along it, as wide as its tiles.
func _stretches() -> Array:
	var out := []
	for k in _centers.size() - 1:
		var way := _centers[k + 1] - _centers[k]
		if way.length() >= 0.1:
			out.append([Vector2(way.length(), _wide(k)),
				Transform2D(way.angle(), _centers[k] + way * 0.5)])
	return out


## How wide stretch `k` of the stream is: the width of its tiles half way along it.
func _wide(k: int) -> float:
	return WaterPixels.tile_width((_widths[k] + _widths[k + 1]) * 0.5)


## Whether the water meets a hitbox: the stream, or a droplet flying beside it.
func _meets(hitbox: Touching, stretches: Array) -> bool:
	for stretch: Array in stretches:
		if hitbox.meets(Touching.box(stretch[0]), stretch[1]):
			return true
	for drop in _drops:
		if not drop["stopped"] and hitbox.meets_circle(drop["pos"], _radius(drop)):
			return true
	return false


## Whether the water meets a flame: the stream or a droplet, wherever on it (see Elements).
func washes(flame: Touching) -> bool:
	return _meets(flame, _stretches())


## Whether the water is at a point (see Elements).
func wets(point: Vector2) -> bool:
	for drop in _drops:
		if (not drop["stopped"] and drop["age"] > 0.1
				and point.distance_to(drop["pos"]) < _radius(drop)):
			return true
	for k in _centers.size() - 1:
		var near := Geometry2D.get_closest_point_to_segment(point, _centers[k], _centers[k + 1])
		if near.distance_to(point) < _wide(k) * 0.5:
			return true
	return false


## What the stream does to whatever it touches: one push each time, however much of it is on them.
func _work() -> void:
	var stretches := _stretches()
	var heading := _direction().normalized()
	for body in SpellTargets.all(get_tree()):
		if body == caster or not _meets(Touching.of(body), stretches):
			continue
		Substances.soak(body)  # (wherever on them it meets: `wets` is asked of a point)
		if body is Mob:
			body.knock_back(heading * MOB_PUSH)
		else:
			body.push(Vector2(heading.x * push, minf(heading.y * push, 0.0) - PUSH_UP))
	var tree := get_tree()
	for rock in tree.get_nodes_in_group("rocks"):
		if _meets(Touching.of(rock), stretches):
			rock.push(heading * push)
	for shot: Node2D in tree.get_nodes_in_group("shots"):
		if (not is_instance_valid(shot) or shot.is_in_group("fires")  # (water puts those out)
				or _turned.has(shot) or not shot.has_method("reflect")):
			continue
		if _meets(Touching.of(shot), stretches):
			_turned[shot] = true
			shot.reflect(heading)


## The water is drawn as the ponds and the Geyser draw theirs (Pond.WATER_*): a solid body shaded
## from light on its upper side to dark on its lower, with a bright
## edge, running out of the staff along the way the water flies and widening as it goes, and the
## droplets of water flung off it and the mist about it.
func _draw() -> void:
	if _drops.is_empty():
		return
	if _centers.size() > 1:
		_draw_body()
	var droplet := Fx.pixel_drop()
	var mist := Fx.tex("smoke_01")
	for drop in _drops:
		var t: float = clampf(drop["age"] / drop["life"], 0.0, 1.0)
		var scale_up := _scale_of(drop)
		var spot: Vector2 = (drop["pos"]).round()
		draw_texture_rect(droplet,
			Rect2(spot - DROPLET * 0.5 * scale_up, DROPLET * scale_up), false,
			Color(1.0, 1.0, 1.0, 0.95 * (1.0 - t * 0.7)))
		if int(drop["pos"].x + drop["pos"].y) % 4 == 0:
			var puff := 12.0 + 18.0 * t
			draw_texture_rect(mist, Rect2(drop["pos"] - Vector2(puff, puff), Vector2(puff, puff) * 2.0),
				false, Color(0.85, 0.95, 1.0, 0.18 * (1.0 - t)))


## The stream itself, a ribbon along the way it was laid (see `_lay_stream`); where it meets the
## ground or a wall it splashes.
func _draw_body() -> void:
	var fade := 1.0 if _ended < 0.0 else clampf(1.0 - (_age - _ended) / FADE, 0.0, 1.0)
	var count := _centers.size()
	var alphas := PackedFloat32Array()
	for k in count:
		var u := float(k) / maxf(count - 1, 1)
		var alpha := clampf(0.45 + float(k) / STRETCHES * 6.0, 0.0, 1.0) * fade
		if not _blocked:
			alpha *= 1.0 - 0.85 * smoothstep(0.75, 1.0, u)
		alphas.append(alpha)
	WaterPixels.stream(self, _centers, _widths, alphas, _age)
	# a small bright burst where it leaves the gem, so it comes out of it
	var glow := Fx.tex("light_01")
	draw_texture_rect(glow, Rect2(_mouth - Vector2(14, 14), Vector2(28, 28)), false,
		Color(0.75, 0.92, 1.0, 0.8 * fade))
	if _blocked:  # and where it strikes
		var end := _centers[count - 1]
		draw_texture_rect(glow, Rect2(end - Vector2(20, 20), Vector2(40, 40)), false,
			Color(0.8, 0.93, 1.0, 0.6 * fade))
