class_name ScreenFlash
extends CanvasLayer
## A flash of bright light over the whole screen, twice in a quick flicker, the way lightning lights
## up a night (owner, 2026-11-22: Spark and Jolt do it, which is what
## makes them lights). It is felt less the farther one is from where the bolt struck, and nobody is
## hurt by it. It is made on every machine, the dedicated server too: who it lets see through an
## eclipse is judged by how near each one is (`lifting_at`), and the screen of the person at this
## machine is brightened by how near they are.

const REACH := 1100.0       # past this far from the bolt the person sees no flash
const FLICKER := [0.0, 0.07, 0.13, 0.5]  # seconds: up, down, up again, then away
const WHITE := Color(0.9, 0.93, 1.0)

var glare := 0.0 : set = _set_glare  # how bright the screen is from this flash, 0 to its peak
var flicker := 0.0 : set = _set_flicker  # how far into the quick flicker it is, 0 to 1
var _sheet: ColorRect
var _at := Vector2.ZERO  # where the bolt struck
var _strength := 0.0
var _near := 0.0  # how near the person at this machine was to it (see `_nearness`)


## How much of the dark an eclipse (or anything else that veils the screen) is lifted by a flash
## right now, 0 to 1: during the flash the whole world is seen in its own light.
static func lifting(tree: SceneTree) -> float:
	var most := 0.0
	for flash: ScreenFlash in tree.get_nodes_in_group("screen_flashes"):
		most = maxf(most, flash.glare)
	return clampf(most / 0.4, 0.0, 1.0)


## The same for whoever stands at this point, on whatever screen.
static func lifting_at(tree: SceneTree, point: Vector2) -> float:
	var most := 0.0
	for flash: ScreenFlash in tree.get_nodes_in_group("screen_flashes"):
		most = maxf(most, flash.flicker * flash._strength * _nearness(point, flash._at))
	return clampf(most / 0.4, 0.0, 1.0)


static func _nearness(point: Vector2, at: Vector2) -> float:
	return 1.0 - clampf(point.distance_to(at) / REACH, 0.0, 1.0)


func _set_flicker(value: float) -> void:
	flicker = value
	glare = value * _strength * _near


func _set_glare(value: float) -> void:
	glare = value
	if _sheet != null:
		_sheet.color.a = value


## Flashes the screen for a bolt that struck at this point.
static func strike(tree: SceneTree, at: Vector2, strength := 0.55) -> void:
	if MatchHost.shown(tree) == null:
		return
	var player := tree.get_first_node_in_group("player") as Node2D
	var flash := ScreenFlash.new()
	flash._at = at
	flash._strength = strength
	if player != null and is_instance_valid(player):
		flash._near = _nearness(player.global_position, at)
	flash.layer = 40  # over the world, under the interface
	var sheet := ColorRect.new()
	sheet.color = Color(WHITE, 0.0)
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.add_child(sheet)
	flash._sheet = sheet
	flash.add_to_group("screen_flashes")
	MatchHost.shown(tree).add_child(flash)
	var tween := flash.create_tween()
	# (who sees through an eclipse hangs on it, so it keeps the physics ticks' time, not the frames':
	# a match plays the same whatever a machine draws)
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(flash, "flicker", 1.0, 0.02)
	tween.tween_property(flash, "flicker", 0.15, FLICKER[1] - 0.02)
	tween.tween_property(flash, "flicker", 0.8, 0.02)
	tween.tween_property(flash, "flicker", 0.0, FLICKER[3] - FLICKER[2])
	tween.tween_callback(flash.queue_free)
