extends Node

## Captures the rings on the person's wizard (scratch check, run as the main scene).
## Starts the spell lab, takes a picture with no stroke held, then holds the person's right button (Aquamagy)
## on a stroke and takes pictures at fixed times into the hold, then the dark, then a faded (Sneak) body.
## Pictures go to OUT.

const OUT := "C:/Users/Jordan Polun/AppData/Local/Temp/claude/s/635867581260/scratchpad"
const HALF := 150  # half the crop size, in screen pixels
const BOX := Vector2(1288.0, 790.0)  # the wizard's body on screen in the lab at start
const SCHOOL := Color("#d8e4ee")  # Air
const SHOTS := [[4.05, "pulse_peak.png"], [4.35, "pulse_fade.png"]]

var _t := 0.0
var _stage := 0
var _next := 0
var _player: Wizard


func _ready() -> void:
	add_child(load("res://scenes/lab.tscn").instantiate())


func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t > 4.0:
		_player = get_tree().get_first_node_in_group("player") as Wizard
		_stage = 1
		_take("off_light.png")
	elif _stage == 1 and _t > 1.0:
		var center := _player.center()
		var points := PackedVector2Array()
		for k in 12:
			points.append(center + Vector2(k * 5.0, 0.0))
		_player.pen.begin(points, 4, 8.0)
		_player.cast_color = SCHOOL
		_t = 0.0
		_stage = 2
	elif _stage == 2:
		if _next < SHOTS.size() and _t > SHOTS[_next][0]:
			_take(SHOTS[_next][1])
			_next += 1
		elif _next >= SHOTS.size() and _t > 3.4:
			var night := get_tree().get_first_node_in_group("darkness")
			if night is CanvasItem:
				night.visible = true
			_stage = 3
			_take("held_dark.png")
	elif _stage == 3 and _t > 4.0:
		_player.fade_time = 30.0
		_stage = 4
	elif _stage == 4 and _t > 4.4:
		_stage = 5
		_take("held_faded.png")


func _take(name: String) -> void:
	await RenderingServer.frame_post_draw
	var screen := get_viewport().get_texture().get_image()
	screen.save_png("%s/full_%s" % [OUT, name])
	var rect := Rect2i(int(BOX.x) - HALF, int(BOX.y) - HALF, HALF * 2, HALF * 2)
	screen.get_region(rect).save_png("%s/%s" % [OUT, name])
	print("saved %s, held: %s" % [name, str(_player.pen.active())])
	if name == "held_faded.png":
		get_tree().quit()
