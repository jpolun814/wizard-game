class_name PushZone
extends SpellEffect

## Push: a circle of force. Everything inside it is shoved once along the line drawn out of the
## circle: foes, the
## caster, loose rocks, and shots (which are turned back).

const LIFE := 0.5
# (it lifts the caster well above a jump, which is about 140 px)
# the shove and its delay, read at this zone's level in _begin (a level grows the shove's speed)
var shove: Dictionary = {}
var delay := 0.0

var zone_radius := 40.0  # set by the arena from the drawn circle
var aim := Vector2.RIGHT
var _pushed := false


func _begin(origin: Vector2, aim_angle: float) -> void:
	shove = Motion.of_level("Push", "throw", level)
	delay = float(shove["after"])
	add_to_group("winds")
	aim = Vector2.from_angle(aim_angle)
	_life = LIFE
	rotation = aim_angle
	Sfx.cue("Push", "whoosh", origin, -4.0)  # as loud as a Gust (its sound is a copy of the Gust's)
	# the same pale wind as a Gust and an Updraft
	var ring := PixelFx.play(get_parent(), origin, "ring", 30.0, 1.0, SpellData.SCHOOL_COLORS["Air"])
	ring.material = Fx.additive()


func _act(_delta: float) -> void:
	if not _pushed and _age > delay:
		_pushed = true
		_push_everything()


## Advances the zone's fuse on a client receiving it late from the server (see CastSpawn._catch_up),
## without applying a duplicate impulse after the server has already shoved the body (#454).
func catch_up(ticks: int) -> void:
	_age += ticks * WizardPredict.DELTA
	if _age > delay:
		_pushed = true


## Whether the shove of air is at a point (Elements: wind thins clouds away and puts small flames
## out).
func blows_at(point: Vector2) -> bool:
	return _inside(point)


func _inside(point: Vector2) -> bool:
	return point.distance_to(global_position) <= zone_radius


## Whether the shove reaches a thing's own shape.
func _on(thing: Node2D) -> bool:
	return Touching.of(thing).meets_circle(global_position, zone_radius)


func _push_everything() -> void:
	for body in Touching.touched(get_tree(), Touching.ball(zone_radius),
			Transform2D(0.0, global_position)):
		if body is Mob:
			body.knock_back(Motion.thrown(shove, aim))
		else:
			body.push(Motion.thrown(shove, aim))
	for snail in get_tree().get_nodes_in_group("snails"):
		if _on(snail):
			snail.push(Motion.thrown(shove, aim))
	for rock in get_tree().get_nodes_in_group("rocks"):
		if _on(rock):
			rock.push(Motion.thrown(shove, aim))
	for node in get_tree().get_nodes_in_group("shots"):
		if _on(node):
			node.reflect(aim)


## Gusts of wind flying out across the circle along the line (the ring is a sprite).
func _draw() -> void:
	var gust := PixelFx.frames("wind_bolt", 14.0, true)
	var frame := gust.get_frame_texture("default", int(_age * 14.0) % gust.get_frame_count("default"))
	for i in 3:
		var x := fmod(_age * 300.0 + i * zone_radius * 2.0 / 3.0, zone_radius * 2.0) - zone_radius
		draw_set_transform(Vector2(x, (i - 1) * zone_radius * 0.45))
		draw_texture(frame, -frame.get_size() * 0.5, Color(SpellData.SCHOOL_COLORS["Air"], _fade()))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
