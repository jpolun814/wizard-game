extends SceneTree

## Works out how often a hand's stroke is read as the spell it means, for every spell, and writes
## data/ai/stroke_read.json (see `BrainReads`). Run it after changing a gesture, a drawing in
## data/gestures, the recognizer, how a brain's hand draws or wanders, a level's figures or a
## spell's drawn shape; tests/unit/test_brain_reads.gd fails until it is:
##     godot --headless --path . -s tools/measure_read.gd [-- casters=4]
## The same code gives the same file, byte for byte. It takes a long while on a few cores.
## (The "Could not resolve" errors it may print first are expected: -s has no autoloads yet.)
##
## Every stroke goes to the reader as the pen gives it, through `Caster.read`, so what is counted
## is what the game would cast. Casters with a `read_lag` read on workers; `casters=` is how many
## at once.
##
## A shape pointed many ways is counted every `COARSE` degrees, and halfway between two ways that
## differ by more than `APART` of the hands, down to `FINE` degrees (adaptive sampling).

const COARSE := 8.0
const FINE := 2.0
const APART := 0.125

var _casters: Array[Caster] = []
var _got: Array[String] = []


func _process(_delta: float) -> bool:
	var names: Array = SpellData.spells.keys()
	var count := 4
	var rows := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("casters="):
			count = maxi(int(arg.substr(8)), 1)
	for k in count:
		_add_caster(k)
	names.sort()
	for spell_name: String in names:
		var began := Time.get_ticks_msec()
		rows[spell_name] = _row(SpellData.spells[spell_name])
		print("%-18s %4d ways %.1f s" % [spell_name, rows[spell_name]["ways"].size(),
			(Time.get_ticks_msec() - began) / 1000.0])
	_write(rows)
	quit(0)
	return true


func _add_caster(k: int) -> void:
	var caster := Caster.new()
	root.add_child(caster)
	caster.set_process(false)
	caster.read_lag = 1
	caster.ground_check = func(p: Vector2) -> bool:
		return p.y >= BrainReads.GROUND_Y - 16.0 and p.y <= BrainReads.GROUND_Y + 32.0
	caster.anchor = Vector2(-400.0, -40.0)
	_got.append("")
	caster.cast_resolved.connect(
		func(spell: String, _t: String, _o: Vector2, _a: float, _i: Dictionary) -> void:
			_got[k] = spell)
	_casters.append(caster)


## Which of these strokes are read as the spell, as a count of them.
func _count(spell_name: String, strokes: Array[PackedVector2Array]) -> int:
	var buttons: int = SpellData.spells[spell_name].buttons
	var read := 0
	for from in range(0, strokes.size(), _casters.size()):
		var batch := mini(_casters.size(), strokes.size() - from)
		for k in batch:
			_got[k] = ""
			var drawing := InputRecord.new()
			drawing.buttons = buttons
			drawing.cursor = strokes[from + k]
			_casters[k].read(drawing)
			_casters[k].read(InputRecord.new())  # (let go: the read is begun on a worker)
		for k in batch:
			_casters[k].read(InputRecord.new())  # (and taken)
			read += int(_got[k] == spell_name)
	return read


## The counts of one way: with care, then each level's wander for a spell that strikes.
func _way(spell: Spell, degrees: float) -> Array:
	var way := deg_to_rad(degrees)
	var care := BrainReads.strokes(spell, way, -1.0)
	var read := _count(spell.spell_name, care)
	var out: Array = [BrainReads.HANDS if read == care.size() else 0]
	if spell.strikes.is_empty():
		return out  # (it is only ever drawn with care)
	for wander in BrainReads.wanders():
		out.append(_count(spell.spell_name, BrainReads.strokes(spell, way, wander)))
	return out


func _row(spell: Spell) -> Dictionary:
	var ways := {}
	var row := {"size": snappedf(BrainReads.size_of(BrainReads.meant(spell, 0.0)), 0.1), "ways": ways}
	if not BrainReads.aimed(spell):
		ways["0"] = _way(spell, 0.0)
		if BrainReads.two_sided(spell):
			ways["180"] = _way(spell, 180.0)
		return row
	var degrees := 0.0
	while degrees < 360.0:
		ways[_key(degrees)] = _way(spell, degrees)
		degrees += COARSE
	degrees = 0.0
	while degrees < 360.0:
		_fill(spell, ways, degrees, degrees + COARSE)
		degrees += COARSE
	return row


func _fill(spell: Spell, ways: Dictionary, from: float, to: float) -> void:
	if to - from <= FINE:
		return
	var apart := 0
	var low: Array = ways[_key(from)]
	var high: Array = ways[_key(to)]
	for k in low.size():
		apart = maxi(apart, absi(int(low[k]) - int(high[k])))
	if apart <= APART * BrainReads.HANDS:
		return
	var middle := (from + to) * 0.5
	ways[_key(middle)] = _way(spell, middle)
	_fill(spell, ways, from, middle)
	_fill(spell, ways, middle, to)


static func _key(degrees: float) -> String:
	return "%d" % roundi(fposmod(degrees, 360.0))


## One spell a line, so that a change to the file can be read.
func _write(rows: Dictionary) -> void:
	var names := rows.keys()
	names.sort()
	var lines := PackedStringArray()
	for spell_name: String in names:
		lines.append("\t\t%s: %s" % [JSON.stringify(spell_name), JSON.stringify(rows[spell_name])])
	var wander: Array = []
	for one in BrainReads.wanders():
		wander.append(snappedf(one, 0.001))
	var file := FileAccess.open(BrainReads.FILE, FileAccess.WRITE)
	var head := "\t\"mark\": %d,\n\t\"hands\": %d,\n\t\"wander\": %s,\n" % [BrainReads.mark(),
		BrainReads.HANDS, JSON.stringify(wander)]
	file.store_string("{\n" + head + "\t\"spells\": {\n" + ",\n".join(lines) + "\n\t}\n}\n")
	print("wrote ", BrainReads.FILE)
