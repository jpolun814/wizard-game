class_name Backdrop
extends Node2D

## The scenery behind the arena, from ansimuz's GothicVania packs (see tools/prepare_gothic_art.py):
## a blood-moon
## sky over crags and a graveyard, a jungle under a dark canopy, or the inside of a cathedral. Each
## layer
## slides past slower the farther away it is. Where a layer's picture ends, its edge color carries
## on, so a high
## jump or a fall never shows a gap.

## Each place: a sky fixed to the screen (or none), the color behind everything, and its layers
## farthest first.
## A layer is [file, how fast it scrolls against the camera, where its bottom edge sits in the
## world, how fast it
## drifts, whether its top color carries on up past it, and how many times its own size it is drawn:
## far scenery
## can be drawn big, which also makes it read as farther off]. Layers only slide sideways: up and
## down they stay put,
## so they always meet the ground the same way. Every layer's bottom color carries on down.
const PLACES := {
	"cemetery": {"sky": "res://art/backgrounds/cemetery/sky.png", "fill": Color("#2c0127"), "layers": [
		["res://art/backgrounds/cemetery/far.png", Vector2(0.12, 1.0), 214.0, 0.0, false, 1.0],
		["res://art/backgrounds/cemetery/near.png", Vector2(0.35, 1.0), 222.0, 0.0, false, 1.0],
	]},
	# The graveyard world: the same marble and moon with every hue taken out, and dark stones with
	# no color. The magenta cemetery stays for the waiting room, the castle, the portal fields and
	# the Deep.
	"graveyard": {"sky": "res://art/backgrounds/cemetery/sky_grey.png", "fill": Color("#0d0d0d"),
		"layers": [
		["res://art/backgrounds/cemetery/far_grey.png", Vector2(0.12, 1.0), 214.0, 0.0, false, 1.0],
		["res://art/backgrounds/cemetery/near_grey.png", Vector2(0.35, 1.0), 222.0, 0.0, false, 1.0],
	]},
	"jungle": {"sky": "", "fill": Color("#1b6642"), "layers": [
		["res://art/backgrounds/swamp/sky.png", Vector2(0.05, 1.0), 200.0, 0.0, true, 1.0],
		["res://art/backgrounds/swamp/woods.png", Vector2(0.22, 1.0), 290.0, 0.0, false, 1.0],
		["res://art/backgrounds/swamp/near.png", Vector2(0.45, 1.0), 260.0, 0.0, false, 1.0],
	]},
	# The surface biomes of the generated world, each with a sky and two ranges of scenery of its own.
	# The far range is the snowy peaks, drawn at the size the game shows (zoom 1); the near one is
	# the ground's own horizon.
	"mountains": {"sky": "res://art/backgrounds/mountains/sky.png", "fill": Color("#101828"),
		"layers": [
		["res://art/backgrounds/mountains/far.png", Vector2(0.10, 1.0), 214.0, 0.0, false, 1.0],
	]},
	"ashlands": {"sky": "res://art/backgrounds/ashlands/sky.png", "fill": Color("#1a0606"), "layers": [
		["res://art/backgrounds/ashlands/far.png", Vector2(0.10, 1.0), 214.0, 0.0, false, 1.0],
		["res://art/backgrounds/ashlands/near.png", Vector2(0.35, 1.0), 222.0, 0.0, false, 1.0],
	]},
	# The open sky: nothing but the sky, since there is no ground for scenery to stand on. The clouds
	# that go by are real ones in the world (SkyCloud).
	"sky": {"sky": "res://art/backgrounds/sky/sky.png", "fill": Color("#0e1322"), "layers": []},
	# The castle: a dark gothic great hall interior with pointed arches, ribbed pillars, lancet
	# windows, tattered banners, and small amber sconces.
	"castle": {"sky": "", "fill": Color("#181626"), "layers": [
		["res://art/backgrounds/castle/hall.png", Vector2(0.3, 1.0), 212.0, 0.0, true, 1.0],
	]},
	# The portal fields: a calm astral twilight horizon with a faint concentric astrolabe ring
	# reflected in still dusk water, kept quiet behind the brightly colored active portals.
	"portals": {"sky": "res://art/backgrounds/portals/sky.png", "fill": Color("#41466b"),
		"layers": []},
	# The ocean: the night sky over the sea, and the scenery under it, from ansimuz's Underwater
	# Fantasy (tools/prepare_ocean_art.py). Each layer's top
	# is the surface of the sea (FLOOR + a row, SurfaceGen.SEA_ROW), so above the water there is only
	# sky; the deep sea is drawn over them, see-through.
	"ocean": {"sky": "res://art/backgrounds/mountains/sky.png", "fill": Color("#101828"), "layers": [
		["res://art/backgrounds/ocean/far.png", Vector2(0.10, 1.0), 638.0, 0.0, false, 1.0],
		["res://art/backgrounds/ocean/weeds.png", Vector2(0.35, 1.0), 638.0, 0.0, false, 1.0],
	]},
	# The waiting room and cut-scene: misty gothic pine hills at dusk with a distant spire, kept as
	# a fixed sky so the spire stays one landmark behind the training ground.
	"waiting_room": {"sky": "res://art/backgrounds/waiting_room/sky.png", "fill": Color("#12161f"),
		"layers": []},
	"church": {"sky": "", "fill": Color("#272638"), "layers": [
		["res://art/backgrounds/church/hall.png", Vector2(0.3, 1.0), 212.0, 0.0, true, 1.0],
	]},
}

