class_name JungleTree
extends Node2D

## A modular tall jungle tree built from 1:1 dark-gothic pixel art pieces (tools/jungle_parts):
## flaring buttress roots, stacked trunk segments, tiered mossy boughs, and a broad flat-topped
## canopy crown. Its boughs and vines are laid out once, as the world is generated (see grow), and
## the picture, the planks, the map of the ways and the rope bridges all read that one record.

const TRUNK_BASES := [
	preload("res://art/props/jungle/trunk_base_a.png"),
	preload("res://art/props/jungle/trunk_base_b.png"),
]
const TRUNK_MIDS := [
	preload("res://art/props/jungle/trunk_mid_a.png"),
	preload("res://art/props/jungle/trunk_mid_b.png"),
]
## The kinds of bough: "lift" is how far the walking surface stands above the trunk end, in pixels,
## at each column's edge. tools/jungle_parts/build_trees.py draws them from the same numbers.
## (Every lift ends on a whole row, so a bridge meets a tip flush.)
const BOUGHS := {
	"short": {"picture": preload("res://art/props/jungle/bough_short.png"),
		"lift": [0, 0, 0, 0, 0, 0, 0]},
	"mid": {"picture": preload("res://art/props/jungle/bough_mid.png"),
		"lift": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]},
	"long": {"picture": preload("res://art/props/jungle/bough_long.png"),
		"lift": [0, -2, -4, -6, -7, -8, -8, -8, -8, -7, -6, -4, -2, 0, 0, 0]},
	"curved": {"picture": preload("res://art/props/jungle/bough_curved.png"),
		"lift": [0, -8, -14, -16, -14, -8, 0, 10, 22, 36, 50, 64]},
	"rising": {"picture": preload("res://art/props/jungle/bough_rising.png"),
		"lift": [0, 10, 19, 29, 38, 48, 58, 67, 77, 86, 96]},
	"drooping": {"picture": preload("res://art/props/jungle/bough_drooping.png"),
		"lift": [0, -10, -19, -29, -38, -48, -58, -67, -77, -86, -96]},
}
const CROWNS := [
	preload("res://art/props/jungle/canopy_crown_a.png"),
	preload("res://art/props/jungle/canopy_crown_b.png"),
]
const VINE := preload("res://art/props/jungle_vine.png")

const TILE := 32
const SEG_ROWS := 8          # rows per seamless mid-trunk texture (256 px)
const SEG_H := SEG_ROWS * TILE
const STEP_ROWS := 7         # rows of height for each step of `size`
const BOUGH_ART_PAD := 12    # pixels of picture over a bough's highest surface
const BOUGH_ART_ROOT := 16   # pixels of picture that run into the trunk
const BOUGH_START := 3       # the column from the trunk's where a bough's surface begins
const CROWN_DECK_Y := 64.0   # walkable top row inside canopy_crown_a/b.png
const CROWN_HALF := 10       # crown deck spans [-10 .. +9] (20 whole columns = 640 px)
const MAX_BRIDGE := 48       # most columns a rope bridge spans between world-trees
const SAG_MOST := 16.0    # the most a bridge's deck hangs, in pixels
const GROUND_STEP := 4     # columns from one place on the ground to the next
const MOST_BRIDGES := 4      # between one pair of trees
const SINK := 8.0            # root base overlap into the mud so no seam shows
const FOOTPRINT := 9         # columns either side of the trunk checked for ground drop

# `size` times STEP_ROWS is how many rows up the crown's deck is.
var size := 8
var mirror := false
# How far the ground falls away under the roots, on the lowest side.
var drop := 0.0
var boughs: Array = []  # as grow lays them out
var vines: Array = []


