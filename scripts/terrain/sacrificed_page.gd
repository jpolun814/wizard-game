class_name SacrificedPage
extends Node2D

## A sacrificed page (and all its copies) flying in a high, fast arc from the sacrificing wizard to
## the world's Cauldron (#478). Players can trace it forward to locate the cauldron or backward to
## spot who just sacrificed. It moves fast enough that interception is rare, but if another wizard
## catches it mid-air they read its pre-brew `copies` (no +1) and it never enters the cauldron.

const SPEED := 920.0
const MIN_DURATION := 0.72
const MAX_DURATION := 1.75
const ARC_HEIGHT_FACTOR := 0.44
const ARC_HEIGHT_MIN := 220.0
const ARC_HEIGHT_MAX := 520.0
const TUMBLE_RATE := 16.0
const INTERCEPT_GRACE := 0.22
const INTERCEPT_RADIUS := 22.0

var page := ""
var copies := 1
var from_pos := Vector2.ZERO
var to_pos := Vector2.ZERO
var duration := 1.0
var arc_height := 280.0
var _t := 0.0
var _done := false
var _sprite: Sprite2D
var _trail: CPUParticles2D
var _world: World
var _cauldron: Cauldron
var _sacrificer_name := ""


static func launch(world: World, cauldron: Cauldron, sacrificer_name: String, p_page: String,
		p_copies: int, from: Vector2, to: Vector2) -> SacrificedPage:
	var sp := SacrificedPage.new()
	sp._world = world
	sp._cauldron = cauldron
	sp._sacrificer_name = sacrificer_name
	sp.page = p_page
	sp.copies = maxi(1, p_copies)
	sp.from_pos = from
	sp.to_pos = to
	var dist := from.distance_to(to)
	sp.duration = clampf(dist / SPEED, MIN_DURATION, MAX_DURATION)
	sp.arc_height = clampf(dist * ARC_HEIGHT_FACTOR, ARC_HEIGHT_MIN, ARC_HEIGHT_MAX)
	sp.position = from
	world.add_child(sp)
	return sp


func _ready() -> void:
	z_index = 6
	var color := PagePickup.CHANT_COLOR
	if SpellData.spells.has(page):
		color = SpellData.SCHOOL_COLORS[SpellData.spells[page].school]
	_sprite = Sprite2D.new()
	_sprite.texture = PagePickup.TUMBLE
	_sprite.hframes = PagePickup.TUMBLE_FRAMES
	var mat := ShaderMaterial.new()
	mat.shader = PagePickup.OUTLINE
	mat.set_shader_parameter("outline_color", color.lightened(0.25))
	_sprite.material = mat
	add_child(_sprite)

	_trail = Fx.trail(color.lightened(0.15), 22, 1.8, 12.0, Vector2.ZERO, "star_04", 7.0)
	_trail.material = Fx.additive()
	_trail.emitting = true
	add_child(_trail)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _sprite != null:
		_sprite.frame = int(_t * TUMBLE_RATE) % PagePickup.TUMBLE_FRAMES
	var u := clampf(_t / maxf(duration, 0.001), 0.0, 1.0)
	position = Vector2(
		lerpf(from_pos.x, to_pos.x, u),
		lerpf(from_pos.y, to_pos.y, u) - 4.0 * arc_height * u * (1.0 - u)
	)
	if not Net.online() or Net.is_host():
		if _t > INTERCEPT_GRACE and _t < duration - 0.05:
			var catcher := _find_interceptor()
			if catcher != null:
				_done = true
				if _cauldron != null and is_instance_valid(_cauldron):
					_cauldron.on_page_intercepted(catcher, page, copies, global_position)
				if _world != null:
					Net.send(_world, &"_cauldron_intercept",
						[String(catcher.name), page, copies, global_position])
				queue_free()
				return
	if u >= 1.0:
		_done = true
		if not Net.online() or Net.is_host():
			if _cauldron != null and is_instance_valid(_cauldron):
				_cauldron.on_page_arrived(page, copies)
			if _world != null:
				Net.send(_world, &"_cauldron_arrive", [page, copies])
		queue_free()


func _find_interceptor() -> Wizard:
	var best: Wizard = null
	var best_d := INF
	for w: Wizard in get_tree().get_nodes_in_group("wizards"):
		if not is_instance_valid(w) or w.dead or String(w.name) == _sacrificer_name:
			continue
		if Touching.of(w).meets_circle(global_position, INTERCEPT_RADIUS):
			var d := w.center().distance_to(global_position)
			if d < best_d:
				best_d = d
				best = w
	return best
