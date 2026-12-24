class_name GlowAura
extends Node2D

## The glow a wizard takes on for a few seconds after eating a Glowcap: a green light that goes with
## them, lighting what is hidden in the dark
## near them. It is a light, not a fire. Eating another while it lasts starts it again.

const SECONDS := 8.0
const LIGHT_RADIUS := 260.0
const GREEN := Color(0.55, 1.0, 0.65)

var light_radius := LIGHT_RADIUS  # for SpellTargets.lit_near, which asks every light
var _age := 0.0
var _light: PointLight2D  # the light itself, where there is darkness to light


## Gives a wizard the glow, or starts theirs again.
static func give(wizard: Wizard) -> void:
	for child in wizard.get_children():
		if child is GlowAura:
			child._age = 0.0
			return
	wizard.add_child(GlowAura.new())


func _ready() -> void:
	add_to_group("lights")
	z_index = 5
	position = Vector2(0, -34)  # about the middle of the body
	if get_tree().get_first_node_in_group("darkness") != null:
		_light = PointLight2D.new()
		Fx.lamp(_light)
		_light.texture_scale = LIGHT_RADIUS * 2.0 / Fx.TEX_SIZE
		_light.color = GREEN
		_light.energy = 0.9
		_light.shadow_enabled = false
		add_child(_light)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= SECONDS:
		queue_free()
		return
	_show_as_wizard_does()
	queue_redraw()


## A wizard faded from sight, or one this screen is not told of, gives no light: it would show
## where they are (in an Eclipse, a hole round nobody).
func _show_as_wizard_does() -> void:
	var wizard := get_parent() as Wizard
	var lit := not WizardStatus.is_faded(wizard) and not wizard.out_of_sight
	if _light != null:
		_light.enabled = lit
	if lit and not is_in_group("lights"):
		add_to_group("lights")
	elif not lit and is_in_group("lights"):
		remove_from_group("lights")


func _draw() -> void:
	var fade := clampf((SECONDS - _age) / 2.0, 0.0, 1.0)
	var breath := 1.0 + 0.08 * sin(_age * 3.0)
	Fx.draw_glow(self, Vector2.ZERO, LIGHT_RADIUS * 0.3 * breath,
		Color(GREEN.r, GREEN.g, GREEN.b, 0.16 * fade))
	Fx.draw_glow(self, Vector2.ZERO, 30.0 * breath, Color(GREEN.r, GREEN.g, GREEN.b, 0.22 * fade))
	# Lazy orbiting green spore/firefly starburst motes.
	for i in 5:
		var ang := _age * 1.15 + float(i) * TAU / 5.0
		var r := 34.0 + 10.0 * sin(_age * 1.7 + float(i) * 2.1)
		var pos := Vector2(cos(ang) * r, sin(ang) * r * 0.72 + sin(_age * 2.4 + float(i)) * 5.0)
		var twinkle := 0.6 + 0.4 * sin(_age * 3.8 + float(i) * 1.9)
		ArcaneFx.draw_spark(self, pos, 3.6 + 1.2 * twinkle, GREEN, fade * twinkle * 0.9)
