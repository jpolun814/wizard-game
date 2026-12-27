class_name BrainHand
extends RefCounted

## The hand of an AI wizard: the strokes it draws for a spell, how they are drawn (in time,
## wandering as a person's hand does, shaken by the screen)
## and the moment to draw them (it stands still first when the view would drag a stroke out of
## shape).

# seconds between the first button of a chord and the last (the middle half of 135 chords recorded)
const CHORD_GAP_MIN := 0.01
const CHORD_GAP_MAX := 0.05

const HOLD_STILL := 0.4   # seconds it stands still when a stroke would be dragged out of shape
# how finely it looks ahead for the moment a body in water is still enough (a computing budget)
const STILL_STEP := 0.05

var hold_still := 0.0  # seconds more it stands still, when a stroke would be dragged out of shape
# a stroke it stopped to draw: drawn as soon as it stands still enough (see draw_when_still)
var pending := {}
var drawing_way := Vector2.RIGHT  # the way the last stroke it began runs
var drawing := ""                 # the spell that stroke is for
var drawing_time := 0.0           # and the seconds it takes over it

var brain: WizardBrain
var wizard: Wizard
var slips: BrainSlips  # its aiming error, and what that does to a stroke


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body
	slips = BrainSlips.new(owner)


## Once a frame: the stillness it keeps for a stroke runs out, and a stroke waiting for it is drawn.
func tick(delta: float) -> void:
	hold_still -= delta
	draw_when_still()


## Seconds before a stroke the view would drag now could be drawn, if it stopped. Out of its depth
## it cannot stop: it goes on up from its last stroke, and sinks. The stroke keeps its shape only
## about the top of that, or on the bed; INF when neither comes within the moment it would wait, and
## stopping would be waiting for nothing.
func wait_for(spell_name: String, draw_time: float, way: Vector2) -> float:
	if wizard.swim_time <= 0.0 or wizard.is_on_floor():
		return WizardMotion.air_time(wizard) if brain.drag_gravity() > 0.0 else 0.0
	var speed := wizard.velocity.y
	# (as in the air, a moment longer by the time it takes to stop going up)
	var most := HOLD_STILL + maxf(-speed, 0.0) / Wizard.SWIM_GRAVITY
	var bed := brain.breath.bed()
	var seconds := 0.0
	while seconds < most:
		seconds += STILL_STEP
		var sunk := BrainBreath.sunk(speed, seconds)
		var landed := sunk.x >= bed
		var moving := Vector2.ZERO if landed else Vector2(0.0, sunk.y)
		var pull := 0.0 if landed or sunk.y >= Wizard.SINK_SPEED else Wizard.SWIM_GRAVITY
		if _keeps_shape(spell_name, draw_time, way, moving, pull):
			return seconds
	return INF


## The gesture for an attack, drawn where the spell should land: with the hand's error in the way it
## is pointed, or `steady`, the stroke it means to draw.
func attack_stroke(spell_name: String, steady := false) -> PackedVector2Array:
	var facing := signf(brain.sight.seen_feet(brain.foe()).x - wizard.global_position.x)
	return stroke_for(spell_name, facing if facing != 0.0 else 1.0, steady)


## Whether the stroke it means to draw for an attack would be read as it, the way it must be aimed,
## and would lie on its screen: no one draws off the edge of it.
func can_draw(spell_name: String, foe: Dictionary) -> bool:
	return not meant_attack(spell_name, foe).is_empty()


## The stroke it means to draw for an attack on a rival, where it can (see `can_draw`), else empty.
## How likely the stroke it then draws is to be read so is weighed with the blow (see `BrainSlips`).
func meant_attack(spell_name: String, foe: Dictionary) -> PackedVector2Array:
	var none := PackedVector2Array()
	var spell: Spell = SpellData.spells[spell_name]
	var seen := brain.sight.seen_center(foe["w"])
	var aimed := BrainAim.solve(brain, spell, seen)
	if not (aimed["holds"] and BrainStrokes.points_at(spell, aimed["from"], seen)):
		return none
	var eye := brain.opponent
	brain.opponent = foe["w"]
	var stroke := attack_stroke(spell_name, true)
	brain.opponent = eye
	for point in stroke:
		if not wizard.eyes.on_screen(point):
			return none
	if stroke.size() < 2 or not (spell.drawn.has("at")
			or BrainStrokes.read_at(spell_name, BrainShapes.way_of(spell, stroke))):
		return none
	return stroke


