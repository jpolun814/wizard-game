extends Node

## Scratch check (run as the main scene, with a window): loads the real world scene forced to the
## graveyard, lets it build, and saves what the player sees to OUT. Not part of the game.
## Run: godot --path . docs/handoff/33_backdrops/world_shot.tscn --audio-driver Dummy --windowed

const OUT := "res://tmp_shots/ingame"
const BIOME := "ashlands"  # the biome to capture: its backdrop place is _backdrops[BIOME]
## When true, the original pack pictures (local copies) replace this biome's layers for this capture only.
const OLD_ART := false
## A layer file to hide for this capture (sky.png, woods.png or near.png), or "" for none.
const HIDE := ""  # hide list
const CAM_DY := 0.0  # camera offset y: -150 shows the frame as if the player stood higher (a second check)
const SEED := 4242  # the same world every capture, so frames can be compared
const OLD_DIR := "res://tmp_shots/old/" + BIOME + "/"
## The zoom the original pack art is drawn at in the game (backdrop.gd, committed): 2 for the jungle, 1.8 for the mountains.
# the zoom each pack file is drawn at in the game (backdrop.gd, committed): mountains 1.8, ashlands far 2.1 and near 1.2
const OLD_ZOOMS := {"far.png": 2.1, "near.png": 1.2}
const OLD_ZOOM_DEFAULT := 1.8

var _world: Node
var _t := 0.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	# 16:9, as a normal window: the expand setting shows more of the world on a wider window
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	_world = world_scene.instantiate()
	_world.state = MatchState.new()
	_world.state.first_biome = BIOME  # begin() reads this for the first world, then clears it
	_world.state.next_seed = SEED
	add_child(_world)


func _process(delta: float) -> void:
	_t += delta
	if _t < 8.0:
		return
	var here: String = _world._backdrop_here()
	print("backdrop here: ", here, "  start column biome: ", SurfaceGen.biome_at(_world.graph.surface, _world.graph.surface["start"]))
	for span in _world.graph.surface["biomes"]:
		print("  span ", span["name"], span["a"], "-", span["b"])
	print("  start ", _world.graph.surface["start"])
	var biome_backdrop: Node2D = _world._backdrops[BIOME]
	print("  jungle backdrop position ", biome_backdrop.position, " children ", biome_backdrop.get_child_count())
	for child in biome_backdrop.get_children():
		for sub in child.get_children():
			if sub is Sprite2D:
				print("   layer ", sub.texture.resource_path, " size ", sub.texture.get_size(), " scale ", sub.scale, " global_pos ", sub.global_position, " parallax scroll ", child.scroll_scale, " repeat ", child.repeat_size)
	var cam := get_viewport().get_camera_2d()
	print("  camera global ", cam.get_screen_center_position() if cam else "none", " player ", _world.player.global_position)
	if CAM_DY != 0.0:
		# NOT VERIFIED: set_rest_offset did not change the captured view (flat and shifted frames match, ground
		# included), and a positive offset is clamped by the arena's camera limit_bottom. Do not read a CAM_DY
		# capture as evidence of the in-game shift until this is fixed.
		(get_viewport().get_camera_2d() as GameCamera).set_rest_offset(Vector2(0.0, CAM_DY))
	if HIDE != "":
		for parallax in _world._backdrops[BIOME].get_children():
			for sprite in parallax.get_children():
				if sprite is Sprite2D and (HIDE == "all" or sprite.texture.resource_path.get_file() == HIDE):
					sprite.visible = false
	if OLD_ART:
		_swap_to_old()
	set_process(false)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var suffix := ("_OLD" if OLD_ART else "") + (("_dy" + str(int(CAM_DY))) if CAM_DY != 0.0 else "") + (("_no_" + HIDE.get_basename()) if HIDE != "" else "")
	var saved := image.save_png("%s/%s_world%s.png" % [OUT, BIOME, suffix])
	if saved != OK:
		print("SAVE FAILED ", saved)
	print("saved ", BIOME, " ", image.get_width(), "x", image.get_height())
	get_tree().quit()


## Puts the original pack pictures in this biome's layers, drawn at their game zoom, for comparison only.
func _swap_to_old() -> void:
	var biome_backdrop: Node2D = _world._backdrops[BIOME]
	# the place's sky is a TextureRect in a CanvasLayer; swap it to the committed picture too
	for layer_node in biome_backdrop.get_children():
		if layer_node is CanvasLayer:
			for part in layer_node.get_children():
				# only the sky picture itself: the aurora ribbons are TextureRects too, and must keep their look
				if part is TextureRect and part.texture != null and part.texture.resource_path == "res://art/backgrounds/" + BIOME + "/sky.png":
					part.texture = ImageTexture.create_from_image(Image.load_from_file(OLD_DIR + "sky.png"))
	for parallax in biome_backdrop.get_children():
		for sprite in parallax.get_children():
			if sprite is Sprite2D:
				var file: String = sprite.texture.resource_path.get_file()
				var bottom: float = sprite.position.y + sprite.texture.get_height() * sprite.scale.y  # the new picture's bottom, on screen
				var image := Image.load_from_file(OLD_DIR + file)
				sprite.texture = ImageTexture.create_from_image(image)
				var zoom: float = OLD_ZOOMS.get(file, OLD_ZOOM_DEFAULT)
				sprite.scale = Vector2(zoom, zoom)
				sprite.position.y = bottom - image.get_height() * zoom
				parallax.repeat_size = Vector2(image.get_width() * zoom, 0)
