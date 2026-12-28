class_name BrainReads
extends RefCounted

## How often an AI wizard's hand draws a spell so that the game reads it (#439): the table
## data/ai/stroke_read.json, which tools/measure_read.gd works out ahead by drawing every spell's
## stroke with wandering hands and reading each through the game's own `Caster`. A match only looks
## it up. What the table was made from is marked in it (`mark`), so that a changed gesture,
## example, hand or level makes the file stale and a test says so.
##
## A spell's row holds, for each way its stroke is drawn (in degrees, below 0 is up), how many of
## `HANDS` hands were read as it: first drawn with care (no wander), then, for one that strikes,
## with the wander of each level. The hands go by size too: $Q takes no account of how big a
## stroke is, so a longer one wanders as a smaller wander would on the measured one.

const FILE := "res://data/ai/stroke_read.json"
# how many wandering hands each figure is counted from (a computing budget for the tool)
const HANDS := 48
# the middle of the picture a stroke is drawn in, well above the ground
const PLACE := Vector2(0.0, -260.0)
const GROUND_Y := 0.0
## How far to each side of a way it is drawn with care: one lying right on a reading's edge falls
## either way with where the wizard stands, so it counts as not read.
const ON_THE_EDGE := 0.1  # degrees

static var _table := {}
static var _angles := {}  # spell -> the ways its row was counted at, in order


static func table() -> Dictionary:
	if _table.is_empty():
		var file := FileAccess.open(FILE, FileAccess.READ)
		var parsed = JSON.parse_string(file.get_as_text()) if file != null else null
		_table = parsed if parsed is Dictionary else {"wander": [], "spells": {}}
	return _table


## The wander of each level's hand, the steadiest first.
static func wanders() -> Array[float]:
	var out: Array[float] = []
	for level in range(BrainLevel.LEVELS, 0, -1):
		out.append(BrainShapes.wander_of(BrainLevel.skill_of(level), BrainLevel.clumsy_of(level)))
	return out


## Whether a spell's stroke is pointed any of many ways, so that its row is one round a circle.
static func aimed(spell: Spell) -> bool:
	return BrainShapes.ways(spell).size() > 2


## Whether the hand draws it one way round or the other by the side it faces, and no way between.
static func two_sided(spell: Spell) -> bool:
	return (not aimed(spell) and (BrainShapes.ways(spell).size() == 2
		or spell.drawn.get("mirror", false)
		or (spell.gesture == "swell" and spell.targeting != "pointed")))


## The stroke the hand means to draw for a spell this way (an angle; a side for one that only has
## sides), where the tool and the test draw it.
static func meant(spell: Spell, way: float) -> PackedVector2Array:
	var shape := BrainShapes.drawn(spell, way)
	if two_sided(spell) and cos(way) < 0.0 and BrainShapes.ways(spell).size() == 1:
		shape = BrainStrokes.facing_flipped(shape, -1.0)
	var at := Vector2(0.0, GROUND_Y) if spell.targeting == "raised" else PLACE
	return BrainShapes.put(BrainStrokes.densify(shape), at)


## The strokes a figure is counted from: with care (`wander` below 0) the one meant, else one for
## each hand, each with its own dice, the same at every run.
static func strokes(spell: Spell, way: float, wander: float,
	hands := HANDS) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if wander < 0.0:
		if not aimed(spell):
			out.append(meant(spell, way))
			return out
		for hair: float in [-ON_THE_EDGE, ON_THE_EDGE]:
			out.append(meant(spell, way + deg_to_rad(hair)))
		return out
	var clean := meant(spell, way)
	for hand in hands:
		var dice := RandomNumberGenerator.new()
		dice.seed = hand + 1
		out.append(BrainShapes.wandered(clean, wander, dice))
	return out


## The length of a stroke: what its wander is measured against.
static func size_of(stroke: PackedVector2Array) -> float:
	return StrokeMeasure.length(stroke)


## The share of hands read as the spell, drawing it `way` (an angle), this long, with this wander
## (below 0: with care). 1 for a spell the table does not have.
static func share(spell_name: String, way: float, size: float, wander: float) -> float:
	var row: Dictionary = table()["spells"].get(spell_name, {})
	if row.is_empty():
		return 1.0
	var ways: Dictionary = row["ways"]
	if ways.size() <= 2:
		return _column(ways.get("180" if ways.size() == 2 and cos(way) < 0.0 else "0"), row, size,
			wander)
	var degrees := fposmod(rad_to_deg(way), 360.0)
	var angles := _angles_of(spell_name, ways)
	var next := angles.bsearch(degrees)
	var low := angles[posmod(next - 1, angles.size())]
	var high := angles[next % angles.size()]
	var span := fposmod(high - low, 360.0)
	var part := 0.0 if span <= 0.0 else fposmod(degrees - low, 360.0) / span
	return lerpf(_column(ways["%d" % roundi(low)], row, size, wander),
		_column(ways["%d" % roundi(high)], row, size, wander), part)


## The ways a row was counted at, in order, put together the first time they are asked for.
static func _angles_of(spell_name: String, ways: Dictionary) -> PackedFloat32Array:
	if not _angles.has(spell_name):
		var angles := PackedFloat32Array()
		for key: String in ways:
			angles.append(float(key))
		angles.sort()
		_angles[spell_name] = angles
	return _angles[spell_name]


## The figure of one way of a row, between the wanders it was counted with.
static func _column(counts: Array, row: Dictionary, size: float, wander: float) -> float:
	var hands: float = table()["hands"]
	if wander < 0.0 or counts.size() == 1:
		return float(counts[0]) / hands
	var like := wander * float(row["size"]) / maxf(size, 1.0)
	var at: Array = table()["wander"]
	var last := 0.0
	for k in at.size():
		if like <= float(at[k]):
			var part := (like - last) / maxf(float(at[k]) - last, 0.001)
			return lerpf(float(counts[k]), float(counts[k + 1]), part) / hands
		last = float(at[k])
	return float(counts[at.size()]) / hands


## A mark of everything the figures come from: the examples the reader compares with (the baked
## file), what a hand draws for each spell and how it wanders, the levels, and the reader's own
## limits. Of a drawn stroke only its length, its box and its farthest point are kept, to the whole
## px, so that two machines' arithmetic gives the same mark.
static func mark() -> int:
	var made_from: Array = [FileAccess.get_sha256(GestureLibrary.BAKED), HANDS,
		ON_THE_EDGE, Caster.TOLERANCE, Caster.MIN_POINT_SPACING, StrokeReader.UPRIGHT_DEG,
		StrokeReader.CORNER_SHARE, StrokeReader.V_UPRIGHT]
	for wander in wanders():
		made_from.append(snappedf(wander, 0.001))
	var names := SpellData.spells.keys()
	names.sort()
	for spell_name: String in names:
		var spell: Spell = SpellData.spells[spell_name]
		made_from.append([spell_name, spell.buttons, spell.gesture, spell.strikes.is_empty(),
			aimed(spell), two_sided(spell)])
		for way: float in [0.0, 1.0, PI]:
			for stroke in [meant(spell, way), strokes(spell, way, 10.0, 1)[0]]:
				var box := GestureTemplates.bounds(stroke)
				var far := StrokeMeasure.far_way(stroke)
				made_from.append([roundi(size_of(stroke)), roundi(box.size.x), roundi(box.size.y),
					roundi(far.x), roundi(far.y)])
	return hash(var_to_bytes(made_from))
