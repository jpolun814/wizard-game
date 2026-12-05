extends Node2D

## A plain flame for a check: it is a fire (group "fires") that goes out when quenched, and nothing more.

func _ready() -> void:
	add_to_group("fires")


func quench() -> void:
	queue_free()


func flame_points() -> PackedVector2Array:
	return PackedVector2Array([global_position])
