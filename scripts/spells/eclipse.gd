class_name Eclipse
extends Node2D

## Eclipse: the whole world goes dark, as long as an earthquake lasts. Everyone sees only what is
## close to them, so no one can pick out anyone
## beyond a few steps. A flare lights its patch of the dark and cuts through.

const LIFE := 6.0  # as long as an Earthquake
const DEEPEN := 1.8  # seconds the dark takes to settle in full
const SIGHT := 90.0  # how far you can see inside an eclipse
# the most lit patches the veil cuts out of the dark at once (the nearest to the one watching, when
# there are more)
const VEIL_LIGHTS := 16
const VEIL_SHADER := """
shader_type canvas_item;
uniform vec2 size;
uniform vec2 center;
uniform float radius;
uniform float strength;
uniform vec4 lights[16];
void fragment() {
	vec2 p = UV * size;
	// (the same dark as `dark_at` below, which says who is hidden by it)
	float dark = mix(0.3, 1.0, smoothstep(radius * 0.75, radius * 1.25, distance(p, center)));
	for (int i = 0; i < 16; i++) {
		dark *= smoothstep(lights[i].z * 0.45, lights[i].z, distance(p, lights[i].xy));
	}
	COLOR = vec4(0.02, 0.0, 0.06, dark * strength);
}
"""

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var life := LIFE  # grown with the level in _ready
var _age := 0.0
var _veil: ColorRect  # the darkness over the screen of the one watching
var _veil_strength := 0.0
var _lights: Array[Vector3] = []  # what lights the dark: where, and how far it reaches
var _lights_frame := -1


func _ready() -> void:
	life = Spell.grown_for("Eclipse", "seconds", LIFE, level)
	add_to_group("eclipses")
	add_to_group("lasting")
	_make_veil()
	Sfx.cue("Eclipse", "dark_whoosh", global_position, -8.0)


func _physics_process(delta: float) -> void:
	_age += delta
	_update_veil(delta)
	if _age >= life:
		queue_free()


## How far whoever is looking sees round them in the dark. Darkvision is not a light: it only widens
## this, as far as a flare's light would have reached, and for nobody else.
static func sees(tree: SceneTree, looker: Node) -> float:
	var sight := Flare.sight_of(tree, looker)
	return maxf(SIGHT, sight.light_radius) if sight != null else SIGHT


## True when the dark hides what is at a point from someone `reach` round whom it is thinner (see
## `sees`): when too little of its light is left on their screen to make it out. Lightning near them
## lifts it for that moment, as it lifts the veil over a screen.
func hides(point: Vector2, from: Vector2, reach: float) -> bool:
	var dark := dark_at(point, from, reach) * _fallen()
	return 1.0 - dark * (1.0 - ScreenFlash.lifting_at(get_tree(), from)) < Eyes.SEEN_UNLIT


## How dark a point is once the dark has settled, from 0 to 1, for someone looking from another: as
## the veil over their screen draws it.
func dark_at(point: Vector2, from: Vector2, reach: float) -> float:
	var dark := lerpf(0.3, 1.0, smoothstep(reach * 0.75, reach * 1.25, point.distance_to(from)))
	for light: Vector3 in lights():
		dark *= smoothstep(light.z * 0.45, light.z, point.distance_to(Vector2(light.x, light.y)))
	return dark


## How much of the dark has fallen, from 0 to 1: it settles slowly, and lifts at the end.
func _fallen() -> float:
	return clampf(_age / DEEPEN, 0.0, 1.0) * clampf((life - _age) / 1.0, 0.0, 1.0)


## Everything that lights the dark now, each as where it is and how far it reaches (looked for once
## a tick, however many ask).
func lights() -> Array[Vector3]:
	if _lights_frame == Engine.get_physics_frames():
		return _lights
	_lights_frame = Engine.get_physics_frames()
	_lights = []
	for flare: Flare in get_tree().get_nodes_in_group("flares"):
		if not flare.unseen:  # (sight cuts no hole of its own: see `sees`)
			_lights.append(_light(flare.global_position, flare.light_radius))
	for light: Node2D in get_tree().get_nodes_in_group("lights"):
		_lights.append(_light(light.global_position, light.light_radius))
	# Whatever glows in any other dark (a fireball, a wall of fire, lava: the world gives each a light
	# of its own) glows in this one too.
	for glow in get_tree().get_nodes_in_group("fires"):
		for child in glow.get_children():
			if child is PointLight2D and child.visible and child.texture != null:
				var lamp: PointLight2D = child
				_lights.append(_light(lamp.global_position,
					lamp.texture_scale * lamp.texture.get_width() * 0.5))
	return _lights


static func _light(at: Vector2, reach: float) -> Vector3:
	return Vector3(at.x, at.y, reach)


## The world goes dark round whoever is watching, leaving a dim ring of sight about them.
func _make_veil() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2  # over the world, under the interface
	add_child(layer)
	_veil = ColorRect.new()
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color.WHITE
	var shader := Shader.new()
	shader.code = VEIL_SHADER
	_veil.material = ShaderMaterial.new()
	(_veil.material as ShaderMaterial).shader = shader
	layer.add_child(_veil)
	_veil.visible = false


## Fades the veil in as the dark settles and out as it lifts, and keeps the ring on the watched
## wizard and the holes on the lit patches.
func _update_veil(delta: float) -> void:
	var watched := get_tree().get_first_node_in_group("player") as Wizard
	var inside := watched != null and not watched.dead
	_veil_strength = move_toward(_veil_strength, _fallen() if inside else 0.0, delta * 3.0)
	_veil.visible = _veil_strength > 0.0 and ScreenFlash.lifting(get_tree()) < 1.0
	if not _veil.visible:
		return
	var screen := get_viewport().get_visible_rect().size
	var to_screen := get_viewport().get_canvas_transform()
	var zoom := to_screen.get_scale().x
	_veil.size = screen
	var material := _veil.material as ShaderMaterial
	material.set_shader_parameter("size", screen)
	material.set_shader_parameter("center", to_screen * watched.center())
	material.set_shader_parameter("radius", sees(get_tree(), watched) * zoom)
	# (a flash of lightning lifts the dark: the world is seen as it is)
	material.set_shader_parameter("strength", _veil_strength * (1.0 - ScreenFlash.lifting(get_tree())))
	# the nearest of the lights, as holes in the veil
	var spot := watched.center()
	var near := lights().duplicate()
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x, a.y).distance_to(spot) < Vector2(b.x, b.y).distance_to(spot))
	var holes: Array[Vector4] = []
	for light: Vector3 in near.slice(0, VEIL_LIGHTS):
		var at := to_screen * Vector2(light.x, light.y)
		holes.append(Vector4(at.x, at.y, light.z * zoom, 0.0))
	while holes.size() < VEIL_LIGHTS:
		holes.append(Vector4(-10000.0, -10000.0, 1.0, 0.0))  # nowhere on the screen
	material.set_shader_parameter("lights", holes)


## How dark the screen of the one watching is, from 0 (not at all) to 1 (fully).
func veil_strength() -> float:
	return _veil_strength


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_veil_strength"])