## The stroke of a spell, worked out from how it is aimed (`Spell.targeting`, `gesture`) and where
## its shape is drawn (`Spell.drawn`). `facing` is the way toward whoever it is meant for.
func stroke_for(spell_name: String, facing: float, steady := false) -> PackedVector2Array:
	var spell: Spell = SpellData.spells[spell_name]
	var how := spell.drawn
	var foe: Wizard = brain.foe()
	if how.has("at"):
		return _placed_stroke(spell, foe, facing)
	match spell.targeting:
		"cone":
			return breath_stroke(spell, brain.sight.seen_center(foe), steady)
		"angled":  # a circle round the rival and a line out of it, away from here
			return push_stroke(brain.sight.seen_center(foe), Vector2(facing, 0.0))
		"raised":  # begun in the ground a step toward them, and drawn up and a little toward them
			var x := wizard.global_position.x + facing * 70.0
			# (in the rock: a wall cannot start from a bough)
			var floor_y: float = ground_under(Vector2(x, wizard.global_position.y), 1)
			return BrainShapes.put(BrainShapes.raised(facing), Vector2(x, floor_y))
	return _drawn_stroke(spell, how, facing, steady)


## The stroke for a spell aimed by its picture: a wave, a shape pointed where the rival
## will be, or a flick.
func _drawn_stroke(spell: Spell, how: Dictionary, facing: float,
	steady: bool) -> PackedVector2Array:
	# a wave: it runs the way the stroke runs
	if spell.gesture == "swell" and spell.targeting != "pointed":
		return surf_stroke(facing)
	if spell.targeting == "pointed":  # a shape pointed at where they will be
		var does := spell.strikes_at(wizard.ledger.level(spell.spell_name))
		# (where no lead is written down, as far ahead as what it sends takes to get there)
		var seen := brain.sight.seen_center(brain.foe())
		var lead: float = how.get("lead", BrainAim.start(brain, spell, seen).distance_to(seen)
			/ maxf(float(does.get("speed", 0.0)), 1.0))
		var way: float = BrainAim.way(brain, spell, brain.predict(lead)).angle()
		if not steady:
			way += slips.aim_error(spell)
		return BrainAim.ending_beside(brain, spell, brain.predict(lead),
			BrainStrokes.pointed(spell, wizard.center(), way))
	return _flick(spell, facing, steady)


## A flick from the hand, pointed at where they will be when what it sends arrives (from where that
## starts: see `BrainAim`). One that carries the caster is drawn as long as
## it should carry, past them.
func _flick(spell: Spell, facing: float, steady: bool) -> PackedVector2Array:
	var start: Vector2 = wizard.center() + Vector2(facing * 12.0, -6.0)
	var seen := brain.sight.seen_center(brain.foe())
	var does := spell.strikes_at(wizard.ledger.level(spell.spell_name))
	var speed: float = does.get("speed", 0.0)
	var from := BrainAim.start(brain, spell, seen)
	var flight := from.distance_to(seen) / speed if speed > 0.0 else 0.0
	var mark := brain.predict(flight)
	var aim := BrainAim.way(brain, spell, mark).angle() + (0.0 if steady else slips.aim_error(spell))
	var carry := Motion.of_level(spell.spell_name, "carry",
		wizard.ledger.level(spell.spell_name))
	var long := minf(from.distance_to(seen) + 80.0,
		float(carry["most"])) if not carry.is_empty() else BrainShapes.FLICK
	return BrainAim.ending_beside(brain, spell, mark,
		BrainShapes.put(BrainShapes.flick(Vector2.from_angle(aim), long), start))


## A shape put down where its data says.
func _placed_stroke(spell: Spell, foe: Wizard, facing: float) -> PackedVector2Array:
	var how := spell.drawn
	var at: String = how["at"]
	var here := wizard.center()
	if foe == null:
		foe = wizard  # (with no one in mind, it is drawn by itself)
	var spot := here
	if at == "ground":
		spot = Vector2(here.x, wizard.global_position.y)
	elif at != "self":
		var seen := here if foe == wizard else brain.sight.seen_center(foe)
		var feet: Vector2 = wizard.global_position if foe == wizard else brain.sight.seen_feet(foe)
		var ahead := seen
		if how.has("lead") and foe != wizard:
			ahead = brain.predict(
				BrainStrokes.untimed_stroke() * float(how["lead"][0]) + float(how["lead"][1])
			)
		match at:
			"foe":
				spot = ahead
			"over":
				spot = Vector2(ahead.x, seen.y)
			"feet":
				spot = Vector2(ahead.x if how.has("lead") else feet.x, feet.y)
			"between":
				spot = Vector2(lerpf(wizard.global_position.x, feet.x, how["part"]), feet.y)
	spot += _off_spot(how, facing)
	if how.has("tall"):
		var wave := PackedVector2Array()
		for point in BrainShapes.drawn(spell):
			wave.append(spot + point)
		return wave
	var shape := _placed_shape(spell, facing)
	# it forms where the stroke ends: the end is put on the spot, or between them when it is being shot
	# at and wants it in the way
	if how.get("end", false):
		if not brain.picture.shots.is_empty() and foe != wizard:
			spot = here.lerp(brain.sight.seen_center(foe), 0.4)
		spot -= shape[shape.size() - 1] - BrainStrokes.box_center(shape)
	return BrainStrokes.offset(shape, spot, how["size"])


