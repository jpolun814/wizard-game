class_name FallingRock
extends Node2D

## A rock that has broken loose from the roof of a cavern and drops. It hurts whoever it strikes on
## the way down (once), and bursts into
## dust on the ground. It is the stalactites' own fall and the cave-ins' rubble.

const GRAVITY := 1400.0
const DAMAGE := 10
const SPRITE := preload("res://art/props/rock_spike_1.png")
# the spike in that picture, point down, about the picture's middle: its hitbox
const SPIKE: Array[Vector2] = [Vector2(-12.0, -16.0), Vector2(13.0, -16.0), Vector2(0.5, 16.0)]

var tint := Color(1, 1, 1)  ## set by the cave: the color of the ground's own rock
var _speed := 0.0
var _ground_y := 0.0
var _struck := false
var _drag := 1.0         # how much of its way it covers this frame (a wind holds it back)
var _side := 0.0         # a sideways drift, once it is shoved
var _turned := 0.0       # seconds since a Barrier turned it, so it is not turned again at once
var _spike := ConvexPolygonShape2D.new()
var _fall := RectangleShape2D.new()  # the way it has still to go (see danger_at)


func _ready() -> void:
	add_to_group("danger")
	add_to_group("shots")  # a stone falling on someone is a shot like any other
	z_index = 3
	var sprite := Sprite2D.new()
	sprite.texture = SPRITE
	sprite.flip_v = true  # its point is down, as a stalactite's is
	sprite.modulate = tint
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	_spike.points = PackedVector2Array(SPIKE)
	add_child(ShapeView.area(_spike))
	_ground_y = SpellTargets.ground_below(get_world_2d(), global_position + Vector2(0.0, 24.0)).y


func _physics_process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_physics_body(delta)
	PerfTimer.end(&"scenery")


## The body of _physics_process (the wrapper above times it for the performance recorder).
func _physics_body(delta: float) -> void:
	_speed += GRAVITY * delta
	_turned = maxf(_turned - delta, 0.0)
	global_position += (Vector2(_side, _speed) * _drag) * delta
	if absf(_side) > 1.0:
		# (it has moved over other ground)
		_ground_y = SpellTargets.ground_below(get_world_2d(), global_position + Vector2(0.0, 24.0)).y
	_drag = 1.0
	if not _struck:
		for body: Node2D in SpellTargets.all(get_tree()):
			if (Touching.touches(_spike, global_transform, body)
					and not (body is Wizard and body.is_likeness())):
				# a Barrier turns it away
				if body is Wizard and _turned <= 0.0 and Elements.shield_turns(self, body):
					_turned = 0.5
					break
				_struck = true
				SpellTargets.hurt(body, DAMAGE, "Earth")
				break
	if global_position.y >= _ground_y - 8.0:
		Fx.smoke(get_parent(), Vector2(global_position.x, _ground_y), Color(0.45, 0.42, 0.4, 0.7), 4,
			30.0, 30.0)
		Fx.burst(get_parent(), Vector2(global_position.x, _ground_y - 6.0), Color(0.55, 0.5, 0.45), 8,
			140.0, 0.5)
		Sfx.cue("falling_rock", "rocks", global_position, -6.0)
		queue_free()


## True where it would strike someone standing, on what is left of its fall.
func danger_at(point: Vector2) -> bool:
	var bounds := _spike.get_rect()
	var deep := maxf(_ground_y + 8.0 - global_position.y, bounds.end.y) - bounds.position.y
	_fall.size = Vector2(bounds.size.x, deep)
	var middle := global_position + Vector2(bounds.get_center().x, bounds.position.y + deep * 0.5)
	return SupposedWizard.would_touch(_fall, Transform2D(0.0, middle), point)


## A wind holds it back: for this frame it covers only this much of its way.
func hinder(pace: float) -> void:
	_drag = minf(_drag, pace)


## Which way it is going.
func heading() -> Vector2:
	return Vector2(_side, _speed).normalized()


## A pull on it (a hole): taken into its own speed, as any shot's is.
func pull(force: Vector2, delta: float) -> void:
	_side += force.x * delta
	_speed += force.y * delta


## A shove or a Barrier sends it off sideways, as fast as it was falling, and slower than that.
func reflect(way: Vector2) -> void:
	_side = way.x * maxf(_speed, 200.0) * 0.6
