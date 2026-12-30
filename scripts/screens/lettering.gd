class_name Lettering
extends RefCounted

## The face of titles, names and headings: `aetheric` (`fonts/olde_tome.tres`), a gothic pixel font.
## It is drawn on a grid of 26 font pixels to the em, so it is only crisp at sizes that are a whole
## number of times that (26, 52, 78, 104). Any size asked for is moved to the nearest of those. The
## letters it lacks fall back to `PIXEL` (`grimoire_sans`), which is also here with the gold of the
## panels for screens that set text of their own.

const FACE := preload("res://fonts/olde_tome.tres")
const GRID := 26
# the interface's plain pixel font: numbers and small words
const PIXEL := preload("res://fonts/grimoire_sans.fnt")
const GOLD := Color("#c89a3c")  # the gold of a panel's edge and of its headings


## The size of FACE (`aetheric`) nearest to this one, never smaller than one grid.
static func size_near(size: int) -> int:
	return maxi(1, roundi(float(size) / GRID)) * GRID


## A centered heading of a panel, in the interface's pixel font.
static func heading(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", PIXEL)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
