class_name Eyes
extends RefCounted

## What a wizard's player could see: the screen a person would have, and nothing past it.
##
## A person sees the world through a camera that follows their wizard: a 1280 x 720 window at the
## game's zoom, with the
## view resting above the feet and catching up smoothly. A brain's wizard is held to the same
## window, so that it sees
## only what a person in its place could: nothing off the screen, nothing through smoke or an
## eclipse, nothing in the
## dark that no light falls on, no one faded from sight by Sneak. The world is seen side on, cut
## through, so a person sees
## into the rooms and tunnels on their screen past the walls between: so does a brain (whether a
## spell can reach is
## another matter, and the brain asks that of the ground itself). The same view drags a stroke being
## drawn, as the camera drags a
## person's: the hand draws on the screen, and the screen moves with the wizard (see
## Wizard.start_drawing).
##
## The view follows the wizard exactly as Godot's Camera2D does with position smoothing (the wizard
## scene's camera:
## smoothing 7, run in the physics step), and keeps inside the same limits as the person's camera in
## that world.

# the game's default window: what the AI's screen is (owner, 2026-11-09)
const WINDOW := Vector2(1280.0, 720.0)
const ZOOM := 1.5
# where the view rests over the feet (the wizard scene's camera offset)
const REST := Vector2(0.0, -150.0)
const SMOOTHING := BrainStrokes.VIEW_SMOOTHING
const HALF := WINDOW / ZOOM * 0.5       # half the world a screen shows: about 427 x 240 px
# an unlit place at least this bright is made out; in darker, only what a light falls on
const SEEN_UNLIT := 0.12
# how much of a light's glow lights a thing well enough to be seen
const LIGHT_REACH := 0.8
const LIGHTS_EVERY := 30                # physics frames between looks for the lights in the world

var wizard: Wizard
var _at := Vector2.ZERO  # the camera's own position (before the rest offset), smoothed
var _started := false
var _followed := -100  # the physics frame the view last followed the wizard on
# how hard this screen shakes (GameCamera's measure): the hand drawing on it shakes with it
var _trauma := 0.0
var _lights_frame := -1
var _lights_cached: Array = []  # per-frame unpacked [pos, reach, reach_sq] for this bot only
var _cam: GameCamera = null


func _init(owner: Wizard) -> void:
	wizard = owner


## One physics step: the view catches up with the wizard as the camera would.
func follow(delta: float) -> void:
	_followed = Engine.get_physics_frames()
	_trauma = maxf(_trauma - GameCamera.DECAY * delta * 0.25, 0.0)
	var target := wizard.global_position
	# the first step, or a jump to a new world: the camera starts there
	if not _started or target.distance_to(_at) > 2000.0:
		_at = target
		_started = true
		return
	_at += (target - _at) * minf(SMOOTHING * delta, 1.0)


## The view jumps to the wizard at once, as it does on the first step: for a wizard an AI tool has
## just
## put somewhere new, whose view would
## otherwise slide after it (and leave it off its own screen for a moment).
func snap() -> void:
	_at = wizard.global_position
	_started = true


## The screen shakes, as a person's does (GameCamera.shake_scene and shake_near shake every
## wizard's).
func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


## How far this screen is moving now, in pixels: what a stroke drawn on it is nudged by, as
## GameCamera.shake_px is for a person. Includes spellbook overload wobble when over SOFT_CAP.
func shake_px() -> float:
	var trauma_px := _trauma * _trauma * GameCamera.MAX_OFFSET * GameCamera.gain(wizard.get_tree())
	var overload := wizard.ledger.overload_px() if wizard != null and wizard.ledger != null else 0.0
	return trauma_px + overload


## How far the view will slide over the next stretch of time if the wizard keeps going as it is
## (falling under gravity, when in the air): the drag a
## stroke drawn over that time will take. The view lags behind the wizard, so it starts slowly and
## catches up. (The frozen brain of ai_tools/yardstick asks it.)
func slide_over(seconds: float, velocity: Vector2, gravity: float) -> Vector2:
	var path := slide_path(seconds, velocity, gravity)
	return path[-1] if not path.is_empty() else Vector2.ZERO


## Every point of that slide, a physics step apart, from where the view is now: on a jump the view
## goes up and comes back, and a stroke is bent by all of it, not only by where the view ends.
func slide_path(seconds: float, velocity: Vector2, gravity: float) -> PackedVector2Array:
	var path := PackedVector2Array()
	var step := 1.0 / 60.0
	center()  # (brings a view that has not been following up to date)
	var view := _at - wizard.global_position  # the camera relative to where the wizard is now
	var start := view
	var t := 0.0
	while t < seconds:
		t += step
		var body := Vector2(velocity.x * t, velocity.y * t + 0.5 * gravity * t * t)
		view += (body - view) * minf(SMOOTHING * step, 1.0)
		path.append(view - start)
	return path


## The middle of the screen, in the world.
func center() -> Vector2:
	if Engine.get_physics_frames() - _followed > 2:
		# a wizard that is not being moved by its own steps (held still, or placed by hand): its view is
		# where it is
		_at = wizard.global_position
	var middle := _at + _rest()
	var camera := _camera()
	if camera == null:
		return middle
	# A camera keeps its view inside its limits: near the edge of the world the view stops and the
	# wizard walks on to the side of it.
	var left := float(camera.limit_left) + HALF.x
	var right := float(camera.limit_right) - HALF.x
	var top := float(camera.limit_top) + HALF.y
	var bottom := float(camera.limit_bottom) - HALF.y
	middle.x = (left + right) * 0.5 if left > right else clampf(middle.x, left, right)
	middle.y = (top + bottom) * 0.5 if top > bottom else clampf(middle.y, top, bottom)
	return middle


