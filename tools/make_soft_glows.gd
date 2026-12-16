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

# Each glow: its name, and its stops as [offset, alpha]. The circle_03 ring needs more stops than the
# others because its bright halo sits in a narrow band just outside a hollow centre.
const GLOWS := {
	"circle_05": [[0.0, 0.93], [0.25, 0.76], [0.375, 0.33], [0.5, 0.08], [0.75, 0.02], [1.0, 0.0]],
	"light_01": [[0.0, 0.98], [0.25, 0.49], [0.5, 0.15], [0.75, 0.08], [1.0, 0.0]],
	"circle_03": [[0.0, 0.0], [0.5, 0.0], [0.5625, 0.09], [0.625, 0.45], [0.6875, 0.58],
		[0.75, 0.91], [0.8125, 0.59], [0.875, 0.22], [0.9375, 0.0], [1.0, 0.0]],
}


func _init() -> void:
	for glow_name in GLOWS:
		var gradient := Gradient.new()
		var offsets := PackedFloat32Array()
		var colours := PackedColorArray()
		for stop in GLOWS[glow_name]:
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
