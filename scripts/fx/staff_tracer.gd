class_name StaffTracer
extends Node2D

## A streak of light from the gem of a wizard's staff to the place a spell appears, so a stone that
## rises or a storm that gathers across the screen is plainly
## the wizard's doing and came from somewhere. It is only a picture: it hurts nothing and does
## nothing.

const TRAVEL := 0.22
# nearer than this the spell is at the wizard's own feet and needs no streak
const MIN_DISTANCE := 90.0

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _color := Color.WHITE
var _head: Sprite2D
var _trail: Sprite2D
var _age := 0.0
var _spark_timer := 0.0
var _burst := false
# whose staff it leaves: the streak begins at the gem as the staff is thrust out, wherever that is a
# moment after the cast
var _wizard: Wizard


## Sends the streak, unless the place is by the wizard already.
static func launch(parent: Node, from: Vector2, to: Vector2, color: Color,
	wizard: Wizard = null) -> void:
	if parent == null or from.distance_to(to) < MIN_DISTANCE:
		return
	var tracer := StaffTracer.new()
	tracer._from = from
	tracer._to = to
	tracer._color = color
	tracer._wizard = wizard
	parent.add_child(tracer)


func _ready() -> void:
	z_index = 6
	var glow := Fx.tex("light_01")
	_trail = Sprite2D.new()
	_trail.texture = glow
	_trail.material = Fx.additive()
	_trail.modulate = Color(_color.r, _color.g, _color.b, 0.0)
	add_child(_trail)
	_head = Sprite2D.new()
	_head.texture = glow
	_head.material = Fx.additive()
	_head.modulate = Color(minf(_color.r + 0.3, 1.0), minf(_color.g + 0.3, 1.0),
		minf(_color.b + 0.3, 1.0), 0.95)
	_head.scale = Vector2.ONE * 26.0 / Fx.TEX_SIZE
	_head.position = _from
	add_child(_head)


func _process(delta: float) -> void:
	_age += delta
	if _wizard != null and is_instance_valid(_wizard) and _age < TRAVEL * 0.6:
		# the staff is still coming round to the thrust, so the streak starts on its gem as it is now
		_from = WizardStance.tip(_wizard)
	var t := clampf(_age / TRAVEL, 0.0, 1.0)
	var spot := _from.lerp(_to, t)
	_head.position = spot
	_head.modulate.a = 0.95 * (1.0 - maxf(t - 0.7, 0.0) / 0.3)
	var length := _from.distance_to(spot)
	_trail.position = (_from + spot) * 0.5
	_trail.rotation = (_to - _from).angle()
	_trail.scale = Vector2(length / Fx.TEX_SIZE, 7.0 / Fx.TEX_SIZE)
	_trail.modulate.a = 0.55 * (1.0 - maxf(_age - TRAVEL * 0.5, 0.0) / (TRAVEL * 1.2))
	_spark_timer += delta
	if _age < TRAVEL and _spark_timer >= 0.035:
		_spark_timer = 0.0
		ArcaneFx.burst_sparks(get_parent(), spot, _color, 2, 28.0, 0.28, 3.6, -12.0, 7)
	if not _burst and t >= 1.0:
		_burst = true
		ArcaneFx.burst_sparks(get_parent(), _to, _color, 6, 52.0, 0.36, 4.4, -10.0, 7)
	if _age >= TRAVEL * 1.8:
		queue_free()