## The part of the world on the screen.
func rect() -> Rect2:
	return Rect2(center() - HALF, HALF * 2.0)


## True when a point is on the screen.
func on_screen(point: Vector2, margin := 0.0) -> bool:
	return rect().grow(-margin).has_point(point)


## True when a point is on the screen and can be made out there. `z` is the drawing order of what
## is at it (see Sight.blocked).
func sees_point(point: Vector2, z := 0) -> bool:
	return on_screen(point) and makes_out(point, z)


## True when nothing covers a point and there is light enough on it, whether or not it is on the
## screen (the dedicated server holds a window of its own).
func makes_out(point: Vector2, z := 0) -> bool:
	var tree := wizard.get_tree()
	return makes_out_through(point,
		Sight.shown_through(tree.get_nodes_in_group("covers"), point, z))


## The same of a point where the pictures drawn over it are known to let `through` show (see
## Sight.any_of_body).
func makes_out_through(point: Vector2, through: float) -> bool:
	if Sight.hides(wizard.get_tree(), wizard.center(), point, wizard, through):
		return false
	return light_level() >= SEEN_UNLIT or lit(point)


## True when any of a body shows on the screen (Sight.any_of_body).
func sees_body(body: Node2D) -> bool:
	# (most bodies asked about are nowhere near the screen: none of their points need be found)
	if not rect().intersects(BodyShares.box_of(body), true):
		return false
	return Sight.any_of_body(body, func(point: Vector2, through: float) -> bool:
		return on_screen(point) and makes_out_through(point, through))


## True when a light (a flare, a fire, a page, a glowing crystal...) shines on a point.
func lit(point: Vector2) -> bool:
	return lit_by(lights_near(Rect2(point, Vector2.ZERO)), point)


## The lights that shine on any part of an area, each as [where, how far it reaches]: found once,
## for many points to be asked of (see lit_by).
func lights_near(area: Rect2) -> Array:
	var frame := Engine.get_physics_frames()
	if frame != _lights_frame:
		_lights_frame = frame
		_lights_cached = _own_sight()
		for light in _lights_now():  # (untyped: one may have gone since the list was made)
			if (is_instance_valid(light) and light.enabled and light.is_visible_in_tree()
					and light.texture != null and not _is_sight(light)):
				var reach: float = light.texture_scale * float(light.texture.get_width()) * 0.5 * LIGHT_REACH
				_lights_cached.append([light.global_position, reach, reach * reach])
	var out: Array = []
	for entry: Array in _lights_cached:
		if area.grow(float(entry[1])).has_point(entry[0] as Vector2):
			out.append(entry)
	return out


## Whether a light is somebody's Darkvision, which lights only their own screen: a person's is a
## light of the scene, for theirs is the screen that is drawn, but nobody else sees it.
static func _is_sight(light: PointLight2D) -> bool:
	var flare := light.get_parent() as Flare
	return flare != null and flare.unseen


## The light of this wizard's own Darkvision, if it has said the chant: as far as a person's shows
## them the dark, whether or not there is a light in the scene for it (an AI wizard's has none, so
## that it does not light the screen of whoever is playing).
func _own_sight() -> Array:
	var sight := Flare.sight_of(wizard.get_tree(), wizard)
	if sight == null:
		return []
	var reach := sight.light_radius * LIGHT_REACH
	return [[sight.global_position, reach, reach * reach]]


## True when one of these lights (from lights_near) shines on a point.
static func lit_by(lights: Array, point: Vector2) -> bool:
	for light: Array in lights:
		if (light[0] as Vector2).distance_squared_to(point) < float(light[2]):
			return true
	return false


## How bright the unlit world looks at `point` (or at this wizard's own center when omitted).
func light_level(point: Vector2 = Vector2.INF) -> float:
	var at := wizard.center() if point == Vector2.INF else point
	var tree := wizard.get_tree()
	var world := tree.get_first_node_in_group(&"world") as World
	if world != null:
		return world.light_level_at(at)
	for node in tree.get_nodes_in_group("darkness"):
		if node is CanvasModulate and node.visible:
			return (node as CanvasModulate).color.get_luminance()
	return 1.0


func _lights_now() -> Array:
	# (the lights are the scene's, looked for once for every wizard in it)
	var arena := wizard.get_parent() as Arena
	if arena != null:
		return arena.lights_now(LIGHTS_EVERY)
	return wizard.get_tree().root.find_children("*", "PointLight2D", true, false)


## True when another wizard can be made out: on the screen, in plain sight, and not faded from sight
## (unless a hex's star floats over them,
## or they are close enough to be bumped into).
func sees_wizard(other: Wizard) -> bool:
	if not is_instance_valid(other) or other.dead:
		return false
	if not WizardStatus.is_seen_by(other, wizard):
		return false
	return sees_body(other)


## True when a thing (a shot, a creature, a page) can be seen.
func sees_node(node: Node2D) -> bool:
	if not is_instance_valid(node):
		return false
	if node is Wizard or node is Mob or node is Decoy:
		return sees_body(node)
	return sees_point(
		SpellTargets.center_of(node) if node is CollisionObject2D else node.global_position,
		node.z_index
	)


func _rest() -> Vector2:
	var camera := _camera()
	return camera.rest_offset() if camera != null else REST


## The person's camera in this world, whose limits and rest the view shares (every wizard's screen
## has the same edges in one world).
func _camera() -> GameCamera:
	if is_instance_valid(_cam) and _cam.is_inside_tree():
		return _cam
	if not is_instance_valid(wizard) or not wizard.is_inside_tree():
		return null
	_cam = wizard.get_tree().get_first_node_in_group("game_camera") as GameCamera
	return _cam
