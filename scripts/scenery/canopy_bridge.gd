class_name CanopyBridge
extends Node2D

## A rope bridge hung between the boughs of two neighboring great trees of the jungle, so the
## treetops can be crossed without going down: slats on two ropes, a hand rope tied to them, and a
## stake at each end. It hangs a little slack. Its origin is the left end of the deck. It is one-
## way, like the boughs: jump up through it, land on top, and S drops through.

const SLAT := preload("res://art/props/jungle/bridge_slat.png")
const ROPE := preload("res://art/props/jungle/bridge_rope.png")
const CORD := preload("res://art/props/jungle/bridge_cord.png")
const POST := preload("res://art/props/jungle/bridge_post.png")
const SLAT_STEP := 12     # pixels from one slat to the next
const RAIL := 28.0        # how high the hand rope is over the deck at its stakes
const TIE_STEP := 24      # pixels from one tie to the next

var end := Vector2(96.0, 0.0)  # the right end of the deck, from the left


func _ready() -> void:
	z_index = -1  # behind whoever crosses it
	# the hand rope hangs a little slacker than the straight, so the ties shorten toward the middle
	var long := int(end.x)
	for x in range(TIE_STEP / 2, long - 8, TIE_STEP):
		var top := _hand(x)
		var tie := _piece(CORD, Vector2(x - 2, roundf(top)))
		tie.region_enabled = true
		tie.region_rect = Rect2(0, 0, CORD.get_width(), roundf(_deck(x) - top))
	for x in range(0, long, ROPE.get_width()):
		_piece(ROPE, Vector2(x, roundf(_hand(x)) - 2.0))
		_piece(ROPE, Vector2(x, roundf(_deck(x)) + 3.0))
	for x in range(1, long - SLAT.get_width() / 2, SLAT_STEP):
		_piece(SLAT, Vector2(x, roundf(_deck(x + SLAT.get_width() * 0.5)) - 1.0))
	for x: float in [0.0, end.x]:
		_piece(POST, Vector2(x - POST.get_width() * 0.5, roundf(_deck(x) - RAIL) - 6.0))
	_lay_planks()


func _piece(picture: Texture2D, at: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = picture
	sprite.centered = false
	sprite.position = at
	add_child(sprite)
	return sprite


## How far something hanging between the two ends has dropped from the straight line at x.
func _slack(x: float, most: float) -> float:
	var t := clampf(x / end.x, 0.0, 1.0)
	return most * 4.0 * t * (1.0 - t)


## The height of the walking surface at x.
func _deck(x: float) -> float:
	var t := clampf(x / end.x, 0.0, 1.0)
	return end.y * t + JungleTree.sag(end.length(), t)


## The height of the hand rope at x: its own curve, apart from how far the deck hangs.
func _hand(x: float) -> float:
	return (end.y * clampf(x / end.x, 0.0, 1.0) - RAIL
		+ _slack(x, minf(10.0, 3.0 + end.x * 0.02) + RAIL * 0.4))


func _lay_planks() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	var pieces := maxi(1, ceili(end.x / 32.0))
	for i in pieces:
		var line := SegmentShape2D.new()
		line.a = Vector2(end.x * i / pieces, _deck(end.x * i / pieces))
		line.b = Vector2(end.x * (i + 1) / pieces, _deck(end.x * (i + 1) / pieces))
		var shape := CollisionShape2D.new()
		shape.shape = line
		shape.one_way_collision = true
		shape.one_way_collision_margin = 6.0
		body.add_child(shape)
	add_child(body)
