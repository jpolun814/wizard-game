class_name Pebble
extends Projectile

## Pebble: a small stone, slung along the drawn line. Unlike a fireball or an ice spear it falls as
## it flies, so it can be lobbed over a wall.
## It hits the first body or the ground in its way.

const SPEED := 1050.0
const HARM := 5
const FLIGHT := 2.5
const FALL := 760.0          # pixels a second it gains downward, every second
const ART := preload("res://art/fx/pebble_x2.png")  # the 2x art, shown at half size

var harm: float = HARM  # grown with the level in _begin

var _v := Vector2.ZERO
var _picture: Sprite2D


func _begin(origin: Vector2, aim_angle: float) -> void:
	harm = grown("harm", HARM)
	scale = Vector2.ONE * Spell.grown_for("Pebble", "size", 1.0, level)
	aim = Vector2.from_angle(aim_angle)
	_v = aim * SPEED
	add_to_group("projectiles")
	add_to_group("shots")
	_life = FLIGHT
	var box := RectangleShape2D.new()
	box.size = Vector2(10, 10)
	_add_shape(box)
	body_entered.connect(_on_hit)
	_picture = Sprite2D.new()
	_picture.texture = ART
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.scale = Vector2(0.5, 0.5)
	add_child(_picture)
	Sfx.cue("Pebble", "whoosh", origin, -4.0)


func damage() -> int:
	return roundi(harm)


func velocity() -> Vector2:
	return _v


func _act(delta: float) -> void:
	if (_age >= CLEAR_CHECK_AFTER and not _clear
			and not get_overlapping_bodies().has(SpellTargets.still_here(caster))):
		_clear = true
	var flown := _flying_time(delta)
	_v.y += FALL * flown - _sky_gain(delta)
	position += (_v + _pulled) * flown
	aim = _v.normalized()
	_picture.rotation = _age * 9.0  # it tumbles


## A turned stone flies off along the new heading, with the speed it had.
func reflect(direction: Vector2) -> void:
	_v = direction.normalized() * _v.length()
	super.reflect(direction)


func _impact_effect() -> void:
	Fx.burst(get_parent(), global_position, Color("#a89270"), 5, 70.0, 0.3, false)
	Sfx.cue("Pebble", "rocks", global_position, -6.0)
