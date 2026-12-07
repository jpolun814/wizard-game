class_name EdgeArrows
extends Control

## Arrows at the edge of the screen that point to things that are off screen: the spellbook that
## starts a run, and whoever is hexed (other than the
## wizard). Which things, and how they are named and colored, is set by the group they are in.

@export var group := &"portals"
@export var caption := "Tome of Unimaginable Power"
@export var color := Color("#c9a3ff")
@export var outline := Color(0.1, 0.05, 0.15)

var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var view := get_viewport_rect().size
	var transform := get_viewport().get_canvas_transform()
	var font: Font = Lettering.PIXEL
	var person := get_tree().get_first_node_in_group("player")
	for thing in get_tree().get_nodes_in_group(group):
		if thing is Hex and (not is_instance_valid(thing.caster) or thing.caster != person):
			continue  # a curse points only for the one who cast it (owner, 2026-12-04)
		# (untyped: what it marks may be freed, and a typed variable cannot hold that)
		var named = thing.target if "target" in thing else thing
		if not is_instance_valid(named) or named.is_in_group("player"):
			continue
		var target: Node2D = named
		var screen: Vector2 = transform * SpellTargets.center_of(target)
		if Rect2(Vector2.ZERO, view).grow(-30.0).has_point(screen):
			continue
		var dir := (screen - view * 0.5).normalized()
		var edge := Vector2(clampf(screen.x, 50.0, view.x - 50.0), clampf(screen.y, 90.0, view.y - 50.0))
		var tip := edge + dir * sin(_t * 5.0) * 4.0
		var arrow := PackedVector2Array([tip + dir * 16.0, tip + dir.rotated(2.4) * 14.0,
			tip + dir.rotated(-2.4) * 14.0])
		draw_colored_polygon(arrow, color)
		draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), outline, 2.0)
		var words: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		# the words sit behind the arrow, clear of it
		var middle := tip - dir * 22.0 - Vector2(dir.x * words.x * 0.5, dir.y * 12.0)
		var at := middle + Vector2(-words.x * 0.5, 6.0)
		at.x = clampf(at.x, 8.0, view.x - words.x - 8.0)  # a long caption stays on the screen
		draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, outline)
		draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
