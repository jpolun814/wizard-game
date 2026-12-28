class_name CastingGlow
extends Node2D

## The ring a wizard takes on while its buttons are held for a stroke: one ring, in the colour of
## the school being drawn. It grows outward over the first three seconds held, then pulses white
## while held. The drawing is a shader on the body's group (scripts/fx/casting_outline.gdshader),
## so it follows the silhouette, not each part. It also gives off light in the school's colour while
## held, like a Glowcap, and the light grows in step with the ring: in the dark the light is a real
## light, so rivals and the AI can see the caster (owner, 2026-12-18). It shows whoever holds the
## buttons, the person and the AI alike, because it follows `casting` and `cast_color` (which the
## network already sends to every machine). It hides with a faded body (Sneak), so an invisible
## wizard does not give itself away. A figure that is not made of parts has no group,
## so it gets no ring.

const FADE_SECONDS := 0.1  # so a quick cast (0.2 s) does not flicker on and off
const GROW_SECONDS := 4.0  # the time the ring takes to reach its full width
# once the ring is full, a white pulse runs through it this often while held
const PULSE_SECONDS := 0.6
# how far the held light reaches, like a Glowcap's (for Eclipse and SpellTargets.lit_near)
const LIGHT_RADIUS := 200.0
const LIGHT_ENERGY := 0.9  # the light at full strength, like a Glowcap's
const FLARE_GREY := Color(0.35, 0.37, 0.4)  # the Air school's pulse: pale on pale, so grey
const FLARE_AMOUNT_WHITE := 0.85  # how much of the white the pulse brings in at its peak
# the same as white: the grey colour is right, so the pulse is what changes
const FLARE_AMOUNT_GREY := 0.85
const OUTLINE := preload("res://scripts/fx/casting_outline.gdshader")

var wizard: Wizard
var light_radius := LIGHT_RADIUS  # for Eclipse and SpellTargets.lit_near, which ask every light
var _shown := 0.0  # 0 when off, 1 when fully on
var _held := 0.0  # seconds the buttons have been down
var _since_full := -1.0  # seconds since the ring was full, or -1 while it is still growing
var _clock := 0.0  # drives orbiting sparks and counter-rotating arcane arcs while charged
var _material := ShaderMaterial.new()
var _attached := false
var _last_color := Color(-1, -1, -1, -1)
var _last_shown := -1.0
var _last_art_px := -1.0
var _last_grown := -1.0
var _last_flare := -1.0
var _last_air := -1
var _light: PointLight2D  # made when there is darkness to light; it exists only while held


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard
	position = WizardShow.center_offset()  # about the middle of the body
	z_index = 6
	_material.shader = OUTLINE
	_material.set_shader_parameter("strength", 0.0)


func _ready() -> void:
	wizard.sprite.outline(null)


func _process(delta: float) -> void:
	var on := wizard.casting and WizardStatus.is_shown(wizard)
	if not on and _shown <= 0.0 and not _attached and _clock == 0.0 and _light == null:
		return
	_shown = move_toward(_shown, 1.0 if on else 0.0, delta / FADE_SECONDS)
	if on:
		_held += delta
	else:
		_held = 0.0
		_since_full = -1.0
	var grown := clampf(_held / GROW_SECONDS, 0.0, 1.0)
	if grown >= 1.0 and _since_full < 0.0:
		_since_full = 0.0
	elif _since_full >= 0.0:
		_since_full += delta
	var active := _shown > 0.0
	if active != _attached:
		_attached = active
		wizard.sprite.outline(_material if active else null)
	var c := wizard.cast_color
	if active:
		var ring_c := Color(c.r, c.g, c.b, 1.0)
		if ring_c != _last_color:
			_last_color = ring_c
			_material.set_shader_parameter("ring_color", ring_c)
		if _shown != _last_shown:
			_last_shown = _shown
			_material.set_shader_parameter("strength", _shown)
		var art_px := wizard.get_viewport().get_canvas_transform().get_scale().x
		if art_px != _last_art_px:
			_last_art_px = art_px
			_material.set_shader_parameter("art_pixel", art_px)
		if grown != _last_grown:
			_last_grown = grown
			_material.set_shader_parameter("ring_grown", grown)
		var flare := _pulse()
		if flare != _last_flare:
			_last_flare = flare
			_material.set_shader_parameter("flare", flare)
		# Air is already pale, so its pulse flashes grey: white would not show on it
		var air := 1 if c.is_equal_approx(SpellData.SCHOOL_COLORS["Air"]) else 0
		if air != _last_air:
			_last_air = air
			_material.set_shader_parameter("flare_tint", FLARE_GREY if air == 1 else Color.WHITE)
			_material.set_shader_parameter("flare_amount",
				FLARE_AMOUNT_GREY if air == 1 else FLARE_AMOUNT_WHITE)
	_update_light(c, grown)
	if _shown > 0.01 and grown > 0.15:
		_clock += delta
		queue_redraw()
	elif _clock != 0.0:
		_clock = 0.0
		queue_redraw()


