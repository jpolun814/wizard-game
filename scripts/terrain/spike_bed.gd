class_name SpikeBed
extends Area2D

## Strips of rock spikes standing on a passage's floor, in the dark: nobody sees them until a light
## (a flare, a fire) falls on them,
## and then they are seen for a while. Whoever touches them is cut, and a jump clears them.

const DAMAGE := 30
const HEIGHT := 36.0     # how high the spikes stand, which is how high you have to jump
const REMEMBER := 8.0    # seconds they stay in view after the light has gone
const GAP := 0.8         # seconds before the same body is cut again
const SPRITES := ["rock_spike_bed_1", "rock_spike_bed_2", "rock_spike_bed_3"]

const SINK := 6.0
# the ground's own earth: the spikes are tinted to its colors, whatever world they stand in
var rock: Texture2D
var always_seen := false  # spikes at the bottom of a pit are in plain sight, lit or not
# {"x": first column, "width": columns, "floors": the floor's row in each of them}
var strips: Array = []
var _tint := Color(0.62, 0.6, 0.68)
var _seen := 0.0
var _hurt := {}  # body -> seconds until it can be cut again
var _sprites: Array[Sprite2D] = []
var _boxes: Array[Rect2] = []


func _ready() -> void:
	add_to_group("perils")
	_tint = _tint_of(rock)
	collision_mask = 6  # the player and enemies
	var t := float(ArenaGen.TILE)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(strips[0]["x"]) if not strips.is_empty() else 1
	for strip: Dictionary in strips:
		var floors: PackedInt32Array = strip["floors"]
		var low := floors[0]
		var high := floors[0]
		for row in floors:
			low = mini(low, row)
			high = maxi(high, row)
		var box := Rect2(strip["x"] * t, low * t - HEIGHT, strip["width"] * t,
			(high - low) * t + HEIGHT + 4.0)
		_boxes.append(box)
		for k in floors.size():  # a shape for each column, so the spikes follow a slope
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(t, HEIGHT + 4.0)
			shape.shape = rect
			shape.position = Vector2((strip["x"] + k + 0.5) * t, floors[k] * t - HEIGHT * 0.5 + 2.0)
			add_child(shape)
		var x := box.position.x + 8.0
		while x < box.end.x - 4.0:
			var k := clampi(int((x - box.position.x) / t), 0, floors.size() - 1)
			var row: int = floors[k]
			var left_k := maxi(k - 1, 0)
			var right_k := mini(k + 1, floors.size() - 1)
			var sprite := Sprite2D.new()
			sprite.texture = load("res://art/props/%s.png" % SPRITES[rng.randi() % SPRITES.size()])
			sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5 + 0.8)  # it stands on the floor
			sprite.flip_h = rng.randf() < 0.5
			if right_k > left_k:
				sprite.rotation = atan2(float(floors[right_k] - floors[left_k]) * t,
					float(right_k - left_k) * t)
			# its foot is under the ground's own tiles, so it grows out of the rock
			sprite.position = Vector2(x, row * t + SINK)
			sprite.modulate = _tint
			sprite.z_index = -1
			add_child(sprite)
			_sprites.append(sprite)
			x += 26.0


func _physics_process(delta: float) -> void:
	if always_seen or _lit():
		_seen = REMEMBER
	else:
		_seen = maxf(_seen - delta, 0.0)
	for sprite in _sprites:
		sprite.modulate = _tint
	for body in _hurt.keys():
		_hurt[body] -= delta
		if _hurt[body] <= 0.0 or not is_instance_valid(body):
			_hurt.erase(body)
	for body in get_overlapping_bodies():
		if SpellTargets.affects(body) and not _hurt.has(body):
			_hurt[body] = GAP
			SpellTargets.hurt(body, DAMAGE, "Earth")
			Fx.burst(get_parent(), SpellTargets.center_of(body), Color("#b04040"), 6, 90.0, 0.3)


## What to multiply the gray spike art by so it looks cut from the ground's own rock: the earth's
## average color, scaled up to the art's brightness.
static func _tint_of(earth: Texture2D) -> Color:
	var fallback := Color(0.62, 0.6, 0.68)
	if earth == null:
		return fallback
	var image := earth.get_image()
	if image == null or image.is_empty():
		return fallback
	if image.is_compressed():
		image.decompress()
	var sum := Vector3.ZERO
	var count := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += Vector3(pixel.r, pixel.g, pixel.b)
				count += 1
	if count == 0:
		return fallback
	var mean := sum / float(count)
	return Color(minf(mean.x / 0.4, 1.0), minf(mean.y / 0.4, 1.0), minf(mean.z / 0.4, 1.0))


## True when a light is close to one of the strips.
func _lit() -> bool:
	var tree := get_tree()
	var watching := tree.get_first_node_in_group("player")
	for box in _boxes:
		if SpellTargets.lit_near(tree, box.get_center(), box.size.x * 0.5 + 40.0, watching):
			return true
	return false


## Is the strip of spikes at this point in view now.
func shown() -> bool:
	return _seen > 0.0


## What going through it does (see Perils).
func peril_at(point: Vector2) -> Dictionary:
	for box in _boxes:
		if box.grow(4.0).has_point(point):
			return {"harm": DAMAGE / GAP, "pace": 1.0}
	return {}


func peril_box() -> Rect2:
	var all := _boxes[0] if not _boxes.is_empty() else Rect2()
	for box in _boxes:
		all = all.merge(box)
	return all


func undone_by() -> Array:
	return []
