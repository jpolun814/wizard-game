class_name Crypt
extends Node2D

## A small stone tomb of the graveyard: a dark doorway between two pillars of grave fire and two
## gargoyles, with a page lying in front of it and a skeleton on guard (the
## world raises the guard). It is only to be seen: its origin is on the ground at the middle of the
## doorway.

const DOOR := preload("res://art/props/door.png")
# (both drawn by tools/wizard_parts/scenery.py)
const GARGOYLE := preload("res://art/props/gargoyle.png")
const PILLAR := preload("res://art/props/crypt_pillar.png")


func _ready() -> void:
	z_index = -1
	for side in [-1.0, 1.0]:
		var pillar := Sprite2D.new()
		pillar.texture = PILLAR
		pillar.offset = Vector2(0.0, -PILLAR.get_height() * 0.5 + 3.0)
		pillar.position = Vector2(side * 56.0, 0.0)
		add_child(pillar)
		var gargoyle := Sprite2D.new()
		gargoyle.texture = GARGOYLE
		gargoyle.offset = Vector2(0.0, -GARGOYLE.get_height() * 0.5 + 3.0)
		gargoyle.position = Vector2(side * 104.0, 0.0)
		gargoyle.flip_h = side < 0.0  # each faces away from the door
		add_child(gargoyle)
	var door := Sprite2D.new()
	door.texture = DOOR
	door.offset = Vector2(0.0, -DOOR.get_height() * 0.5 + 1.0)
	door.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(door)
