class_name Firewall
extends SpellEffect

## A wall of fire along the ground under the stroke. For a moment only the foot of it flickers, so
## there is time to get clear; then the whole wall takes light.
## It burns whoever stands in it; anyone can walk through.

const WARN := 1.0   # seconds the foot of the wall flickers before the whole wall takes light
const LIFE := 4.0   # seconds it burns once lit
const TICK := 0.5
const DAMAGE := 2
const HEIGHT := 120.0
const SPACING := 26.0  # a wall drawn wide is a row of these, this far apart

# body id -> the physics frame the wall last burned it, shared by its columns as `owed` is: a
# creature has no safety after a blow, so the wall itself sees that only one column burns it
var burned := {}


var _flames: Array[AnimatedSprite2D] = []
var _embers: CPUParticles2D
var _lit := false
var _damage: float = DAMAGE  # grown with the level in _begin
func _begin(origin: Vector2, _aim_angle: float) -> void:
	_damage = grown("damage", DAMAGE)
	material = Fx.additive()  # fire adds light to what is behind it
	_life = WARN + LIFE
	global_position = SpellTargets.drawn_ground(get_world_2d(), origin) - Vector2(0, HEIGHT * 0.5)
	var rect := RectangleShape2D.new()
	rect.size = Vector2(24, HEIGHT + 4.0)
	_add_shape(rect)
	_add_flames()
	add_to_group("danger")
	add_to_group("fires")
	Sfx.cue("Firewall", "fire", global_position, -10.0)


## Four tall flames of the pixel fire, overlapping up the wall so they read as one wall of fire,
## with embers rising.
func _add_flames() -> void:
	for i in 4:
		var flame := PixelFx.sprite("fire_112", 14.0 + i * 2.0, true)
		flame.offset = Vector2(0, -PixelArt.FX["fire_112"]["size"].y * 0.5)
		flame.position = Vector2(0, HEIGHT * 0.5 - i * HEIGHT / 3.0)
		flame.flip_h = i % 2 == 1
		flame.frame = i * 2
		flame.z_index = 1 - i % 2
		flame.visible = i == 0  # only the foot shows until the wall is lit
		_flames.append(flame)
		add_child(flame)
	var embers := Fx.trail(Color(1.0, 0.55, 0.2), 24, 0.8, 20.0, Vector2(0, -60), "spark_01", 6.0)
	PixelFx.wear_ember(embers)
	embers.direction = Vector2.UP
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(14, HEIGHT * 0.4)
	embers.emitting = false
	_embers = embers
	add_child(embers)


func _act(delta: float) -> void:
	if not _lit:
		_flames[0].modulate.a = 0.45 + 0.4 * Dice.looks.randf()  # the foot of the wall gutters
		if _age < WARN:
			return
		_lit = true
		for flame in _flames:
			flame.visible = true
			flame.modulate.a = 1.0
		_embers.emitting = true
		Sfx.cue("Firewall", "burn", global_position)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_damage_overlapping(_damage)


func _takes(body: Node2D) -> bool:
	var frame := Engine.get_physics_frames()
	if burned.get(body.get_instance_id(), -1) == frame:
		return false
	burned[body.get_instance_id()] = frame
	return true


## Put out by water or cold: the wall dies at once.
func quench() -> void:
	_finish()


## The light the firewall throws on what's behind it; the flames themselves are sprites.
func _draw() -> void:
	Fx.draw_glow(self, Vector2(0, 10), HEIGHT * (0.55 if _lit else 0.2),
		Color(1.0, 0.4, 0.1, (0.3 if _lit else 0.15) * _fade()))


## Points up the middle of the wall, from its foot to its top, a flame's height apart.
## Until the wall is lit only its foot is a flame.
func flame_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in (5 if _lit else 1):
		points.append(global_position + Vector2(0, HEIGHT * 0.5 - i * HEIGHT / 4.0))
	return points


func danger_at(point: Vector2) -> bool:
	return (absf(point.x - global_position.x) < 24.0 and absf(point.y - global_position.y) < HEIGHT
		* 0.5 + 10.0)


## What this fire is to everything else that cares about fire (FireQueries.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	var fires := []
	for point in flame_points():
		fires.append({"at": point, "heat": 1.0, "size": 12.0, "shot": false})
	return fires


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_lit", "_tick"])


func show_standing(_said: Dictionary) -> void:
	if _lit:
		for flame in _flames:
			flame.visible = true
			flame.modulate.a = 1.0
		_embers.emitting = true
