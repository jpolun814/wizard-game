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
## What is measured is what the hand draws (`BrainShapes.drawn`), turned each way it turns it
## (`BrainShapes.ways`): the leftward one's figures are under "leftward" in its row, and an aimed
## shape's for each way (degrees, below 0 is up) under "aims".
##
## A new spell or a changed gesture can take over another spell's dragged shape, so run it after
## either one and keep the whole table. For every spell and
## every way that takes about half an hour with `hands=0` (a flick two minutes and a half, the rest
## under one), and an attack up to nine times as long with the usual eight wandering hands
## (docs/handoff/03_gestures_and_spell_design.md lists those measured with them so far, #285).
##
## Run from the project folder:
##     godot --headless --path . -s ai_tools/measure_drift.gd [-- out=data/ai/stroke_drift.json]
## `only=Push,Eagle` measures those alone and keeps the other rows as they are; `sides` leaves out the
## ways between right and left (the hand then goes by the nearer side); `angles` only finds again the
## ways an aimed shape is not read at all.
## The "Could not resolve" script errors it prints first are expected: -s has no autoloads yet.
## It prints one line a spell and writes the table as JSON for the brains to read.

const GROUND_Y := 0.0
const STEP := 4.0       # how finely the slide is searched, in px
## No spell needs to survive more than this; a stroke that does is marked with it.
const LIMIT := 480.0
## How far to each side of a way it is also drawn, for finding the ways a shape is not read. A way can
## lie right on a reading's edge (20 degrees off upright is a wall's), where the reading falls either
## way with the rounding of the pen's points, and so with where in the world they are.
const ON_THE_EDGE := 0.1  # degrees
const DIRECTIONS := {"right": Vector2(1, 0), "left": Vector2(-1, 0), "up": Vector2(0, -1), "down": Vector2(0, 1)}

var _caster: Caster
var _cast := ""
# how many wandering hands an attack is drawn by as well as a perfect one: all must be read (#115)
var _hands := 8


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
	var out_path := BrainStrokes.DRIFT_FILE
	var names: Array = SpellData.spells.keys()
	var table := {}
	var every_way := true
	var angles_alone := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out_path = arg.substr(4)
		elif arg.begins_with("only="):
			names = Array(arg.substr(5).split(","))
			table = BrainStrokes.drift_table().duplicate(true)
		elif arg.begins_with("hands="):
			_hands = int(arg.substr(6))
		elif arg == "sides":
			every_way = false
		elif arg == "angles":
			angles_alone = true
	for spell_name: String in names:
		var began := Time.get_ticks_msec()
		if angles_alone:
			_note_misread(spell_name, table[spell_name])
		else:
			table[spell_name] = _row(spell_name, every_way)
		print("%-16s took %.1f s" % [spell_name, (Time.get_ticks_msec() - began) / 1000.0])
	var sorted := {}
	var all := table.keys()
	all.sort()
	for spell_name: String in all:
		sorted[spell_name] = table[spell_name]
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(sorted, "\t", false))
	print("wrote ", out_path)
	quit(0)
	return true


