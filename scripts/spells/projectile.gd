class_name Projectile
extends SpellEffect

## A shot that flies from the caster: the base of Ignite's Fireball, Frostbolt's IceSpear, the
## Pebble and the Thorn. It hits the first body or
## wall in its way. It can't hit the one who cast it until it has flown out of their body.

# in the open sky the air stands still while the wizards fall through it, so a shot rises, ever
# faster, against the fall (px/s each second)
const SKY_LIFT := 1000.0
# (it leaves the staff's gem, not the body's middle, so a runner would otherwise catch up with their
# own shot at once) # the overlaps of a new shot are not known until a few physics frames have
# passed
const CLEAR_CHECK_AFTER := 0.3

var aim := Vector2.RIGHT
# the gem of the staff it leaves, in the world; until it has flown clear of it, the part of the
# picture behind it is not drawn
var emerge_from := Vector2.INF
var _pulled := Vector2.ZERO  # a pull (a Black Hole's) bends the flight, on top of the aim
var _spent := false
# how much of its way it covers this frame: a wind that holds it back (Headwind) sets it lower, each
# frame it blows
var _drag := 1.0
var _lift := 0.0  # how fast the fall has left it behind, upward
var _clear := false  # it has flown out of its caster's body: from then on it can hit the caster too
var _trail: CPUParticles2D
var _emerging: Array = []  # [sprite, the material it had]


## What every shot does when it is cast: it flies along the aim, joins the groups that wind and
## holes in the world look for, and gets hurt by what it hits.
func _launch(aim_angle: float, box: Vector2) -> void:
	aim = Vector2.from_angle(aim_angle)
	add_to_group("projectiles")
	add_to_group("shots")
	rotation = aim_angle
	var shape := RectangleShape2D.new()
	shape.size = box
	_add_shape(shape)
	body_entered.connect(_on_hit)


## Whether it lands on a wizard even in the moment of safety after a hit: a volley of thorns, each
## of which counts.
func lands_through_grace() -> bool:
	return false


## How hard it hits: each kind of shot says its own.
func damage() -> int:
	return 0


## Half of how thick it is across its flight: its own shape's, as big as it is drawn.
func half_thick() -> float:
	var owner := get_shape_owners()[0]
	return shape_owner_get_shape(owner, 0).get_rect().size.y * 0.5 * absf(scale.x)


## How fast and which way it is moving: each kind of shot says its own.
func velocity() -> Vector2:
	return Vector2.ZERO


## A steady pull, such as a Black Hole's. Call it every frame the pull lasts.
func pull(force: Vector2, delta: float) -> void:
	_pulled += force * delta


## Which way it is flying right now.
func heading() -> Vector2:
	return aim


## A wind holds it back: for this frame it covers only this much of its way. It flies the same way.
func hinder(pace: float) -> void:
	_drag = minf(_drag, pace)


## How much of this frame's time it flies: less when a wind holds it back. A kind of shot that moves
## in its own way takes its whole step by this, its fall included, once a frame.
func _flying_time(delta: float) -> float:
	var flown := delta * _drag
	_drag = 1.0
	return flown


## How much faster upward the fall leaves it this frame: a shot of someone who flies rises (see
## SKY_LIFT). Every kind of shot takes it, a kind that moves in its own way too.
func _sky_gain(delta: float) -> float:
	# (the one who fired it may be gone: a fallen wizard fades away)
	if is_instance_valid(caster) and caster is Wizard and caster.flying:
		return SKY_LIFT * delta
	return 0.0


func _act(delta: float) -> void:
	_emerge()
	if (_age >= CLEAR_CHECK_AFTER and not _clear
			and not get_overlapping_bodies().has(SpellTargets.still_here(caster))):
		_clear = true
	_lift += _sky_gain(delta)
	position += (velocity() + _pulled + Vector2(0.0, -_lift)) * _flying_time(delta)
	rotation = aim.angle()


## While a shot is still leaving the staff, its pictures are cut off at the gem, so it comes out of
## the staff and is not seen lying over the wizard.
func _emerge() -> void:
	if emerge_from == Vector2.INF:
		return
	if _emerging.is_empty() and _age < 0.1:
		var first := _age < 0.03 and not has_meta(&"emerge_set")
		if first:
			set_meta(&"emerge_set", true)
			for child in get_children():
				if child is Sprite2D or child is AnimatedSprite2D:
					var shaded := ShaderMaterial.new()
					var additive := (child.material is CanvasItemMaterial
							and (child.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD)
					shaded.shader = load(
						"res://scripts/fx/emerge_add.gdshader" if additive else "res://scripts/fx/emerge.gdshader"
					)
					shaded.set_shader_parameter("gem", emerge_from)
					shaded.set_shader_parameter("way", aim)
					_emerging.append([child, child.material])
					child.material = shaded
	if not _emerging.is_empty() and _age >= 0.12:
		for pair in _emerging:
			if is_instance_valid(pair[0]):
				pair[0].material = pair[1]
		_emerging.clear()
		emerge_from = Vector2.INF


## Whether it can strike this body now: its caster only once it has flown out of them.
func can_hit(body: Node2D) -> bool:
	return body != caster or _clear


func _on_hit(body: Node2D) -> void:
	if _spent or not can_hit(body):
		return  # the one who cast it is safe from it until it has flown clear of them
	if Elements.shield_turns(self, body):
		return  # a Barrier turns a shot away
	if body.is_in_group("wizards"):
		if body.dead:
			return
		_spent = true
		MatchStats.of(self).strike(self, _school())
		_hurt_wizard(body)
		MatchStats.of(self).strike(null)  # (a blow that was turned away is no longer waiting)
	elif body is Mob:
		if body.is_dead():
			return
		_spent = true
		MatchStats.of(self).strike(self, _school())
		_hurt_mob(body)
		MatchStats.of(self).strike(null)  # (a blow that was turned away is no longer waiting)
	else:
		_spent = true  # terrain, walls and stone slabs stop it
	_impact_effect()
	_finish()


## What a wizard is dealt: the hit, which a thorn's volley lets land through the moment of safety
## that follows a blow.
func _hurt_wizard(wizard: Wizard) -> void:
	# (a shot is one cast, one blow: it has a safety of its own)
	var amount := SpellTargets.under_the_laws(wizard, damage(), _school(), self)
	wizard.take_damage(amount, not lands_through_grace(), true,
		null if lands_through_grace() else self, self)


## What a creature is dealt.
func _hurt_mob(mob: Mob) -> void:
	mob.take_damage(SpellTargets.under_the_laws(mob, damage(), _school(), self), _school(), true,
		self)


## What is seen and heard where the shot lands: each kind of shot has its own.
func _impact_effect() -> void:
	pass


## A Gust, Push or Tornado turns this shot: it flies off along the new heading.
func reflect(direction: Vector2) -> void:
	aim = direction.normalized()
	_age = 0.2  # it may hit whoever is in front of it straight away
	_spent = false
	Fx.burst(get_parent(), global_position, Color("#d9b8ff"), 8, 120.0, 0.3, true)
	Sfx.cue(spell, "turned", global_position, -4.0)


## A spent shot's trail is let go to finish fading rather than vanishing with it.
func _finish() -> void:
	if _trail:
		var trail := _trail
		_trail = null
		trail.emitting = false
		trail.reparent(get_parent())
		get_tree().create_timer(trail.lifetime + 0.1).timeout.connect(trail.queue_free)
	queue_free()