## How far off the spot it is meant for a shape is put down, to the side it faces.
func _off_spot(how: Dictionary, facing: float) -> Vector2:
	var off: Vector2 = how.get("off", Vector2.ZERO)
	return Vector2(off.x * (facing if how.get("flip", false) else 1.0), off.y)


## The picture of a spell that is put down, turned to the side it faces if it has one.
func _placed_shape(spell: Spell, facing: float) -> PackedVector2Array:
	var shape := GestureTemplates.preview_points(spell.gesture)
	return BrainStrokes.facing_flipped(shape, facing) if spell.drawn.get("mirror", false) else shape


## A Tide Surf drawn toward one side: the wave runs the way the stroke runs.
func surf_stroke(side: float) -> PackedVector2Array:
	var wave := GestureTemplates.preview_points("swell")
	var out := PackedVector2Array()
	for p in wave:
		out.append(Vector2(p.x * (side if side != 0.0 else 1.0), p.y))
	return BrainStrokes.offset(out, wizard.center() + Vector2(side * 70.0, -10.0), 1.0)


## A Fire Breath cone with its point at the wizard and its mouth toward you, a little off when it is
## unskilled.
## It draws the cone longer when you are farther off, so the fire reaches you.
func breath_stroke(spell: Spell, target: Vector2, steady := false) -> PackedVector2Array:
	var to := BrainAim.way(brain, spell, target)
	var size := clampf(to.length() / 150.0, 1.0, 1.4)
	var aim := to.angle() + (0.0 if steady else slips.aim_error(spell))
	return BrainAim.ending_beside(brain, spell, target, BrainShapes.put(BrainShapes.cone(aim, size),
		wizard.center() + Vector2.from_angle(aim) * 20.0))


## A Push: a circle round you, starting on its far side, then a line out of it pointing away from
## the wizard.
func push_stroke(around: Vector2, away: Vector2) -> PackedVector2Array:
	return BrainShapes.put(BrainShapes.push(away), around)


## Starts the wizard drawing a spell's gesture. The spell happens when the drawing is done, if
## nothing breaks it. `option` is what the hands chose, when it was they who chose it: they are told
## when the stroke for it is begun, which may be later than this (see draw_when_still).
func begin_cast(spell_name: String, stroke: PackedVector2Array, draw_time: float,
	sloppy := false, option := {}) -> bool:
	if stroke.size() < 2 or wizard.silenced() or wizard.rage_time > 0.0:
		return false
	for point in stroke:
		if not point.is_finite():
			push_warning("a stroke for %s with a point that is not a number (%s): not drawn" % [spell_name,
				point])
			return false
	# the chant box is open: a person closes it to draw, and the chant is lost
	if brain.chant.is_typing():
		brain.chant.close()
		return false
	# the screen would drag the stroke out of shape: it stands still first, as a person learns to,
	var way := BrainShapes.way_of(SpellData.spells[spell_name], stroke)
	if not drag_ok(spell_name, draw_time, way):
		_stop_to_draw({"spell": spell_name, "stroke": stroke, "time": draw_time, "sloppy": sloppy,
			"from": wizard.global_position, "option": option}, way)
		return false
	var data: Spell = SpellData.spells[spell_name]
	var mask: int = data.buttons
	# never quicker than people draw it (only the top two levels a little quicker)
	draw_time = maxf(draw_time, BrainStrokes.quickest_stroke(spell_name) * minf(brain.slow, 1.0))
	if mask & (mask - 1) != 0:
		# the buttons of a chord go down one after another, not in one instant
		draw_time += brain.rng.randf_range(CHORD_GAP_MIN, CHORD_GAP_MAX)
	if not wizard.pen.begin(handed(stroke) if sloppy else stroke, mask, draw_time, shake_at):
		return false
	drawing_way = way
	drawing = spell_name
	drawing_time = draw_time
	if not option.is_empty():
		brain.hands.begun(option)
	return true


