extends Check

## Two casters that read two different strokes in the same frame each get their own: the stroke one made ready for the recognizer is never the other's. Once the last stroke
## was one static shared by every wizard in the game, so a server reading several people's strokes would have judged one against another's.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/two_casters_check.tscn

var _seen := {}  # caster -> [spell, accuracy]


func _ready() -> void:
	var left := _caster("left")
	var right := _caster("right")
	var fire: Spell = SpellData.SPELLS["Ignite"]
	var boulder: Spell = SpellData.SPELLS["Stonefall"]
	var a := BrainStrokes.offset(GestureTemplates.preview_points(fire.gesture), Vector2(100.0, 100.0), 1.0)
	var b := BrainStrokes.offset(GestureTemplates.preview_points(boulder.gesture), Vector2(900.0, 100.0), 1.0)
	# Each tick both casters are handed their records, one after the other, a stroke begun in the same frame by each and let go in the same frame.
	var count := maxi(a.size(), b.size())
	for k in count:
		left.read(_record(fire.buttons, a, k, count))
		right.read(_record(boulder.buttons, b, k, count))
	left.read(_record(0, a, count, count))
	right.read(_record(0, b, count, count))
	_verdict(_seen.has("left") and _seen["left"][0] == "Ignite", "one caster read its own stroke as %s" % [_seen.get("left", ["nothing"])[0]])
	_verdict(_seen.has("right") and _seen["right"][0] == "Stonefall", "and the other, drawn in the same frames, read its own as %s" % [_seen.get("right", ["nothing"])[0]])
	_verdict(_seen.has("left") and _seen["left"][1] > 0.8 and _seen.has("right") and _seen["right"][1] > 0.8, "each is judged against its own picture, not the other's stroke")
	# The made-ready stroke is held by each reader, not shared: asking one about a stroke leaves the other's as it was.
	var mine := left.reader.cloud_of(a)
	var theirs := right.reader.cloud_of(b)
	_verdict(left.reader.cloud_of(a) == mine and right.reader.cloud_of(b) == theirs and mine != theirs, "each reader keeps its own stroke made ready")
	_verdict(left.reader.likeness(a, fire.gesture) > 0.8 and right.reader.likeness(b, boulder.gesture) > 0.8, "and each judges it against its picture")
	print("%d failures" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


func _caster(who: String) -> Caster:
	var made := Caster.new()
	add_child(made)
	made.cast_resolved.connect(func(spell: String, _targeting: String, _origin: Vector2, _aim: float, info: Dictionary) -> void:
		_seen[who] = [spell, info.get("accuracy", 0.0)])
	return made


## The record of tick `k` of a stroke drawn `count` ticks long, one position a tick: a button held until the last, which is the tick it is let go.
func _record(buttons: int, points: PackedVector2Array, k: int, count: int) -> InputRecord:
	var rec := InputRecord.new()
	rec.buttons = buttons if k < count else 0
	if k < points.size():
		rec.cursor = PackedVector2Array([points[k]])
	return rec