## These strokes as drawn by hands that wander as the usual AI wizard's does (see
## BrainLevel), each hand with its own seed, the same at every run.
func _wandering(strokes: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var wander := BrainShapes.wander_of(BrainLevel.skill_of(BrainLevel.DEFAULT),
		BrainLevel.clumsy_of(BrainLevel.DEFAULT))
	for stroke in strokes:
		for hand in _hands:
			var rng := RandomNumberGenerator.new()
			rng.seed = hand + 1
			out.append(BrainShapes.wandered(stroke, wander, rng))
	return out


## A spell's row: its size, and what its stroke stands drawn to the right (and to the left, where the
## hand turns it), and with `every_way` what it stands pointed each other way it can be.
func _row(spell_name: String, every_way: bool) -> Dictionary:
	var s: Spell = SpellData.spells[spell_name]
	var row := {"size": GestureTemplates.bounds(BrainShapes.drawn(s)).size.length()}
	var aims := {}
	for way: float in BrainShapes.ways(s):
		if not every_way and not is_zero_approx(sin(way)):
			continue
		var strokes := _as_drawn(s, way)
		if strokes.any(func(stroke: PackedVector2Array) -> bool:
				return not _reads(spell_name, s, stroke, Vector2.ZERO)):
			if not is_zero_approx(way):
				continue  # (a way it cannot be aimed: see _note_misread)
			# the picture itself is not read here (it needs a world: a ceiling, water); no figure for it
			row["clean"] = false
			print("%-16s  (not read without a world)" % spell_name)
			return row
		if not s.strikes.is_empty():  # (drawn in a fight, by a hand that wanders: see BrainHand.handed)
			strokes.append_array(_wandering(strokes))
		var stands := _allowances(spell_name, s, strokes)
		print("%-16s%s  (at %.0f)" % [spell_name, _shown(stands), rad_to_deg(way)])
		if is_zero_approx(way):
			row.merge(stands)
		elif is_zero_approx(sin(way)):
			row["leftward"] = stands
		aims["%.0f" % rad_to_deg(way)] = stands
	if aims.size() > 2:
		row["aims"] = aims
	_note_misread(spell_name, row)
	return row


## The ways an aimed spell's stroke is taken for something else even over a still view, or for
## nothing, as [from, to] in degrees: found by drawing it every way, and to each side of it (see BrainStrokes.read_at).
func _note_misread(spell_name: String, row: Dictionary) -> void:
	var s: Spell = SpellData.spells[spell_name]
	row.erase("misread")
	if BrainShapes.ways(s).size() <= 2:
		return
	var spans: Array = []
	for angle in range(-180, 180, BrainStrokes.READ_EVERY):
		if [angle - ON_THE_EDGE, angle + ON_THE_EDGE].all(func(way: float) -> bool:
				return _reads(spell_name, s, _densify(BrainShapes.drawn(s, deg_to_rad(way))),
					Vector2.ZERO)):
			continue
		if not spans.is_empty() and spans[-1][1] == angle - BrainStrokes.READ_EVERY:
			spans[-1][1] = angle
		else:
			spans.append([angle, angle])
	if not spans.is_empty():
		row["misread"] = spans
		for aim: String in row.get("aims", {}).keys():  # (no figure for a way it is never aimed)
			if spans.any(func(span: Array) -> bool: return float(aim) >= span[0] and float(aim) <= span[1]):
				row["aims"].erase(aim)
		print("%-16s  misread at %s" % [spell_name, spans])


## The strokes the hand draws for a spell aimed this way, and both ways round where it mirrors one
## that is put down or read either way round (see BrainHand).
func _as_drawn(s: Spell, way: float) -> Array[PackedVector2Array]:
	var strokes: Array[PackedVector2Array] = [_densify(BrainShapes.drawn(s, way))]
	if (s.drawn.get("mirror", false)
			or s.gesture in GestureLibrary.TILTED and BrainShapes.ways(s).size() == 1):
		strokes.append(BrainStrokes.facing_flipped(strokes[0], -1.0))
	return strokes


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
	if s.targeting == "raised":  # (drawn about a point on the ground: see BrainShapes.raised)
		offset = Vector2(0, GROUND_Y)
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
	_draw_as_the_pen_does(s.buttons, world)
	return _cast == spell_name


## The stroke reaches the game as a pen's and a mouse's do (`Pen`, `Caster.read`): a record of the
## buttons and the cursor's way, then one with them let go. Points lying too close are dropped on
## that way, which tips a stroke a little, so it is not handed to the recognizer whole.
func _draw_as_the_pen_does(buttons: int, world: PackedVector2Array) -> void:
	var drawing := InputRecord.new()
	drawing.buttons = buttons
	drawing.cursor = world
	_caster.read(drawing)
	_caster.read(InputRecord.new())


func _densify(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var steps := maxi(1, int(points[i].distance_to(points[i + 1]) / 2.0))
		for k in steps:
			out.append(points[i].lerp(points[i + 1], float(k) / steps))
	out.append(points[points.size() - 1])
	return out