const FLOOR := 222.0  # where the cemetery's ground line sits in the pictures' own numbers

var place := "cemetery"
var _sky_parts: Array[Control] = []


## Builds the sky and the layers for one place. Call after adding it to the tree. In a world with
## ground of its own, ground_y is the
## height of the plains: the scenery is set on it.
func build(backdrop: String, ground_y := -1.0) -> void:
	place = backdrop
	var spec: Dictionary = PLACES[place]
	z_index = -50
	_build_sky(spec)
	for layer in spec["layers"]:
		var texture: Texture2D = load(layer[0])
		var zoom: float = layer[5]
		var size := texture.get_size() * zoom
		var parallax := Parallax2D.new()
		var bottom: float = layer[2]
		parallax.scroll_scale = layer[1]
		if ground_y >= 0.0:
			# set on the plains: from a high peak only the sky shows, as a peak should
			bottom += ground_y - FLOOR
		parallax.repeat_size = Vector2(size.x, 0)
		parallax.repeat_times = ceili(4096.0 / size.x) + 2
		parallax.autoscroll = Vector2(layer[3], 0)
		add_child(parallax)
		var top: float = bottom - size.y
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		# its own layer: the spy window's camera leaves it out, for the layers scroll with the screen of
		# the one who looks, not with its camera
		sprite.visibility_layer = 8
		sprite.position = Vector2(0.0, top)
		sprite.scale = Vector2(zoom, zoom)
		parallax.add_child(sprite)
		if place == "jungle" and layer[1].x > 0.1:
			# the painted trunks sit in haze, so that the trees that can be climbed stand out from them
			sprite.modulate = Color(0.55, 0.72, 0.68)
		# Carry the picture's top and bottom colors on past its edges, where they are solid.
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		var above := image.get_pixel(image.get_width() / 2, 0)
		var below := image.get_pixel(image.get_width() / 2, image.get_height() - 1)
		if layer[4] and above.a > 0.9:
			_band(parallax, Rect2(0.0, top - 3200.0, size.x, 3200.0), above)
		if below.a > 0.9:
			_band(parallax, Rect2(0.0, bottom - 1.0, size.x, 6000.0), below)


## How much of the place shows: 0 hides it, 1 is all of it. A world fades one place into the next as
## the wizard walks between biomes.
func set_opacity(amount: float) -> void:
	visible = amount > 0.01
	modulate.a = amount
	for part in _sky_parts:
		part.visible = amount > 0.01
		part.modulate.a = amount


func _band(parent: Node, rect: Rect2, color: Color) -> void:
	var band := ColorRect.new()
	band.position = rect.position
	band.size = rect.size
	band.color = color
	band.visibility_layer = 8
	parent.add_child(band)


## The sky sits on its own layer, fixed to the screen, so it always fills the view whatever the
## camera does.
func _build_sky(spec: Dictionary) -> void:
	var sky_layer := CanvasLayer.new()
	sky_layer.layer = -20
	add_child(sky_layer)
	var fill := ColorRect.new()
	_sky_parts.append(fill)
	fill.color = spec["fill"]
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(fill)
	if spec["sky"] == "":
		return
	var sky := TextureRect.new()
	sky.texture = load(spec["sky"])
	sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(sky)
	_sky_parts.append(sky)
	if place == "mountains":
		_hang_aurora(sky_layer)


## Ribbons of green and violet light that sway and brighten across the top of the sky of the snowy
## peaks.
func _hang_aurora(sky_layer: CanvasLayer) -> void:
	var colors := [Color(0.3, 1.0, 0.6, 0.0), Color(0.5, 0.9, 1.0, 0.0), Color(0.7, 0.4, 1.0, 0.0)]
	for k in colors.size():
		var ribbon := TextureRect.new()
		ribbon.texture = Fx.tex("smoke_01")
		ribbon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ribbon.stretch_mode = TextureRect.STRETCH_SCALE
		ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ribbon.material = Fx.additive()
		ribbon.size = Vector2(900.0, 120.0)
		ribbon.position = Vector2(-120.0 + k * 330.0, 20.0 + k * 22.0)
		ribbon.self_modulate = Color(colors[k], 0.3)  # (the fade between places is on modulate)
		sky_layer.add_child(ribbon)
		_sky_parts.append(ribbon)
		var sway := create_tween().set_loops()
		sway.tween_property(ribbon, "position:x", ribbon.position.x + 160.0,
			9.0 + k * 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		sway.tween_property(ribbon, "position:x", ribbon.position.x - 40.0,
			9.0 + k * 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