## It stands, and draws the stroke once it has stopped (see draw_when_still); not at all when no
## stop would let it.
func _stop_to_draw(stroke_to_come: Dictionary, way: Vector2) -> void:
	var wait := wait_for(stroke_to_come["spell"], stroke_to_come["time"], way)
	if wait != INF:
		hold_still = HOLD_STILL + wait
		pending = stroke_to_come


## Whether a stroke drawn now, over this long, keeps its shape: the view follows the wizard, so
## whatever way the wizard is going the stroke is dragged,
## and each spell's shape stands only so much of it, not the same pointed one way as
## another (`way`; measured with the recognizer: data/ai/stroke_drift.json). A person learns
## which spells they can draw on the run; this is that knowledge.
func drag_ok(spell_name: String, draw_time: float, way: Vector2) -> bool:
	return _keeps_shape(spell_name, draw_time, way, wizard.velocity, brain.drag_gravity())


## The same for a body going at `velocity` under a pull of `gravity`.
func _keeps_shape(spell_name: String, draw_time: float, way: Vector2, velocity: Vector2,
	gravity: float) -> bool:
	var row := BrainStrokes.drift_row(spell_name, way)
	if not row.has("right"):
		return true  # a stroke that is read only in the world (a ceiling, water): not measured
	for slide in wizard.eyes.slide_path(draw_time, velocity, gravity):
		if not BrainStrokes.stands_slide(row, slide):
			return false
	return true


## A stroke it has stopped to draw is drawn once it is still enough, where it meant it to be (moved
## with it, if it slid on while stopping);
## if it has not come to a stop in time, the moment has passed.
func draw_when_still() -> void:
	if pending.is_empty():
		return
	if hold_still <= 0.0 or wizard.pen.active():
		pending = {}
		return
	if not drag_ok(pending["spell"], pending["time"],
		BrainShapes.way_of(SpellData.spells[pending["spell"]], pending["stroke"])):
		# it has stopped, and its view is still catching up: it goes on waiting
		if wizard.is_on_floor() and wizard.velocity.is_zero_approx():
			hold_still = HOLD_STILL
		return
	var shift: Vector2 = wizard.global_position - pending["from"]
	var stroke := PackedVector2Array()
	for point: Vector2 in pending["stroke"]:
		stroke.append(point + shift)
	var spell_name: String = pending["spell"]
	var draw_time: float = pending["time"]
	var sloppy: bool = pending["sloppy"]
	var option: Dictionary = pending["option"]
	pending = {}
	hold_still = minf(hold_still, HOLD_STILL)  # the wait for coming down is over
	begin_cast(spell_name, stroke, draw_time, sloppy, option)


## A hand is not a template: the stroke wanders a little, as a stroke drawn with a mouse does. The
## hastier the wizard (the less skilled), the
## more it wanders. It never botches a stroke on purpose (owner, 2026-11-09: no made-up mistakes); a
## stroke goes wrong only as a person's does,
## from the view moving under it or the ground shaking. Only in a fight: the strokes it
## draws to get on are drawn with care.
func handed(points: PackedVector2Array) -> PackedVector2Array:
	return BrainShapes.wandered(points, BrainShapes.wander_of(brain.skill, brain.clumsy), brain.rng)


## While its screen shakes (an earthquake, an eruption or an avalanche near it, a boulder landing, a
## thunderclap: whatever shakes a person's
## screen, see Eyes.shake), each position of the cursor is nudged by the shake as it is put down, as
## a person's stroke is nudged by the shaking view.
func shake_at(point: Vector2) -> Vector2:
	var px := wizard.eyes.shake_px() if wizard.eyes != null else 0.0
	if wizard.is_inside_tree() and Hemorrhage.on(wizard.get_tree(), wizard) != null:
		px = maxf(px, Hemorrhage.TREMOR)  # a bleeding hand shakes too
	if px < 0.5:
		return point
	return point + Vector2(brain.rng.randf_range(-1.0, 1.0), brain.rng.randf_range(-1.0, 1.0)) * px