## The record of one great tree: its boughs, the crown, and the vines that lead up to each. A bough
## is {"shape", "side": 1 to the right or -1, "rows": how high its trunk end is}; a vine is {"col",
## "top", "bottom": pixels above the trunk's ground, "from", "to": the standing places it joins, as
## (column from the trunk, rows up)}.
static func grow(column: int, tree_size: int, mirrored: bool, floors: PackedInt32Array,
	rng: RandomNumberGenerator) -> Dictionary:
	var laid: Array = []
	var crown_rows := tree_size * STEP_ROWS
	var side := -1 if mirrored else 1
	var row := 4
	var last_shape := ""
	while row <= crown_rows - 5:
		var bough := _fit(laid, side, row, last_shape, column, crown_rows, floors, rng)
		if bough.is_empty():
			row += 1
			continue
		laid.append(bough)
		last_shape = bough["shape"]
		# a short one a jump above a long one: a step up with no vine
		if rng.randf() < 0.6:
			var step := {"shape": "short", "side": side, "rows": row + 3}
			if _stepped(step, bough) and _clears(laid, step, column, crown_rows, floors):
				laid.append(step)
		side = -side
		row += rng.randi_range(3, 4)
	var tree := {"column": column, "size": tree_size, "mirror": mirrored, "boughs": laid}
	tree["vines"] = _hang(tree, floors)
	return tree


## A bough of some shape that has room at this height, or an empty dictionary.
static func _fit(laid: Array, side: int, row: int, avoid: String, column: int, crown_rows: int,
	floors: PackedInt32Array, rng: RandomNumberGenerator) -> Dictionary:
	var shapes: Array = BOUGHS.keys()
	shapes.erase(avoid)
	while not shapes.is_empty():
		var shape: String = shapes.pop_at(rng.randi_range(0, shapes.size() - 1))
		var bough := {"shape": shape, "side": side, "rows": row}
		if _clears(laid, bough, column, crown_rows, floors):
			return bough
	return {}


## Whether a short bough is a jump up from a long flat one under it, past whose end there is room to
## leap from.
static func _stepped(upper: Dictionary, lower: Dictionary) -> bool:
	return (upper["shape"] == "short" and lower["shape"] in ["mid", "long"]
		and upper["side"] == lower["side"] and int(upper["rows"]) - int(lower["rows"]) == 3)


## Whether a bough keeps room to stand under it off the ground, the same (four rows) off every
## other on its side but the one it is a step up from, and four under the crown.
static func _clears(laid: Array, bough: Dictionary, column: int, crown_rows: int,
	floors: PackedInt32Array) -> bool:
	for i in _cols(bough):
		var at := column_of(bough, i)
		var row := row_of(bough, i)
		var across := column + at
		if across < 0 or across >= floors.size():
			return false
		if row - (floors[column] - floors[across]) < 4:
			return false
		if absi(at) <= CROWN_HALF and row > crown_rows - 4:
			return false
		for other: Dictionary in laid:
			if (other["side"] == bough["side"] and i < _cols(other) and absi(row - row_of(other, i)) < 4
					and not _stepped(bough, other) and not _stepped(other, bough)):
				return false
	return true


static func _cols(bough: Dictionary) -> int:
	return (BOUGHS[bough["shape"]]["lift"] as Array).size() - 1


## The column, from the trunk's, of the i-th column of a bough counted outward.
static func column_of(bough: Dictionary, i: int) -> int:
	return int(bough["side"]) * (BOUGH_START + i)


## Pixels above the trunk's ground of the middle of a bough's i-th column.
static func height_of(bough: Dictionary, i: int) -> float:
	var lift: Array = BOUGHS[bough["shape"]]["lift"]
	return float(int(bough["rows"]) * TILE) + (float(lift[i]) + float(lift[i + 1])) * 0.5


## The same in whole rows, as the map of the ways has it.
static func row_of(bough: Dictionary, i: int) -> int:
	return roundi(height_of(bough, i) / TILE)


