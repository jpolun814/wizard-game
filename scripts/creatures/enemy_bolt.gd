class_name EnemyBolt
extends Area2D

## A shot fired by an enemy (a turret's bolt, a sentinel's laser). It stops at walls and hurts
## whatever it touches: a wizard, or another enemy.
## It can't hit the enemy that fired it until it has flown out of that enemy's body.

const SPEED := 300.0
const RADIUS := 6.0
const LIFE := 3.0
# the overlaps of a new shot are not known until a few physics frames have passed
const CLEAR_CHECK_AFTER := 0.05

var damage := 6
# it has flown out of its shooter's body: from then on it can hit the shooter too
var _clear := false
var _shooter: Node
var _speed := SPEED
var _velocity := Vector2.RIGHT * SPEED
var _drag := 1.0  # how much of its way it covers this frame (see hinder)
var _color := Color("#7fd8ff")
var _picture: AnimatedSprite2D
var _shape: CollisionShape2D
var _age := 0.0


## Creates a shot from an enemy toward a target point, and returns it.
static func fire(parent: Node, origin: Vector2, target: Vector2, color: Color, damage: int,
	shooter: Node = null, speed := SPEED) -> EnemyBolt:
	var bolt := EnemyBolt.new()
	bolt.global_position = origin
	var direction := (target - origin).normalized()
	bolt._speed = speed
	bolt._velocity = direction * speed
	bolt._color = color
	bolt._shooter = shooter
	bolt.damage = damage
	bolt.rotation = direction.angle()
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	bolt.add_child(shape)
	bolt.collision_mask = 7  # terrain, enemies and the player
	bolt.body_entered.connect(bolt._on_body_entered)
	bolt.add_to_group("shots")
	parent.add_child(bolt)
	bolt.add_child(Fx.trail(color, 20, 0.25, 10.0, Vector2.ZERO, "circle_05", 7.0))
	# A pixel-art shot in the shooter's color: the sprite is recolored by the mob shader.
	var shot := PixelFx.sprite("magic_bolt", 14.0)
	var recolor := ShaderMaterial.new()
	recolor.shader = load("res://scripts/creatures/mob.gdshader")
	recolor.set_shader_parameter("school_color", color)
	recolor.set_shader_parameter("tint", 1.0)
	shot.material = recolor
	bolt.add_child(shot)
	bolt._picture = shot
	bolt._shape = shape
	return bolt


## Turns the shot into a laser: long and thin, and too long to slip through a body between two
## frames.
func make_long() -> void:
	_picture.sprite_frames = PixelFx.frames("laser_bolt", 20.0, true)
	_picture.play("default")
	var capsule := CapsuleShape2D.new()
	capsule.radius = 5.0
	capsule.height = 36.0
	_shape.shape = capsule
	_shape.rotation = PI * 0.5


## A Gust, Push or Tornado turns this shot: it flies off along the new heading.
func reflect(direction: Vector2) -> void:
	_velocity = direction.normalized() * _speed
	rotation = _velocity.angle()
	Sfx.cue("enemy_bolt", "whoosh", global_position, -4.0)


## A steady pull, such as a Black Hole's. Call it every frame the pull lasts.
func pull(force: Vector2, delta: float) -> void:
	_velocity += force * delta


## A wind holds it back: for this frame it covers only this much of its way. It flies the same way.
func hinder(pace: float) -> void:
	_drag = minf(_drag, pace)


## Which way it is flying right now.
func heading() -> Vector2:
	return _velocity.normalized()


func _physics_process(delta: float) -> void:
	_age += delta
	if (_age >= CLEAR_CHECK_AFTER and not _clear
			and not get_overlapping_bodies().has(SpellTargets.still_here(_shooter))):
		_clear = true
	var from := global_position
	position += _velocity * delta * _drag
	_drag = 1.0
	# (a decoy is a shadow, with no body for the shot to enter: it is asked)
	for decoy: Decoy in get_tree().get_nodes_in_group("decoys"):
		if decoy.met_by(from, global_position, RADIUS):
			decoy.take_damage(damage, "", self)
			_burst()  # it stops there, as on any body
			return
	rotation = _velocity.angle()
	queue_redraw()
	if _age >= LIFE:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body == _shooter and not _clear:
		return
	if (body is Mob and body.is_dead()) or (body.is_in_group("wizards") and body.dead):
		return
	if Elements.shield_turns(self, body):
		return  # a Barrier turns a shot away
	if body.is_in_group("wizards"):
		body.take_damage(damage, true, true, null, self)
	elif body is Mob:
		body.take_damage(damage, "", true, self)
	_burst()  # whatever it hits, it stops there


## A small blast where it ends.
func _burst() -> void:
	PixelFx.play(get_parent(), global_position, "blast_ring", 20.0, 1.0, _color.lightened(0.4))
	queue_free()


## A soft glow in the shooter's color behind the sprite.
func _draw() -> void:
	Fx.draw_glow(self, Vector2.ZERO, 14.0, Color(_color.r, _color.g, _color.b, 0.45))