## The stroke of a spell it casts for itself.
func tend_stroke(spell_name: String, to_player: Vector2) -> PackedVector2Array:
	var spell: Spell = SpellData.spells[spell_name]
	if spell.gesture == "flick":  # thrown straight ahead, to light the way
		var side: float = wizard.facing if wizard.facing != 0.0 else 1.0
		return BrainStrokes.line(wizard.center() + Vector2(side * 12.0, -6.0),
			wizard.center() + Vector2(side * (12.0 + BrainShapes.FLICK), -6.0))
	return stroke_for(spell_name, signf(to_player.x) if to_player.x != 0.0 else 1.0)


## The stroke that makes a way over a pit of water, along the width of it at its surface: a wave for
## Frost Bridge, a row of loops for Lily Pads.
func bridge_stroke(spell_name: String, span: Rect2) -> PackedVector2Array:
	var level := span.position.y
	var out := PackedVector2Array()
	if SpellData.spells[spell_name].gesture == "wave":
		# the spell's own picture, drawn as wide as what it is to cover (flattened to fit, it reads as a
		# straight line)
		var picture := GestureTemplates.preview_points("wave")
		var box := GestureTemplates.bounds(picture)
		var grown := span.size.x / box.size.x
		for point in picture:
			out.append(Vector2(span.position.x,
				level) + (point - Vector2(box.position.x, box.get_center().y)) * grown)
	else:
		var r := 30.0  # a ring (the pad), and then a level line across the water where they are to grow
		var steps := 24
		for i in steps + 1:
			var angle := -PI * 0.5 + TAU * i / steps
			# (the first of the line is taken for the ring)
			out.append(Vector2(span.position.x - 48.0 + r * cos(angle), level - 8.0 + r + r * sin(angle)))
		out.append(Vector2(span.end.x, level - 8.0))
	return BrainStrokes.densify(out)


## A stroke moved no farther than it must be to lie on the screen, as a person draws a little lower
## what they cannot draw as high as they meant to. One too big for the
## screen is left as it is.
func fitted(stroke: PackedVector2Array, edge := 10.0) -> PackedVector2Array:
	var box := GestureTemplates.bounds(stroke)
	var screen: Rect2 = wizard.eyes.rect().grow(-edge)
	var shift := Vector2.ZERO
	for axis: int in 2:
		if box.size[axis] > screen.size[axis]:
			return stroke
		if box.position[axis] < screen.position[axis]:
			shift[axis] = screen.position[axis] - box.position[axis]
		elif box.end[axis] > screen.end[axis]:
			shift[axis] = screen.end[axis] - box.end[axis]
	if shift == Vector2.ZERO:
		return stroke
	var out := PackedVector2Array()
	for point in stroke:
		out.append(point + shift)
	return out


## The stroke of a spell that strikes a point (a creature: it is not led, as a rival is). Drawn as
## it is for a rival, or it would be read as another spell or go another way. (Only a cone has an
## aiming error here; `steady` leaves it out.)
func strike_stroke(spell_name: String, point: Vector2, steady := false) -> PackedVector2Array:
	var spell: Spell = SpellData.spells[spell_name]
	var from: Vector2 = wizard.center()
	var side := 1.0 if point.x >= from.x else -1.0
	var how := spell.drawn
	if not how.has("at"):
		match spell.targeting:
			"cone":
				return breath_stroke(spell, point, steady)
			"pointed":
				return BrainAim.ending_beside(brain, spell, point,
					BrainStrokes.pointed(spell, from, BrainAim.way(brain, spell, point).angle()))
			"angled":
				return push_stroke(point, Vector2(side, 0.0))
		if spell.gesture == "swell":
			return surf_stroke(side)
		var start: Vector2 = from + Vector2(side * 12.0, -6.0)
		return BrainAim.ending_beside(brain, spell, point, BrainStrokes.line(start,
			start + BrainAim.way(brain, spell, point).normalized() * BrainShapes.FLICK))
	var spot := point
	match how["at"]:
		"self":  # it leaves the wizard, to the side it is drawn on
			spot = from
		"feet", "between", "ground":
			spot.y = ground_under(point)
	return fitted(BrainStrokes.offset(_placed_shape(spell, side), spot + _off_spot(how, side),
		how["size"]))


## The height of the ground or bough under a point: where a stroke drawn there lands (see
## `SpellTargets.drawn_ground`), as far as the screen shows it.
func ground_under(point: Vector2, stands := SpellTargets.STANDS) -> float:
	var hit := brain.ground.look_along(point - Vector2(0, SpellTargets.IN_WOOD),
		point + Vector2(0, 400), stands)
	return hit["position"].y if not hit.is_empty() else point.y
