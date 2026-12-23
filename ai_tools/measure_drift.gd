extends SceneTree

## Measures how far each spell's stroke can be dragged before it stops being read as that spell.
##
## A stroke is recorded in the world, and the camera follows the wizard, so a person who walks, jumps or falls while drawing
## has their stroke smeared along the way they went, though their hand drew the shape cleanly on the
## screen. This draws every spell's picture at an even pace while the view slides a given distance
## (left, right, up or down), and finds the largest slide each spell survives. The answer is a
## distance in world pixels over the whole stroke: a walk of 300 px/s during a 0.8 s stroke is a
## slide of 240 px. The view does not always slide evenly: after a wizard stops it catches up fast at
## first and slower after, which bends a stroke more. Each distance must be survived both ways.
## A flick is measured drawn each way (`BrainStrokes.rows_by_side`): the leftward one's figures are
## under "leftward" in its row.
##
## A new spell or a changed gesture can take over another spell's dragged shape, so run it after
## either one and keep the whole table. It takes about fifteen minutes.
##
## Run from the project folder:
##     godot --headless --path . -s ai_tools/measure_drift.gd [-- out=data/ai/stroke_drift.json]
## The "Could not resolve" script errors it prints first are expected: -s has no autoloads yet.
## It prints one line a spell and writes the table as JSON for the brains to read.

const GROUND_Y := 0.0
const STEP := 4.0       # how finely the slide is searched, in px
## No spell needs to survive more than this; a stroke that does is marked with it.
const LIMIT := 480.0
const DIRECTIONS := {"right": Vector2(1, 0), "left": Vector2(-1, 0), "up": Vector2(0, -1), "down": Vector2(0, 1)}

var _caster: Caster
var _cast := ""


func _initialize() -> void:
	_caster = Caster.new()
	root.add_child(_caster)
	_caster.set_process(false)
	_caster.ground_check = func(p: Vector2) -> bool: return p.y >= GROUND_Y - 16.0 and p.y <= GROUND_Y + 32.0
	_caster.anchor = Vector2(-400, -40)
	_caster.cast_resolved.connect(
		func(spell: String, _t: String, _o: Vector2, _a: float, _i: Dictionary) -> void:
			_cast = spell)


func _process(_delta: float) -> bool:
	var out_path := "res://data/ai/stroke_drift.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out_path = arg.substr(4)
	var table := {}
	var names: Array = SpellData.spells.keys()
	names.sort()
	for spell_name: String in names:
		var s: Spell = SpellData.spells[spell_name]
		var ways := _as_drawn(s)
		var shape := ways[0]
		var row := {"size": GestureTemplates.bounds(shape).size.length()}
		if ways.any(func(way_round: PackedVector2Array) -> bool:
				return not _reads(spell_name, s, way_round, Vector2.ZERO)):
			# the picture itself is not read here (it needs a world: a ceiling, water); no figure for it
			row["clean"] = false
			table[spell_name] = row
			print("%-16s  (not read without a world)" % spell_name)
			continue
		row.merge(_allowances(spell_name, s, ways))
		table[spell_name] = row
		print("%-16s%s" % [spell_name, _shown(row)])
		if BrainStrokes.rows_by_side(s):
			row["leftward"] = _allowances(spell_name, s, [_flipped(shape)])
			print("%-16s%s  (leftward)" % [spell_name, _shown(row["leftward"])])
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(table, "\t", false))
	print("wrote ", out_path)
	quit(0)
	return true


## The strokes the hand draws for a spell: its shape at the size it draws it, and both ways round
## where it mirrors it to face a rival (see BrainHand).
func _as_drawn(s: Spell) -> Array[PackedVector2Array]:
	var ways: Array[PackedVector2Array] = [_densify(BrainStrokes.drawn_shape(s))]
	if s.drawn.get("mirror", false) or s.gesture in GestureLibrary.TILTED:
		ways.append(_flipped(ways[0]))
	return ways


func _flipped(shape: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in shape:
		out.append(Vector2(-point.x, point.y))
	return out


## The largest slide each way that every one of these strokes survives.
func _allowances(spell_name: String, s: Spell, ways: Array[PackedVector2Array]) -> Dictionary:
	var out := {}
	for dir_name: String in DIRECTIONS:
		var slide := 0.0
		var way: Vector2 = DIRECTIONS[dir_name]
		while slide + STEP <= LIMIT and ways.all(func(way_round: PackedVector2Array) -> bool:
				return _reads_dragged(spell_name, s, way_round, way * (slide + STEP))):
			slide += STEP
		out[dir_name] = slide
	return out


func _shown(row: Dictionary) -> String:
	var line := ""
	for dir_name: String in DIRECTIONS:
		line += "  %s %3.0f" % [dir_name, row[dir_name]]
	return line


## True when the stroke is still read after a slide this far, whether the view slid evenly or was
## catching up over the usual time of this spell's stroke.
func _reads_dragged(spell_name: String, s: Spell, shape: PackedVector2Array,
	slide: Vector2) -> bool:
	var seconds := BrainStrokes.usual_stroke(spell_name, BrainStrokes.untimed_stroke("median"))
	return (_reads(spell_name, s, shape, slide)
		and _reads(spell_name, s, shape, slide, seconds))


## True when the stroke, dragged this far in all by the time it ends, is still read as the spell. With
## `catching_up` seconds, the view slides as a camera catching up over that long does.
func _reads(spell_name: String, s: Spell, shape: PackedVector2Array, slide: Vector2,
	catching_up := 0.0) -> bool:
	var offset := Vector2(0, -260)
	if s.gesture == "stone_wall":
		offset = Vector2(0, GROUND_Y - shape[0].y - 4.0)
	var length := 0.0
	for i in range(1, shape.size()):
		length += shape[i].distance_to(shape[i - 1])
	var world := PackedVector2Array()
	var walked := 0.0
	for i in shape.size():
		if i > 0:
			walked += shape[i].distance_to(shape[i - 1])
		# the hand moves at an even pace, so the view has slid this share of the way
		var t := walked / maxf(length, 1.0)
		if catching_up > 0.0:
			var ticks := catching_up * 60.0
			var keeps := 1.0 - BrainStrokes.VIEW_SMOOTHING / 60.0  # the share of its lag the view keeps each tick
			t = (1.0 - pow(keeps, ticks * t)) / (1.0 - pow(keeps, ticks))
		world.append(shape[i] + offset + slide * t)
	_cast = ""
	_caster.cast_stroke(s.buttons, world)
	return _cast == spell_name


func _densify(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var steps := maxi(1, int(points[i].distance_to(points[i + 1]) / 2.0))
		for k in steps:
			out.append(points[i].lerp(points[i + 1], float(k) / steps))
	out.append(points[points.size() - 1])
	return out
