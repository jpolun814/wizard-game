class_name Stalagmite
extends SpellEffect

## A spike of rock that rises out of the ground as a point-up triangle, its base hidden inside the
## ground. It hurts whatever
## touches it, and stays where it grew.

const TICK := 0.5
const DAMAGE := 6
const RISE := 0.3  # seconds it takes to grow

# the triangle, relative to the middle of its base, which is in the ground; set by the arena before
# setup
var polygon := PackedVector2Array()
var rock: Texture2D  # the biome's earth, which the spike is made of; set by the arena before setup
var _damage: float = DAMAGE  # grown with the level in _begin
var _picture: ImageTexture
var _rising: Tween

func _begin(origin: Vector2, _aim_angle: float) -> void:
	_damage = grown("damage", DAMAGE)
	_life = INF
	add_to_group("lasting")
	add_to_group("danger")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tall := absf(polygon[2].y)
	_picture = RockArt.spike(rock, absf(polygon[1].x - polygon[0].x), tall, true, false, int(origin.x))
	z_index = -1  # behind the ground, which hides its base
	var shape := ConvexPolygonShape2D.new()
	shape.points = polygon
	_add_shape(shape)
	scale.y = 0.0
	_rising = create_tween()
	_rising.tween_property(self, "scale:y", 1.0,
		RISE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.cue("Stalagmite", "rocks", origin, -2.0)
	Fx.debris(get_parent(), origin, Color("#8a6a4a"), 6, 120.0)


func _act(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_damage_overlapping(_damage)


## A spire of the ground's own stone with spurs beside it, rough and lit from the left (see
## RockArt.spike).
func _draw() -> void:
	draw_texture_rect(_picture, RockArt.spike_rect(_picture, true, absf(polygon[2].y)), false)


func danger_at(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point - global_position,
		polygon) or (point - global_position).length() < 24.0


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age"])


func show_standing(_said: Dictionary) -> void:
	if _age > RISE:
		_rising.kill()
		scale = Vector2.ONE
