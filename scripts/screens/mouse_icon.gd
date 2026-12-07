class_name MouseIcon
extends Control

## A mouse seen from above, drawn for the game (`tools/make_mouse_art.py`) at the grain of the
## book's own art and shown without smoothing, with the pixels of each
## button kept apart. The buttons in `mask` are lit in the school's color, so the picture shows
## exactly which buttons a school needs.

const BODY: Texture2D = preload("res://art/ui/mouse/mouse.png")
const BUTTONS := {
	SpellData.LEFT: preload("res://art/ui/mouse/button_left.png"),
	SpellData.MIDDLE: preload("res://art/ui/mouse/button_middle.png"),
	SpellData.RIGHT: preload("res://art/ui/mouse/button_right.png"),
}
var mask := 0
var lit := Color.WHITE
var mouse_scale := 1.0

func _init(button_mask: int, lit_color: Color, size_up := 1.0) -> void:
	mask = button_mask
	# a pale color would vanish on the white body
	lit = lit_color.darkened(0.3) if lit_color.get_luminance() > 0.7 else lit_color
	mouse_scale = size_up
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = BODY.get_size() * Spellbook.CELL * size_up

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, custom_minimum_size)
	draw_texture_rect(BODY, area, false)
	for button: int in BUTTONS:
		if mask & button:
			draw_texture_rect(BUTTONS[button], area, false, lit)