## Orbiting diamond starburst sparks and counter-rotating dashed arcane rings around a charging
## wizard; ramps subtly while growing and bursts into full arcane resonance once fully charged.
func _draw() -> void:
	if _shown <= 0.01:
		return
	var grown := clampf(_held / GROW_SECONDS, 0.0, 1.0)
	if grown <= 0.15:
		return
	var c := wizard.cast_color
	var full := _since_full >= 0.0
	var strength := _shown * smoothstep(0.15, 1.0, grown)
	var phase := _clock * (3.1 if full else 1.7)
	# Subtle outer and inner counter-rotating dashed arcane rings while charging/charged.
	var outer_r := 32.0 + 4.0 * grown
	var ring_a := strength * (0.72 if full else 0.34)
	ArcaneFx.draw_orbit_ring(self, Vector2.ZERO, outer_r, phase, 6, 28.0,
		Color(c.r, c.g, c.b, ring_a), 1.6)
	if full:
		var pulse := _pulse()
		ArcaneFx.draw_orbit_ring(self, Vector2.ZERO, 24.0 + pulse * 3.0, -phase * 1.4, 4, 42.0,
			Color(1.0, 0.96, 0.84, strength * (0.55 + 0.3 * pulse)), 1.2)
		ArcaneFx.draw_orbit_sparks(self, Vector2.ZERO, 38.0, 26.0, phase * 0.95, 6, c,
			4.6 + pulse * 1.4, strength)
	else:
		ArcaneFx.draw_orbit_sparks(self, Vector2.ZERO, 34.0, 22.0, phase * 0.9, 3, c,
			3.2, strength * 0.7)


## The light: made once there is a darkness to light, lit only while the wizard holds a stroke. Its
## brightness follows the ring's growth, so it grows with the outline. It stays where the body's
## middle is, and joins the "lights" group only while lit, so the rivals and the AI see the caster
## in the dark only
## when it shines.
func _update_light(color: Color, grown: float) -> void:
	if _light == null and _shown > 0.0 and get_tree().get_first_node_in_group("darkness") != null:
		_light = PointLight2D.new()
		Fx.lamp(_light)
		_light.texture_scale = LIGHT_RADIUS * 2.0 / Fx.TEX_SIZE
		_light.shadow_enabled = false
		add_child(_light)
	var lit := _shown > 0.0
	if lit and not is_in_group("lights"):
		add_to_group("lights")
	elif not lit and is_in_group("lights"):
		remove_from_group("lights")
	if _light != null:
		_light.color = Color(color.r, color.g, color.b)
		_light.energy = LIGHT_ENERGY * _shown * grown


## The pulse: once the ring is full it swells toward its tint and back, once every PULSE_SECONDS,
## for as long as the
## buttons are held. Zero while the ring is still growing.
func _pulse() -> float:
	if _since_full < 0.0:
		return 0.0
	# a smooth rise and fall: 0 at the start of each pulse, 1 halfway, so nothing snaps on
	var phase := fmod(_since_full, PULSE_SECONDS) / PULSE_SECONDS
	var bump := 0.5 - 0.5 * cos(TAU * phase)
	return bump  # (not squared: squaring made each pulse peak sharp, so it read as a blink)
