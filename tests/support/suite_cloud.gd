class_name SuiteCloud
extends Node2D
## A cloud that is no spell's: what the world's laws ask of a cloud (scripts/spells/elements.gd: moving air thins a cloud away). It is in the
## group "clouds", answers `extent()` (its rectangle) and `dissipate()`, and records that it thinned (`dissipated`).

var dissipated := false


func _ready() -> void:
	add_to_group("clouds")


func extent() -> Rect2:
	return Rect2(global_position - Vector2(20.0, 20.0), Vector2(40.0, 40.0))


func dissipate() -> void:
	dissipated = true
