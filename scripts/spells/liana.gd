class_name Liana
extends FloraSpell

## Liana: a vine grows up out of the ground where the line began, as high as the line you drew.
## Touch it and press W to take
## hold, then W and S to climb. It stays until fire burns it.

const LINK := 50.0        # each piece of vine, from the pixel art, is this long

static var vine := Motion.of("Liana", "climb")
static var max_rise: float = vine["most"]   # the highest the vine climbs above the ground
static var min_rise: float = vine["least"]    # even a short line grows a vine you can climb
# the drawn leaf and line, in world points; set before the vine enters the tree
var line := PackedVector2Array()
var _top := Vector2.ZERO
var _bottom := Vector2.ZERO
var _age := 0.0
var _hang: Node2D
var _hitbox: Area2D  # the size of the vine as it is drawn, grown: what a hand takes hold of


## Whose sounds it makes (see FloraSpell).
func spell_owner() -> String:
	return "Liana"


func _ready() -> void:
	add_to_group("climbables")
	# The vine springs from the ground under where the line began and climbs as high as the line you
	# drew went.
	var foot := _ground_at(line[0])
	var high := line[0].y
	for p in line:
		high = minf(high, p.y)
	_bottom = foot
	_top = Vector2(foot.x, clampf(high, foot.y - max_rise, foot.y - min_rise))
	global_position = _top
	# The vine: pieces of the swamp vine turned upright, one above another. It grows up out of the
	# ground.
	_hang = Node2D.new()
	_hang.z_index = -1
	# its origin is at the ground, so it grows from there
	_hang.position = Vector2(0, _bottom.y - _top.y)
	add_child(_hang)
	var length := _bottom.y - _top.y
	var pieces := ceili(length / LINK)
	for i in pieces:
		var piece := Sprite2D.new()
		piece.texture = load("res://art/props/dusk_vine.png")
		piece.rotation = PI * 0.5
		piece.flip_v = i % 2 == 1
		piece.modulate = Color(0.8, 1.0, 0.65)
		piece.position = Vector2(0, -(i * LINK + LINK * 0.5))
		_hang.add_child(piece)
	# (a piece is turned upright, and reaches a little past its link at each end)
	var leaf := Drawn.solid_box(load("res://art/props/dusk_vine.png")).size
	var past := (leaf.x - LINK) * 0.5
	_hitbox = Touching.boxed(Rect2(-leaf.y * 0.5, length - pieces * LINK - past, leaf.y,
		pieces * LINK + past * 2.0))
	add_child(_hitbox)
	_hang.scale = Vector2(1.0, 0.02)
	create_tween().tween_property(_hang, "scale:y", 1.0, 0.6).set_ease(Tween.EASE_OUT)
	Fx.debris(get_parent(), foot, Color("#4a6a30"), 6, 120.0)
	Sfx.cue("Liana", "rustle", foot, -6.0)  # a rustle of leaves


func _physics_process(delta: float) -> void:
	_age += delta
	_burn(delta, Rect2(_top.x - 10.0, _top.y, 20.0, _bottom.y - _top.y))


## True when a climber may take hold: their hitbox touches the vine as it is drawn, and their hands
## are where one climbs it.
func can_grab(hitbox: Touching, hands: Vector2) -> bool:
	return climbs_at(hands) and hitbox.meets_area(_hitbox)


## True while hands at this height are on the part of it that is climbed: a climber who goes past
## either end of that steps off.
func climbs_at(hands: Vector2) -> bool:
	return hands.y >= _top.y - 4.0 and hands.y <= _bottom.y + 12.0


func vine_x() -> float:
	return _top.x


func top_y() -> float:
	return _top.y


func bottom_y() -> float:
	return _bottom.y