## Every bough gets a vine unless it is a step up from another. A vine goes down to the next
## bough under it where there is one, and to the ground where there is not. The crown hangs one
## down to the highest bough under its deck.
static func _hang(tree: Dictionary, floors: PackedInt32Array) -> Array:
	var out := []
	var column: int = tree["column"]
	var laid: Array = tree["boughs"]
	for bough: Dictionary in laid:
		var cols := _cols(bough)
		if laid.any(func(other: Dictionary) -> bool: return _stepped(bough, other)):
			continue
		# as far out as there is room to stand, at its foot, its head and the way off it
		for i in range(cols - 2, -1, -1):
			var off := _way_off(laid, bough, i)
			var under := _under(laid, bough, i)
			if off < 0 or not _open(laid, bough, i) or not (under.is_empty() or _open(laid, under, i)):
				continue
			var at := column_of(bough, i)
			var bottom_rows := floors[column] - floors[column + at]
			var bottom := float(bottom_rows * TILE)
			if not under.is_empty():
				bottom_rows = row_of(under, i)
				bottom = height_of(under, i)
			out.append({"col": at, "top": height_of(bough, i), "bottom": bottom,
				"from": Vector2i(at, bottom_rows),
				"to": Vector2i(column_of(bough, off), row_of(bough, off))})
			break
	var top: Dictionary = laid[-1]
	for other: Dictionary in laid:
		if other["rows"] > top["rows"]:
			top = other
	for i in range(mini(_cols(top), CROWN_HALF - BOUGH_START) - 1, -1, -1):
		if _open(laid, top, i):
			var col := column_of(top, i)
			var crown_rows: int = tree["size"] * STEP_ROWS
			out.append({"col": col, "top": float(crown_rows * TILE), "bottom": height_of(top, i),
				"from": Vector2i(col, row_of(top, i)),
				"to": Vector2i(col - 2 * int(top["side"]), crown_rows)})
			break
	return out


## Whether there is room to stand on a bough's i-th column (nothing on its side within three rows
## over it).
static func _open(laid: Array, bough: Dictionary, i: int) -> bool:
	return laid.all(func(other: Dictionary) -> bool:
		if other["side"] != bough["side"] or i >= _cols(other):
			return true
		var over := row_of(other, i) - row_of(bough, i)
		return over <= 0 or over > 3)


## The highest bough under a bough's i-th column, or an empty dictionary.
static func _under(laid: Array, bough: Dictionary, i: int) -> Dictionary:
	var under := {}
	for other: Dictionary in laid:
		if (other["side"] == bough["side"] and i < _cols(other) and row_of(other, i) < row_of(bough, i)
				and (under.is_empty() or row_of(other, i) > row_of(under, i))):
			under = other
	return under


## The column a climber of the vine at the i-th steps off to: two along, which marks it as a vine,
## and no higher than the vine's end. -1 when there is none.
static func _way_off(laid: Array, bough: Dictionary, i: int) -> int:
	for off in [i - 2, i + 2]:
		if (off >= 0 and off < _cols(bough) and row_of(bough, off) <= row_of(bough, i)
				and _open(laid, bough, off)):
			return off
	return -1


