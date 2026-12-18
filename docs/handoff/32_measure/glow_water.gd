extends Node

## Scratch check: the wizard stands in the lab's pond, holds a charge to full, and the whole screen is saved.
## Pictures go to OUT as water_*.png.

const OUT := "C:/Users/Jordan Polun/AppData/Local/Temp/claude/s/635867581260/scratchpad"
const SCHOOL := Color(0.3, 0.6, 1.0)

var _t := 0.0
var _stage := 0
var _player: Wizard


func _ready() -> void:
	add_child(load("res://scenes/lab.tscn").instantiate())


func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t > 4.0:
		_player = get_tree().get_first_node_in_group("player") as Wizard
		_player.global_position = Vector2(ArenaGen.column_x(8), ArenaGen.GROUND_Y - 120.0)
		_stage = 1
		_t = 0.0
	elif _stage == 1 and _t > 2.5:
		var center := _player.center()
		var points := PackedVector2Array()
		for k in 12:
			points.append(center + Vector2(k * 5.0, 0.0))
		_player.pen.begin(points, 2, 8.0)
		_player.cast_color = SCHOOL
		_stage = 2
		_t = 0.0
	elif _stage == 2 and _t > 3.8:
		_stage = 3
		_take("water_full.png")
	elif _stage == 3 and _t > 0.3:
		_take("water_full_b.png")
		_stage = 4


func _take(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s" % [OUT, name])
	print("saved %s, in water: %s, pos %s" % [name, str(_player.global_position), str(_player.pen.active())])
	if name == "water_full_b.png":
		get_tree().quit()
