class_name Silence
extends Node2D

## Silence: a ring of the world where no sound is made. Whoever stands in it can cast nothing, spell
## or chant, until they step out or it
## fades.

const RADIUS := 200.0
const LIFE := 12.0

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var life := LIFE  # grown with the level in _ready
var _age := 0.0
var _ring: Sprite2D


## True when a point is inside any ring of silence.
static func covers(tree: SceneTree, point: Vector2) -> bool:
	for silence: Silence in tree.get_nodes_in_group("silences"):
		if silence.mutes(point):
			return true
	return false


## Whether this ring takes in a point.
func mutes(point: Vector2) -> bool:
	return Silence.mutes_from(global_position, point)


## Whether a ring lying at `place` takes in a point (an AI wizard asks it of where it saw one).
static func mutes_from(place: Vector2, point: Vector2) -> bool:
	return place.distance_to(point) <= RADIUS


func _ready() -> void:
	life = Spell.grown_for("Silence", "seconds", LIFE, level)
	add_to_group("silences")
	add_to_group("lasting")
	z_index = 2
	_ring = Sprite2D.new()
	_ring.texture = Fx.glow("circle_03")
	_ring.scale = Vector2.ONE * (RADIUS * 2.0 / Fx.TEX_SIZE)
	_ring.modulate = Color(0.55, 0.4, 0.8, 0.8)
	add_child(_ring)
	var motes := CPUParticles2D.new()  # dark motes sinking slowly, as dust settles in a held breath
	motes.amount = 22
	motes.lifetime = 2.4
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = RADIUS * 0.85
	motes.direction = Vector2.DOWN
	motes.spread = 30.0
	motes.initial_velocity_min = 4.0
	motes.initial_velocity_max = 14.0
	motes.gravity = Vector2.ZERO
	motes.texture = Fx.tex("smoke_01")
	motes.scale_amount_min = 8.0 / Fx.TEX_SIZE
	motes.scale_amount_max = 18.0 / Fx.TEX_SIZE
	motes.color_ramp = Fx.fade_ramp(Color(0.25, 0.15, 0.4, 0.55))
	motes.local_coords = false
	add_child(motes)
	Sfx.cue("Silence", "dark_whoosh", global_position, -8.0)


func _physics_process(delta: float) -> void:
	_age += delta
	_ring.modulate.a = 0.8 * clampf(minf(_age / 0.4, (life - _age) / 1.0), 0.0, 1.0)
	if _age >= life:
		queue_free()


func danger_at(_point: Vector2) -> bool:
	return false


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age"])
