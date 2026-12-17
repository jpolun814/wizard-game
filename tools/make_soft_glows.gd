extends SceneTree
## Writes the round soft particles as GradientTexture2D resources: art/particles/<name>.tres.
##
## Our own, made by the engine rather than drawn pixel by pixel. Each one is a radial gradient
## of white with alpha falling to nothing at the edge of the 128 px canvas, the same method the
## Godot 2D lights page uses for light textures. The stops were fitted to the alpha of the Kenney
## picture each one replaces (the stops are [distance / 64, alpha], 64 px being the canvas
## radius), and the fit is printed so it can be checked. Run:
##   godot --headless --path . -s tools/make_soft_glows.gd
## The smoke clouds are not round, so they are not here.

const SIZE := 128
const RADIUS := 64.0

# The stops are in tools/particle_glows.json, shared with the pixel set (tools/make_particles.py).
const STOPS_FILE := "res://tools/particle_glows.json"
const GLOW_NAMES := ["circle_02", "circle_05", "light_01", "circle_03"]


func _init() -> void:
	var all_stops = JSON.parse_string(FileAccess.get_file_as_string(STOPS_FILE))
	for glow_name in GLOW_NAMES:
		var gradient := Gradient.new()
		var offsets := PackedFloat32Array()
		var colours := PackedColorArray()
		for stop in all_stops[glow_name]:
			offsets.append(stop[0])
			colours.append(Color(1.0, 1.0, 1.0, stop[1]))
		gradient.offsets = offsets
		gradient.colors = colours
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.width = SIZE
		texture.height = SIZE
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(0.5, 0.0)
		var path := "res://art/particles/%s.tres" % glow_name
		var error := ResourceSaver.save(texture, path)
		print("wrote %s (error %d)" % [path, error])
	quit()
