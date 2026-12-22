extends Node

## Scratch check for the backdrops redraw (run as the main scene, with a window). For each place,
## builds its Backdrop at the same camera spot and saves the picture to OUT, so before and after
## can be compared. Run: godot --path . docs/handoff/33_backdrops/backdrop_shot.tscn --audio-driver Dummy
## Not part of the game.

const OUT := "res://tmp_shots/backdrops_after"
const PLACES := ["cemetery", "graveyard", "jungle", "mountains", "ashlands", "church", "ocean"]
const CAMERA_AT := Vector2(900.0, 300.0)

var _index := 0
var _holder: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_next()


func _next() -> void:
	if _holder:
		_holder.queue_free()
	if _index >= PLACES.size():
		get_tree().quit()
		return
	_holder = Node2D.new()
	add_child(_holder)
	var backdrop := Backdrop.new()
	_holder.add_child(backdrop)
	backdrop.build(PLACES[_index])
	var camera := Camera2D.new()
	camera.position = CAMERA_AT
	camera.zoom = Vector2(1.5, 1.5)
	_holder.add_child(camera)
	camera.make_current()
	_take(PLACES[_index])


func _take(place: String) -> void:
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, place])
	print("saved ", place)
	_index += 1
	_next()
