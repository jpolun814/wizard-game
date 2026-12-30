class_name ScryingEye
extends Control

## The Chant of the Scrying Eye: a small round window in the bottom-right corner of the screen that
## shows, live, another wizard picked by chance from those still
## standing. It stays on them until they fall, then picks another. It does not say where they are. A
## little eye floats over the watched wizard's head (see
## EyeMark), on every machine, so they can tell they are watched.
##
## The window is a second view of the same world (a SubViewport that shares the world's canvas) with
## a camera of its own. The ground is only made near the
## wizards, so the camera joins the "ground_watchers" group, and the world keeps the ground round it
## made too (see World._process).

const SIZE := 190.0
const MARGIN := 16.0
const ZOOM := 0.5         # a whole step down, so the pixel art is never scaled across a fraction
const PICK_EVERY := 0.5   # seconds between looking for someone to watch, when no one is
const FOLLOW := 8.0       # how quickly the camera catches up with them
const RING := Color("#c9a45a")
const MASK := preload("res://scripts/ui/circle_mask.gdshader")

var arena: Node
var watched: Wizard       # who is in the window now
var _view: SubViewport
var _camera: Camera2D
var _pick_time := 0.0
var _window := SubViewportContainer.new()
var _dressed := false      # the window has been given the color of the world it shows
var _clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -SIZE - MARGIN
	offset_top = -SIZE - MARGIN
	offset_right = -MARGIN
	offset_bottom = -MARGIN
	_window.stretch = true
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.size = Vector2(SIZE, SIZE)
	var mask := ShaderMaterial.new()
	mask.shader = MASK
	_window.material = mask
	add_child(_window)
	_view = SubViewport.new()
	_view.size = Vector2i(int(SIZE), int(SIZE))
	_view.world_2d = get_viewport().world_2d  # the same world, seen by another camera
	_view.transparent_bg = false
	_view.handle_input_locally = false
	# (without the scrolling backdrop, which would follow the camera of the person's own screen)
	_view.canvas_cull_mask = 0xFFFFFFF7
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_window.add_child(_view)
	_camera = Camera2D.new()
	_camera.zoom = Vector2(ZOOM, ZOOM)
	# as physics interpolation makes it anyway
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	_view.add_child(_camera)
	visibility_changed.connect(_on_shown_or_hidden)
	_on_shown_or_hidden()


## The window is seen through the same background and color as the screen: the place's sky, the
## world's grade, and the graveyard's wash of gray. (Done when it is first shown, for the
## world has chosen its colors by then.)
func _dress() -> void:
	if _dressed:
		return
	_dressed = true
	_add_sky()
	var grade := Grade.for_biome(arena.grade_biome)
	if arena.grayed:
		(grade.get_child(0).material as ShaderMaterial).set_shader_parameter("desaturate", 0.92)
	_view.add_child(grade)


## Adds the arena's fixed sky inside the subviewport: the main viewport's Backdrop sits on its own
## CanvasLayer (so it never renders in this view) and its parallax layers are culled out.
func _add_sky() -> void:
	var place := _backdrop_place()
	var spec: Dictionary = Backdrop.PLACES.get(place, {})
	if spec.is_empty():
		return
	var sky_layer := CanvasLayer.new()
	sky_layer.layer = -20
	_view.add_child(sky_layer)
	var fill := ColorRect.new()
	fill.color = spec["fill"]
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(fill)
	if spec["sky"] != "":
		var sky := TextureRect.new()
		sky.texture = load(spec["sky"])
		sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sky.set_anchors_preset(Control.PRESET_FULL_RECT)
		sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sky_layer.add_child(sky)


func _backdrop_place() -> String:
	if arena is World:
		var world := arena as World
		if SurfaceGen.LOOKS.has(world.grade_biome):
			return SurfaceGen.LOOKS[world.grade_biome]["backdrop"]
		if ArenaGen.BIOMES.has(world.biome):
			return ArenaGen.BIOMES[world.biome]["backdrop"]
	return "cemetery"


## When the window is hidden nothing is drawn in it, and no ground is kept for it.
func _on_shown_or_hidden() -> void:
	var shown := is_visible_in_tree()
	_view.render_target_update_mode = (SubViewport.UPDATE_ALWAYS if shown
		else SubViewport.UPDATE_DISABLED)
	if shown:
		_dress()
		_camera.add_to_group("ground_watchers")
	else:
		_camera.remove_from_group("ground_watchers")
		_watch(null)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	if not is_instance_valid(watched) or watched.dead:
		_watch(null)
		_pick_time -= delta
		if _pick_time <= 0.0:
			_pick_time = PICK_EVERY
			_watch(_someone())
	if watched != null:
		var at := watched.center()
		_camera.global_position = (at if _camera.global_position.distance_to(at) > 1200.0
			else _camera.global_position.lerp(at, minf(1.0, delta * FOLLOW)))
	queue_redraw()


## One of the wizards still standing other than the one at this machine, at random, or null when
## there is no one.
func _someone() -> Wizard:
	if Net.online() and not Net.is_host():
		# under the dedicated server it chooses (Interest.scry) and tells of their view
		var target: String = arena.reveal.eye_target
		return arena.get_node_or_null(NodePath(target)) as Wizard if target != "" else null
	var others: Array = []
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != arena.player:
			others.append(wizard)
	if others.is_empty():
		return null
	return others[WizardNet.dice((arena.player as Wizard)).randi() % others.size()]


func _watch(wizard: Wizard) -> void:
	if wizard == watched:
		return
	if is_instance_valid(watched):
		arena.eye_on(watched, false)
	watched = wizard
	if wizard != null:
		_camera.global_position = wizard.center()
		arena.eye_on(wizard, true)


func _draw() -> void:
	var middle := Vector2(SIZE, SIZE) * 0.5
	if watched == null:
		draw_circle(middle, SIZE * 0.5, Color(0.04, 0.02, 0.06, 0.85))  # no one to watch: a dark glass
	draw_arc(middle, SIZE * 0.5 - 1.0, 0.0, TAU, 64, RING, 3.0, false)
	draw_arc(middle, SIZE * 0.5 - 4.0, 0.0, TAU, 64, Color(0.1, 0.06, 0.12, 0.8), 2.0, false)
	var aura := Color(0.72, 0.58, 1.0)
	ArcaneFx.draw_orbit_ring(self, middle, SIZE * 0.5 + 4.0, _clock * 0.7, 6, 26.0,
		Color(aura.r, aura.g, aura.b, 0.52), 1.5)
	ArcaneFx.draw_orbit_sparks(self, middle, SIZE * 0.5 + 4.0, SIZE * 0.5 + 4.0, -_clock * 0.9,
		4, RING.lerp(aura, 0.45), 4.0, 0.85)
