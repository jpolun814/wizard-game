class_name SuiteMob
extends Node2D
## A creature that is no creature: the parts a spell's blow asks of an enemy (SpellTargets.hurt, Damage.laws): it is in the group "mobs", takes
## a blow with its school and its harm, can be frozen and thawed, and can be wet. It records the harm it took (`harm`) and the school of the last
## blow (`last_school`), so a test can judge what a law did to the blow. Nothing else of a creature is here.

var harm := 0
var last_school := ""
var wet_time := 0.0
var oiled_time := 0.0    # oil on it (Substances.oil): an oiled body burns twice as long
var burning_time := 0.0  # fire on it (Substances.ignite)
var _frozen := false
var _dead := false


func _ready() -> void:
	add_to_group("mobs")


func center() -> Vector2:
	return global_position


func is_dead() -> bool:
	return _dead


func take_damage(amount: int, school := "", _shot := false, _by: Node = null) -> void:
	harm += amount
	last_school = school


func freeze(seconds: float) -> bool:
	_frozen = seconds > 0.0
	return true


func is_frozen() -> bool:
	return _frozen


func thaw() -> void:
	_frozen = false


func is_wet() -> bool:
	return wet_time > 0.0


func knock_back(_impulse: Vector2) -> void:
	pass


func push(_impulse: Vector2) -> void:
	pass
