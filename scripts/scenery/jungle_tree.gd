class_name JungleTree
extends Node2D

## A great tree of the jungle: walk through its roots. The large ones have the oak's ledges to stand
## on, which one can jump up
## through and drop from, and a vine hanging from the high one on the right to climb. Its origin is
## the foot of the trunk, on the ground.

# 208 x 234; its trunk's base is a little left of the middle
const PICTURE := preload("res://art/props/great_oak.png")
# the same tree drawn at twice the size, for the larger
const BIG := preload("res://art/props/great_oak_big.png")
const VINE := preload("res://art/props/jungle_vine.png")
const TILE := 32
## The ledges, as the Great Oak spell's [height above the base, left edge, right edge] at the
## picture's own size. (Its own list is not used,
## so the wizards' map of the ways can load this without the spell.) The third is the high one on
## the right, which a vine hangs from; it is
## cut to whole columns, so that a wizard walking off either end clears it.
const LEDGES := [[30.0, -36.0, -10.0], [112.0, -44.0, -12.0], [156.0, 40.0, 88.0],
	[212.0, -26.0, 44.0]]
const VINE_LEDGE := 2
const MAX_BRIDGE := 9  # the most columns a rope bridge spans
# how far the picture is let down into the ground, at its own size, so that no edge of it shows at
# the surface (a little: the ledges stay where the picture draws them)
const SINK := 2.0
const FOOTPRINT := 6  # columns either side of the trunk that its roots spread over
# the trunk's base is this far left of the middle of the picture, at the picture's own size
const TRUNK_SHIFT := 12.0

# how many times the size of its picture: 2 and 3 (every tree has the oak's ledges and a vine)
var size := 2
var mirror := false  # the picture turned about, ledges, vine and all
# how far the ground falls away under the roots, on the lowest side: the roots are drawn on down
# that far
var drop := 0.0
# how far below the foot of the trunk the ground is where the vine hangs (it is a little to the
# side)
var vine_ground := 0.0


## Where the vine's ledge and the vine are, in columns from the one the trunk stands in: {"first",
## "last": the columns the ledge covers whole,
## "vine": the column the vine hangs in, "rows": how many rows above the ground the top of the ledge
## is, rounded up}.
static func layout(tree_size: int, mirrored: bool) -> Dictionary:
	var scale_up := float(tree_size)
	var ledge: Array = LEDGES[VINE_LEDGE]
	var first: int
	var last: int
	var vine: int
	if not mirrored:
		first = ceili((TILE * 0.5 + ledge[1] * scale_up) / TILE)
		last = floori((TILE * 0.5 + ledge[2] * scale_up) / TILE) - 1
		vine = last + 1
	else:
		first = ceili((TILE * 0.5 - ledge[2] * scale_up) / TILE)
		last = floori((TILE * 0.5 - ledge[1] * scale_up) / TILE) - 1
		vine = first - 1
	return {"first": first, "last": last, "vine": vine,
		"rows": ceili((ledge[0] * scale_up - 2.0) / TILE)}


## The rope bridges between neighboring large trees of the same size on level ground: [{"first",
## "last": the columns the bridge covers,
## "row": the row its planks lie on (the same as the two ledges it joins)}]. A bridge runs from the
## end of one tree's high ledge to the start of the next's.
static func bridges(trees: Array, floors: PackedInt32Array) -> Array:
	var out := []
	for k in range(trees.size() - 1):
		var left: Dictionary = trees[k]
		var right: Dictionary = trees[k + 1]
		if (left["size"] < 2 or left["size"] != right["size"]
				or floors[left["column"]] != floors[right["column"]]):
			continue
		var a := layout(left["size"], left["mirror"])
		var b := layout(right["size"], right["mirror"])
		var first: int = left["column"] + a["last"] + 1
		var last: int = right["column"] + b["first"] - 1
		if last - first + 1 >= 1 and last - first + 1 <= MAX_BRIDGE:
			out.append({"first": first, "last": last, "row": floors[left["column"]] - a["rows"],
				"tree": left["column"]})
	return out


## The middle of the vine's ledge, from the foot of the trunk: where a page lies.
static func perch(tree_size: int, mirrored: bool) -> Vector2:
	var spot := layout(tree_size, mirrored)
	return Vector2(((spot["first"] + spot["last"] + 1) * 0.5 - 0.5) * TILE,
		-LEDGES[VINE_LEDGE][0] * float(tree_size))


func _ready() -> void:
	# behind the rock of the ground (which is at -11), so that the foot of the trunk is hidden by it
	# and never ends in a hard line
	z_index = -12
	var scale_up := float(size)
	var way := -1.0 if mirror else 1.0
	var sprite := Sprite2D.new()
	var picture: Texture2D = BIG if size == 2 else PICTURE
	sprite.texture = picture
	sprite.flip_h = mirror
	sprite.position = Vector2(TRUNK_SHIFT * way * scale_up,
		-picture.get_height() * 0.5 + SINK * scale_up)
	# a touch brighter than the trunks painted into the distance, so a tree to climb stands out from
	# them
	sprite.modulate = Color(1.18, 1.1, 1.12)
	add_child(sprite)
	# the lowest strip of the picture, drawn down as far as the ground falls away, so that no flat foot
	# hangs over a slope
	if drop > 0.0:
		var strip := Sprite2D.new()
		strip.texture = picture
		strip.region_enabled = true
		strip.region_rect = Rect2(0.0, picture.get_height() - 4.0 * scale_up, picture.get_width(),
			4.0 * scale_up)
		strip.flip_h = mirror
		strip.scale = Vector2(1.0, drop / (4.0 * scale_up))  # (only stretched down, to reach the ground)
		strip.position = Vector2(TRUNK_SHIFT * way * scale_up, SINK * scale_up + drop * 0.5)
		strip.modulate = sprite.modulate
		add_child(strip)
	# the oak's ledges, as the spell's own tree has: one-way, jump up through, land on top
	var ledges := StaticBody2D.new()
	ledges.collision_layer = 16
	# the leaves of a great tree: what falls from the sky goes through them (see Boulder and
	# SparkStrike)
	ledges.add_to_group("canopy")
	ledges.collision_mask = 0
	var spot := layout(size, mirror)
	for k in LEDGES.size():
		var ledge: Array = LEDGES[k]
		var left: float = ledge[1] * scale_up
		var right: float = ledge[2] * scale_up
		if mirror:
			left = -ledge[2] * scale_up
			right = -ledge[1] * scale_up
		# the one with the vine runs from one column's edge to another's, for the wizards' map of the ways
		if k == VINE_LEDGE:
			left = spot["first"] * TILE - TILE * 0.5
			right = (spot["last"] + 1) * TILE - TILE * 0.5
		var plank := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(right - left, 10.0)
		plank.shape = rect
		plank.position = Vector2((left + right) * 0.5, -ledge[0] * scale_up + 5.0)
		plank.one_way_collision = true
		plank.one_way_collision_margin = 6.0
		ledges.add_child(plank)
	add_child(ledges)
	# the vine, climbed like a rope ladder: it hangs from the outer end of the high ledge
	var vine := RopeLadder.new()
	vine.texture = VINE
	vine.sway = true
	vine.modulate = Color(0.75, 1.0, 0.65)
	vine.height = LEDGES[VINE_LEDGE][0] * scale_up + vine_ground
	vine.position = Vector2(spot["vine"] * TILE, vine_ground)
	add_child(vine)
	# (the tree is far behind the ground, but the vine is climbed, so it stays in front of everything)
	vine.z_index = 12
