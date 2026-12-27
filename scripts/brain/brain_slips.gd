class_name BrainSlips
extends RefCounted

## How an AI wizard's hand slips, and what that does to a stroke it means to draw: its aiming error,
## and the chance that what it draws is read as the spell it means. A spell whose stroke is another
## one pointed some way (`misread` in data/ai/stroke_drift.json) is worth less the nearer it is
## aimed to such a way, as far as this hand's error reaches (#433). The error that is drawn and the
## error that is weighed are the same figures, from here and from `BrainShapes.wandered`.

# how many wandering hands a stroke's tilt is taken from (a computing budget)
const HANDS := 32

var brain: WizardBrain
# how far the wander tilts a stroke, worked out once for a shape, a way, a size and a wander. (One
# wizard's own: what is in it comes of the strokes it has weighed this match.)
var _tilts := {}


func _init(owner: WizardBrain) -> void:
	brain = owner


## The spread (the standard deviation, in radians) of the error in the way it points a stroke at a
## rival: none for what is put down where it is drawn, or only turned to a side.
func aim_spread(spell: Spell) -> float:
	var most := 0.0
	if spell.drawn.has("at") or spell.targeting in ["angled", "raised"]:
		return most
	if spell.targeting == "cone":
		most = 0.2
	elif spell.targeting == "pointed":
		most = 0.1 if spell.gesture == "arrow" else 0.0
	elif spell.gesture != "swell":  # a flick (a lob is aimed with more care)
		var does := spell.strikes_at(brain.wizard.ledger.level(spell.spell_name))
		most = 0.1 if float(does.get("fall", 0.0)) > 0.0 else 0.16
	return most * (1.0 - brain.skill) * brain.clumsy


## One such error, from its dice.
func aim_error(spell: Spell) -> float:
	var spread := aim_spread(spell)
	return brain.rng.randfn(0.0, spread) if spread > 0.0 else 0.0


## Whether there is any way the spell's stroke is taken for something else.
static func can_be_misread(spell_name: String) -> bool:
	return not _refused(spell_name).is_empty()


## The chance that a stroke meant as `meant` is read as the spell, drawn by this hand: aimed with an
## error of this `spread`, and wandering. 1 for a spell that is read whichever way it is pointed.
func chance_read(spell: Spell, meant: PackedVector2Array, spread: float) -> float:
	var refused := _refused(spell.spell_name)
	if refused.is_empty():
		return 1.0
	var way := _way_read(spell, meant).angle()
	var total := 0.0
	var tilts := _tilts_of(spell, meant, way)
	for tilt in tilts:
		var lost := 0.0
		for span: Array in refused:
			lost += _share_within(way + tilt, spread, span)
		total += 1.0 - minf(lost, 1.0)
	return total / tilts.size()


static func _refused(spell_name: String) -> Array:
	return BrainStrokes.drift_table().get(spell_name, {}).get("misread", [])


## The share of the ways about `way` (normally spread) that lie in a span of misread degrees. The
## table tries every `READ_EVERY` degrees, so an edge lies half a step outside what it found.
static func _share_within(way: float, spread: float, span: Array) -> float:
	var half := deg_to_rad((float(span[1]) - float(span[0]) + BrainStrokes.READ_EVERY) * 0.5)
	var off := angle_difference(deg_to_rad((float(span[0]) + float(span[1])) * 0.5), way)
	if spread <= 0.0:
		return 1.0 if absf(off) <= half else 0.0
	var scale := spread * sqrt(2.0)
	return 0.5 * (BrainPriors.erfc_of((off - half) / scale)
		- BrainPriors.erfc_of((off + half) / scale))


## The way the reader goes by for a stroke: toward its farthest point, and for a cone from its tip
## to the middle of its mouth (see `StrokeReader`).
static func _way_read(spell: Spell, stroke: PackedVector2Array) -> Vector2:
	if spell.targeting != "cone":
		return StrokeMeasure.far_way(stroke)
	var tip := stroke[maxi(StrokeMeasure.corner(stroke), 0)]
	return (stroke[0] + stroke[stroke.size() - 1]) * 0.5 - tip


## How far each of `HANDS` wandering hands turns the way of a stroke. (Their own dice, the same
## every time: weighing a stroke changes nothing about the one that is drawn.)
func _tilts_of(spell: Spell, meant: PackedVector2Array, way: float) -> PackedFloat32Array:
	var wander := BrainShapes.wander_of(brain.skill, brain.clumsy)
	var size := GestureTemplates.bounds(meant).size.length()
	var key := [spell.spell_name, roundi(rad_to_deg(way) / BrainStrokes.READ_EVERY), wander,
		roundi(size / 16.0)]
	if not _tilts.has(key):
		var dice := RandomNumberGenerator.new()
		dice.seed = 1
		var out := PackedFloat32Array()
		for _hand in HANDS:
			var drawn := BrainShapes.wandered(meant, wander, dice)
			out.append(angle_difference(way, _way_read(spell, drawn).angle()))
		_tilts[key] = out
	return _tilts[key]
