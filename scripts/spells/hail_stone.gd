class_name HailStone
extends Area2D

## One stone of a Hailstorm, falling. It stops at the first ground or platform it meets, and hurts
## the first body it meets before that. It is a shot like any other
## (the group "shots"): wind holds it back or turns it, a hole pulls it, a Barrier turns it away.

const FALL_SPEED := 640.0
const HARM := 5
const LIFE := 3.0  # seconds it falls before it is gone
const ART := preload("res://art/fx/hailstone.png")

var caster: Node
var harm := float(HARM)
## The fractions the storm's stones still owe each body (shared by the stones of one storm).
var owed := {}
var cast_source: Object  # what its storm's stones all hit as; none for a stone on its own
var _spent := false
var _age := 0.0
var _v := Vector2(0.0, FALL_SPEED)  # where it is going, each second
# how much of its way it covers this frame (a wind holds it back)
var _drag := 1.0

func _ready() -> void:
	add_to_group("shots")
	collision_layer = 0
	collision_mask = 1 | 2 | 4 | 16  # ground, enemies, wizards and platforms
	var box := RectangleShape2D.new()
	box.size = Vector2(8, 10)
	var holder := CollisionShape2D.new()
	holder.shape = box
	add_child(holder)
	var picture := Sprite2D.new()
	picture.texture = ART
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(picture)
	body_entered.connect(_on_hit)


## What a stone deals: the storm's grown harm (set by the Hailstorm), rounded for the damage call.
func damage() -> int:
	return roundi(harm)


func _physics_process(delta: float) -> void:
	_age += delta
	position += _v * _drag * delta
	_drag = 1.0
	if _age > LIFE:
		queue_free()


func _on_hit(body: Node2D) -> void:
	if _spent:
		return
	_spent = true
	if body.is_in_group("wizards"):
		if body.dead:
			_spent = false
			return
		if Elements.shield_turns(self, body):
			return
		MatchStats.of(self).strike(self, "Water")
		body.take_damage(_blow(body), true, true, hit_source(), self)
	elif body is Mob:
		if body.is_dead():
			_spent = false
			return
		MatchStats.of(self).strike(self, "Water")
		body.take_damage(_blow(body), "Water", true, self)
	MatchStats.of(self).strike(null)  # (a blow that was turned away is no longer waiting)
	_shatter()


## The stones of one storm are one source of harm (see Wizard.take_damage).
func hit_source() -> Object:
	return cast_source if cast_source != null else self


## What this stone's blow comes to on a body.
func _blow(body: Node2D) -> int:
	return SpellTargets.under_the_laws(body, WholeHits.take(owed, body, harm), "Water", self)


func _shatter() -> void:
	Shatter.spawn(get_parent(), global_position, Color("#cdeeff"))
	Sfx.cue("Hailstorm", "shatter", global_position, -14.0)
	queue_free()


## An Octopus arm bats it out of the air (`Octopus._bat`).
func deflected() -> void:
	_shatter()


## A wind holds it back: for this frame it covers only this much of its way. It falls the same way.
func hinder(pace: float) -> void:
	_drag = minf(_drag, pace)


## Which way it is going right now.
func heading() -> Vector2:
	return _v.normalized()


## Something pulls it (a hole): the pull is taken into its own speed, as any shot's is.
func pull(force: Vector2, delta: float) -> void:
	_v += force * delta


## A gust or a Barrier turns it: it goes on the new way at the speed it had.
func reflect(direction: Vector2) -> void:
	_v = direction.normalized() * _v.length()
	_spent = false
