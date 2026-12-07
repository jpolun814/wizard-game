class_name ScreenFade
extends RefCounted

## The screen going black over an arena (a layer above the interface) and coming back: the way out
## of a world and into one.


## The screen goes black over everything, and then `then` is called: the way out of a world.
static func to_black(arena: Arena, seconds: float, then: Callable) -> void:
	var black := _cover(arena, 0.0)
	var tween := black.create_tween()
	tween.tween_property(black, "color:a", 1.0, seconds)
	tween.tween_callback(then)


## The screen clears from black, and the black layer is taken away once it has.
static func from_black(arena: Arena, seconds: float) -> void:
	var black := _cover(arena, 1.0)
	var tween := black.create_tween()
	tween.tween_property(black, "color:a", 0.0, seconds)
	tween.tween_callback(black.get_parent().queue_free)


static func _cover(arena: Arena, alpha: float) -> ColorRect:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, alpha)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	arena.add_child(layer)
	return black