## The places to stand on a tree, as (column from the trunk, rows up), for the map of the ways.
static func stands(tree: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for bough: Dictionary in tree["boughs"]:
		for i in _cols(bough):
			out.append(Vector2i(column_of(bough, i), row_of(bough, i)))
	for col in range(-CROWN_HALF, CROWN_HALF):
		out.append(Vector2i(col, int(tree["size"]) * STEP_ROWS))
	return out


## Whether a page floating over a bough's i-th column would hang clear of the next bough up.
static func _airy(laid: Array, bough: Dictionary, i: int) -> bool:
	return laid.all(func(other: Dictionary) -> bool:
		if other["side"] != bough["side"] or i >= _cols(other):
			return true
		var over := row_of(other, i) - row_of(bough, i)
		return over <= 0 or over > 4)


## Where pages may lie on a tree, as (columns from the trunk, pixels above its ground): near the tip
## of each bough that has room over it (a long one has a second spot nearer the trunk), and on the
## crown.
static func lies(tree: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var laid: Array = tree["boughs"]
	for bough: Dictionary in laid:
		var spots := [_cols(bough) - 2]
		if _cols(bough) >= 10:
			spots.append(3)
		for i: int in spots:
			if _airy(laid, bough, i):
				out.append(Vector2(column_of(bough, i), height_of(bough, i)))
	out.append(Vector2(0.0, -perch(tree["size"]).y))
	return out


## Every column of every bough a page may hang over, and of the crown, as (columns from the trunk,
## pixels above the tree's ground): what `lies` picks its few from.
static func decks(tree: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var laid: Array = tree["boughs"]
	for bough: Dictionary in laid:
		for i in _cols(bough):
			if _airy(laid, bough, i):
				out.append(Vector2(column_of(bough, i), height_of(bough, i)))
	for col in range(-CROWN_HALF, CROWN_HALF):
		out.append(Vector2(col, -perch(tree["size"]).y))
	return out


## Where the wizards of a match may start, on the trees or on the ground, each as far from the rest
## as the world allows: {the standing tile: where the first pages lie beside it, in pixels}. Only
## level footing, so that a wizard set on a tile stands on it.
static func starts(trees: Array, floors: PackedInt32Array, count: int,
	ground: Array[int]) -> Dictionary:
	var spots := {}  # tile -> stack
	for tree: Dictionary in trees:
		var column: int = tree["column"]
		var laid: Array = tree["boughs"]
		var pairs := []  # [column stood on, column of the pages, rows up], from the trunk
		for bough: Dictionary in laid:
			if not bough["shape"] in ["short", "mid"]:
				continue
			for pair: Array in [[4, 1], [8, 6]]:
				if (pair[0] < _cols(bough) and _open(laid, bough, pair[0])
						and _open(laid, bough, pair[1])):
					pairs.append([column_of(bough, pair[0]), column_of(bough, pair[1]), bough["rows"]])
		var crown: int = tree["size"] * STEP_ROWS
		# (the crown holds a few, for a world of one tree with little level wood)
		for pair: Array in [[-8, -6], [-3, -4], [3, 4], [8, 6]]:
			pairs.append([pair[0], pair[1], crown])
		for pair: Array in pairs:
			var tile := Vector2i(column + pair[0], floors[column] - pair[2] - 1)
			spots[tile] = Vector2((column + pair[1] + 0.5) * TILE, (tile.y + 1) * TILE + 2.0)
	for column in ground:
		if ground.has(column + GROUND_STEP) and floors[column + GROUND_STEP] == floors[column]:
			spots[Vector2i(column, floors[column] - 1)] = Vector2(
				(column + GROUND_STEP + 0.5) * TILE, floors[column] * TILE + 2.0)
	var out := {}
	var free: Array = spots.keys()
	while out.size() < count and not free.is_empty():
		var best: Vector2i = free[0]
		var best_gap := -1.0
		for tile: Vector2i in free:
			var gap := 1.0e9
			for other: Vector2i in out:
				gap = minf(gap, Vector2(tile).distance_to(Vector2(other)))
			if gap > best_gap:
				best_gap = gap
				best = tile
		free.erase(best)
		out[best] = spots[best]
	return out


## The columns of the ground where something may be set down, clear of the trunks.
static func ground_columns(trees: Array, width: int) -> Array[int]:
	var out: Array[int] = []
	for column in range(SurfaceGen.MARGIN + 6, width - SurfaceGen.MARGIN - 6, GROUND_STEP):
		if off_the_trunks(trees, column):
			out.append(column)
	return out


## True when the column of the ground is clear of every trunk.
static func off_the_trunks(trees: Array, column: int) -> bool:
	return trees.all(func(tree: Dictionary) -> bool: return absi(column - tree["column"]) > 5)


## The tiles of the trees' wood and the bridges', in the world: {tile: true}.
static func wood(trees: Array, floors: PackedInt32Array) -> Dictionary:
	var out := {}
	for tree: Dictionary in trees:
		var foot := Vector2i(tree["column"], floors[tree["column"]])
		for place in stands(tree):
			out[foot + Vector2i(place.x, -place.y)] = true
	for bridge: Dictionary in bridges(trees, floors):
		for cell in bridge_cells(bridge):
			out[cell] = true
	return out


## The ends of a tree that face one side, as (column of the world, row of the world).
static func _tips(tree: Dictionary, side: int, floors: PackedInt32Array) -> Array[Vector2i]:
	var column: int = tree["column"]
	var out: Array[Vector2i] = []
	for bough: Dictionary in tree["boughs"]:
		if bough["side"] == side:
			var last := _cols(bough) - 1
			var lift: Array = BOUGHS[bough["shape"]]["lift"]
			var rows := int(bough["rows"]) + roundi(float(lift[-1]) / TILE)
			out.append(Vector2i(column + column_of(bough, last), floors[column] - rows))
	out.append(Vector2i(column + (CROWN_HALF - 1 if side > 0 else -CROWN_HALF),
		floors[column] - int(tree["size"]) * STEP_ROWS))
	return out


## Rope bridges between the facing ends of neighboring trees, level or slung at a slant: [{"a", "b":
## the first and last columns it covers, each with the row of its end}].
static func bridges(trees: Array, floors: PackedInt32Array) -> Array:
	var out := []
	for k in range(trees.size() - 1):
		var taken := {}  # column of the world -> the rows of the two trees' wood in it
		for tree: Dictionary in [trees[k], trees[k + 1]]:
			for place in stands(tree):
				var column: int = tree["column"] + place.x
				taken[column] = taken.get(column, []) + [floors[tree["column"]] - place.y]
		var found := []
		for left in _tips(trees[k], 1, floors):
			for right in _tips(trees[k + 1], -1, floors):
				var gap := right.x - left.x - 1
				var fall := absi(right.y - left.y)
				if gap >= 1 and gap <= MAX_BRIDGE and fall <= mini(4, maxi(1, gap / 2)):
					var bridge := {"a": Vector2i(left.x + 1, left.y), "b": Vector2i(right.x - 1, right.y)}
					if _hangs_clear(bridge, taken, floors):
						found.append(bridge)
		# the flattest first, and kept well apart so that there is open air between them
		found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			var fall_x := absi(x["b"].y - x["a"].y)
			var fall_y := absi(y["b"].y - y["a"].y)
			return fall_x < fall_y if fall_x != fall_y else x["a"].y > y["a"].y)
		var kept := []
		for bridge: Dictionary in found:
			if kept.size() < MOST_BRIDGES and kept.all(func(other: Dictionary) -> bool:
					return absi(other["a"].y - bridge["a"].y) >= 9):
				kept.append(bridge)
		out.append_array(kept)
	return out


## How far a rope bridge's deck hangs under the straight line between its ends, in pixels, `t` of
## the way along.
static func sag(length: float, t: float) -> float:
	return minf(SAG_MOST, 6.0 + length * 0.03) * 4.0 * t * (1.0 - t)


## The cells of a bridge, as the map of the ways has them: down the curve of its deck.
static func bridge_cells(bridge: Dictionary) -> Array[Vector2i]:
	var a: Vector2i = bridge["a"]
	var b: Vector2i = bridge["b"]
	var out: Array[Vector2i] = []
	var length := Vector2((b.x - a.x + 1) * TILE, (b.y - a.y) * TILE).length()
	for column in range(a.x, b.x + 1):
		var t := (column - a.x + 0.5) / (b.x - a.x + 1.0)
		out.append(Vector2i(column, roundi(lerpf(a.y, b.y, t) + (sag(length, t) + 2.0) / TILE)))
	return out


## Whether no wood or ground lies within standing room over or under any of a bridge.
static func _hangs_clear(bridge: Dictionary, taken: Dictionary,
	floors: PackedInt32Array) -> bool:
	return bridge_cells(bridge).all(func(cell: Vector2i) -> bool:
		return floors[cell.x] - cell.y >= 4 and taken.get(cell.x, []).all(func(row: int) -> bool:
			return row == cell.y or absi(row - cell.y) > 3))


## Middle of the canopy crown deck, from the foot of the trunk: where treetop pages lie.
static func perch(tree_size: int) -> Vector2:
	return Vector2(0.0, -float(tree_size * STEP_ROWS * TILE))


func _ready() -> void:
	# Behind the ground rock (-11) so the flared root base blends cleanly into the soil.
	z_index = -12
	_build_trunk()
	_build_platforms_and_art()


func _variant(offset := 0) -> int:
	return absi(roundi(position.x / TILE) + offset) % 2


func _build_trunk() -> void:
	var base_tex: Texture2D = TRUNK_BASES[_variant(0)]
	var base := Sprite2D.new()
	base.texture = base_tex
	base.flip_h = mirror
	base.position = Vector2(0.0, -base_tex.get_height() * 0.5 + SINK)
	add_child(base)
	if drop > 0.0:
		var strip := Sprite2D.new()
		strip.texture = base_tex
		strip.region_enabled = true
		strip.region_rect = Rect2(0.0, base_tex.get_height() - 6.0, base_tex.get_width(), 6.0)
		strip.flip_h = mirror
		strip.scale = Vector2(1.0, drop / 6.0)
		strip.position = Vector2(0.0, SINK + drop * 0.5)
		add_child(strip)
	# Stack seamless mid-trunk segments from the root base up to the crown (trim top if partial).
	var total_h := float(size * STEP_ROWS * TILE)
	var covered := float(base_tex.get_height()) - SINK
	var seg_idx := 1
	while covered < total_h:
		var remaining := total_h - covered
		var mid_tex: Texture2D = TRUNK_MIDS[_variant(seg_idx)]
		var draw_h := minf(float(SEG_H), remaining)
		var mid := Sprite2D.new()
		mid.texture = mid_tex
		if draw_h < float(SEG_H):
			mid.region_enabled = true
			mid.region_rect = Rect2(0.0, float(SEG_H) - draw_h, float(mid_tex.get_width()), draw_h)
		# Keep consistent facing across stacked segments so trunk edges align seamlessly.
		mid.flip_h = mirror
		mid.position = Vector2(0.0, -covered - draw_h * 0.5)
		add_child(mid)
		covered += draw_h
		seg_idx += 1


func _build_platforms_and_art() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	body.add_to_group("canopy")
	for bough: Dictionary in boughs:
		var side := int(bough["side"])
		var kind: Dictionary = BOUGHS[bough["shape"]]
		var lift: Array = kind["lift"]
		var start := float(BOUGH_START * TILE) - TILE * 0.5
		var deck := -float(int(bough["rows"]) * TILE)
		var picture: Texture2D = kind["picture"]
		var sprite := Sprite2D.new()
		sprite.texture = picture
		sprite.centered = false
		sprite.flip_h = side < 0
		var left := start - BOUGH_ART_ROOT
		if side < 0:
			left = -left - picture.get_width()
		sprite.position = Vector2(left, deck - BOUGH_ART_PAD - maxi(0, lift.max()))
		sprite.z_index = -1  # behind the trunk, so the limb grows out of its side
		add_child(sprite)
		for i in lift.size() - 1:
			var line := SegmentShape2D.new()
			var near := Vector2(side * (start + i * TILE), deck - float(lift[i]))
			var far := Vector2(side * (start + (i + 1) * TILE), deck - float(lift[i + 1]))
			# (left to right whichever side it is on: a one-way segment lets through from below)
			line.a = near if side > 0 else far
			line.b = far if side > 0 else near
			_add_plank(body, line, Vector2.ZERO)
	var crown_y := -float(size * STEP_ROWS * TILE)
	var crown_tex: Texture2D = CROWNS[_variant(size)]
	var crown := Sprite2D.new()
	crown.texture = crown_tex
	crown.flip_h = mirror
	crown.position = Vector2(0.0, crown_y - CROWN_DECK_Y + crown_tex.get_height() * 0.5)
	add_child(crown)
	var rect := RectangleShape2D.new()
	rect.size = Vector2(CROWN_HALF * 2 * TILE, 10.0)
	_add_plank(body, rect, Vector2(-TILE * 0.5, crown_y + 5.0))
	add_child(body)
	for hung: Dictionary in vines:
		var vine := RopeLadder.new()
		vine.texture = VINE
		vine.sway = true
		vine.overhang = 0.0  # it starts at the wood it hangs from
		vine.modulate = Color(0.82, 1.0, 0.72)
		vine.height = float(hung["top"]) - float(hung["bottom"])
		vine.position = Vector2(int(hung["col"]) * TILE, -float(hung["bottom"]))
		add_child(vine)
		vine.z_index = 12  # the tree is behind the ground, but what is climbed stays in sight


func _add_plank(body: StaticBody2D, form: Shape2D, at: Vector2) -> void:
	var plank := CollisionShape2D.new()
	plank.shape = form
	plank.position = at
	plank.one_way_collision = true
	plank.one_way_collision_margin = 6.0
	body.add_child(plank)
