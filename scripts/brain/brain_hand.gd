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

const DRAG_MARGIN := 0.7  # it keeps well inside what a shape stands
# the steepest a shape that must stay near level is tilted (the examples go this far)
const TILT_MOST := PI / 4.0
var hold_still := 0.0  # seconds more it stands still, when a stroke would be dragged out of shape
# a stroke it stopped to draw: drawn as soon as it stands still enough (see draw_when_still)
var pending := {}

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Once a frame: the stillness it keeps for a stroke runs out, and a stroke waiting for it is drawn.
func tick(delta: float) -> void:
	hold_still -= delta
	draw_when_still()


## It stands still for a moment, to draw a stroke the view would drag.
func stand_still() -> void:
	hold_still = HOLD_STILL


## The gesture for an attack, drawn where the spell should land.
func attack_stroke(spell_name: String) -> PackedVector2Array:
	var facing := signf(brain.sight.seen_feet(brain.foe()).x - wizard.global_position.x)
	return stroke_for(spell_name, facing if facing != 0.0 else 1.0)


## Whether the stroke for an attack would lie on its screen: no one draws off the edge of it. (The
## hand's dice are put back, so that asking changes nothing.)
func can_draw(spell_name: String, foe: Dictionary) -> bool:
	var spell: Spell = SpellData.spells[spell_name]
	if spell.targeting == "pointed" and spell.gesture in GestureLibrary.TILTED:
		var to: Vector2 = brain.sight.seen_center(foe["w"]) - wizard.center()
		if atan2(absf(to.y), absf(to.x)) > TILT_MOST:  # it cannot be pointed that steeply
			return false
	var dice := brain.rng.state
	var eye := brain.opponent
	brain.opponent = foe["w"]
	var stroke := attack_stroke(spell_name)
	brain.opponent = eye
	brain.rng.state = dice
	for point in stroke:
		if not wizard.eyes.on_screen(point):
			return false
	return stroke.size() > 1


## The stroke of a spell, worked out from how it is aimed (`Spell.targeting`, `gesture`) and where
## its shape is drawn (`Spell.drawn`). `facing` is the way toward whoever it is meant for.
func stroke_for(spell_name: String, facing: float) -> PackedVector2Array:
	var spell: Spell = SpellData.spells[spell_name]
	var how := spell.drawn
	var foe: Wizard = brain.foe()
	if how.has("at"):
		return _placed_stroke(spell, foe, facing)
	match spell.targeting:
		"cone":
			return breath_stroke(brain.sight.seen_center(foe))
		"angled":  # a circle round the rival and a line out of it, away from here
			return push_stroke(brain.sight.seen_center(foe), Vector2(facing, 0.0))
		"raised":  # begun in the ground a step toward them, and drawn up and a little toward them
			var x := wizard.global_position.x + facing * 70.0
			var floor_y: float = ground_under(Vector2(x, wizard.global_position.y))
			return BrainStrokes.line(Vector2(x, floor_y + 4.0), Vector2(x + facing * 20.0, floor_y - 90.0))
	return _drawn_stroke(spell, how, facing)


## The stroke for a spell aimed by its picture: a wave, a shape pointed where the rival
## will be, or a flick.
func _drawn_stroke(spell: Spell, how: Dictionary, facing: float) -> PackedVector2Array:
	if spell.gesture == "swell":  # a wave: it runs the way the stroke runs
		return surf_stroke(facing)
	if spell.targeting == "pointed":  # a shape pointed at where they will be
		var does := spell.strikes_at(wizard.ledger.level(spell.spell_name))
		# (where no lead is written down, as far ahead as what it sends takes to get there)
		var lead: float = how.get("lead", wizard.center().distance_to(
			brain.sight.seen_center(brain.foe())) / maxf(float(does.get("speed", 0.0)), 1.0))
		var way: float = (brain.predict(lead) - wizard.center()).angle()
		var shape := GestureTemplates.preview_points(spell.gesture)
		if spell.gesture == "arrow":
			way += brain.rng.randfn(0.0, 0.1 * (1.0 - brain.skill) * brain.clumsy)
		else:
			# it goes the way its farthest point is from its start (as a stroke is read), which is a
			# little off its own level
			var out := StrokeMeasure.far_way(shape)
			# (some read only so far off level: those are mirrored to the side, then tilted)
			if spell.gesture in GestureLibrary.TILTED:
				var side := 1.0 if cos(way) >= 0.0 else -1.0
				shape = facing_flipped(shape, side)
				out = StrokeMeasure.far_way(shape)
				way = out.angle() + clampf(angle_difference(out.angle(), way), -TILT_MOST, TILT_MOST)
			way -= out.angle()
		return BrainStrokes.offset(turned(shape, way), wizard.center(), how.get("size", 0.8))
	return _flick(spell, facing)


## A flick from the hand at where they will be when what it sends arrives, above them by as far as a
## lobbed thing falls on the way. One that carries the caster is drawn as long as
## it should carry, past them.
func _flick(spell: Spell, facing: float) -> PackedVector2Array:
	var start: Vector2 = wizard.center() + Vector2(facing * 12.0, -6.0)
	var seen := brain.sight.seen_center(brain.foe())
	var does := spell.strikes_at(wizard.ledger.level(spell.spell_name))
	var speed: float = does.get("speed", 0.0)
	var flight := start.distance_to(seen) / speed if speed > 0.0 else 0.0
	var target := brain.predict(flight)
	var fall: float = does.get("fall", 0.0)
	target.y -= 0.5 * fall * flight * flight
	var aim := (target - start).angle() + brain.rng.randfn(0.0,
		(0.1 if fall > 0.0 else 0.16) * (1.0 - brain.skill) * brain.clumsy)
	var carry := spell.effect_of("carry")
	var long := minf(start.distance_to(seen) + 80.0,
		float(carry["most"])) if not carry.is_empty() else 90.0
	return BrainStrokes.line(start, start + Vector2.from_angle(aim) * long)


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
	var off: Vector2 = how.get("off", Vector2.ZERO)
	spot += Vector2(off.x * (facing if how.get("flip", false) else 1.0), off.y)
	if how.has("tall"):  # a wave deep enough not to be read as a flick on the same buttons
		var wave := PackedVector2Array()
		for i in 61:
			wave.append(spot + Vector2(180.0 * i / 60.0 - 90.0,
				float(how["tall"]) * sin(TAU * 3.0 * i / 60.0)))
		return BrainStrokes.densify(wave)
	var shape := GestureTemplates.preview_points(spell.gesture)
	if how.get("mirror", false):
		shape = facing_flipped(shape, facing)
	# it forms where the stroke ends: the end is put on the spot, or between them when it is being shot
	# at and wants it in the way
	if how.get("end", false):
		if not brain.picture.shots.is_empty() and foe != wizard:
			spot = here.lerp(brain.sight.seen_center(foe), 0.4)
		spot -= shape[shape.size() - 1] - BrainStrokes.box_center(shape)
	return BrainStrokes.offset(shape, spot, how["size"])


## A stroke turned by an angle, about its own origin.
func turned(points: PackedVector2Array, angle: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p.rotated(angle))
	return out


## A Tide Surf drawn toward one side: the wave runs the way the stroke runs.
func surf_stroke(side: float) -> PackedVector2Array:
	var wave := GestureTemplates.preview_points("swell")
	var out := PackedVector2Array()
	for p in wave:
		out.append(Vector2(p.x * (side if side != 0.0 else 1.0), p.y))
	return BrainStrokes.offset(out, wizard.center() + Vector2(side * 70.0, -10.0), 1.0)


## A stroke drawn the other way round, for a foe on the left.
func facing_flipped(points: PackedVector2Array, side: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(p.x * (side if side != 0.0 else 1.0), p.y))
	return out


## A Fire Breath cone with its point at the wizard and its mouth toward you, a little off when it is
## unskilled.
## It draws the cone longer when you are farther off, so the fire reaches you.
func breath_stroke(target: Vector2) -> PackedVector2Array:
	var gap: float = wizard.center().distance_to(target)
	var size := clampf(gap / 150.0, 1.0, 1.4)
	var aim: float = (target - wizard.center()).angle() + brain.rng.randfn(0.0,
		0.2 * (1.0 - brain.skill) * brain.clumsy)
	var tip: Vector2 = wizard.center() + Vector2.from_angle(aim) * 20.0
	var out := PackedVector2Array()
	for p in GestureTemplates.preview_points("cone"):
		out.append(tip + p.rotated(aim) * size)
	return BrainStrokes.densify(out)


## A Push: a circle round you, starting on its far side, then a line out of it pointing away from
## the wizard.
func push_stroke(around: Vector2, away: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var start_angle := away.angle()
	for i in 33:
		pts.append(around + Vector2.from_angle(start_angle + TAU * i / 32.0) * 30.0)
	var exit := pts[pts.size() - 1]
	pts.append(exit + away * 90.0)
	return BrainStrokes.densify(pts)


## Starts the wizard drawing a spell's gesture. The spell happens when the drawing is done, if
## nothing breaks it.
func begin_cast(spell_name: String, stroke: PackedVector2Array, draw_time: float,
	sloppy := false) -> bool:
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
	if not drag_ok(spell_name, draw_time):
		stand_still()  # and draws it once it has stopped (see draw_when_still)
		pending = {"spell": spell_name, "stroke": stroke, "time": draw_time, "sloppy": sloppy,
			"from": wizard.global_position}
		return false
	var data: Spell = SpellData.spells[spell_name]
	var mask: int = data.buttons
	# never quicker than people draw it (only the top two levels a little quicker)
	draw_time = maxf(draw_time, BrainStrokes.quickest_stroke(spell_name) * minf(brain.slow, 1.0))
	if mask & (mask - 1) != 0:
		# the buttons of a chord go down one after another, not in one instant
		draw_time += brain.rng.randf_range(CHORD_GAP_MIN, CHORD_GAP_MAX)
	return wizard.pen.begin(handed(stroke) if sloppy else stroke, mask, draw_time, shake_at)


## Whether a stroke drawn now, over this long, keeps its shape: the view follows the wizard, so
## whatever way the wizard is going the stroke is dragged,
## and each spell's shape stands only so much of it (measured with the recognizer:
## data/ai/stroke_drift.json). A person learns
## which spells they can draw on the run; this is that knowledge.
func drag_ok(spell_name: String, draw_time: float) -> bool:
	var row: Dictionary = BrainStrokes.drift_table().get(spell_name, {})
	if not row.has("right"):
		return true  # a stroke that is read only in the world (a ceiling, water): not measured
	var slide := wizard.eyes.slide_over(draw_time, wizard.velocity, brain.drag_gravity())
	if slide.length() < 1.0:  # the screen is still: it moves by less than a pixel
		return true
	var allow_x: float = row["right"] if slide.x >= 0.0 else row["left"]
	var allow_y: float = row["down"] if slide.y >= 0.0 else row["up"]
	return absf(slide.x) <= allow_x * DRAG_MARGIN and absf(slide.y) <= allow_y * DRAG_MARGIN


## A stroke it has stopped to draw is drawn once it is still enough, where it meant it to be (moved
## with it, if it slid on while stopping);
## if it has not come to a stop in time, the moment has passed.
func draw_when_still() -> void:
	if pending.is_empty():
		return
	if hold_still <= 0.0 or wizard.pen.active():
		pending = {}
		return
	if not drag_ok(pending["spell"], pending["time"]):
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
	pending = {}
	begin_cast(spell_name, stroke, draw_time, sloppy)


## A hand is not a template: the stroke wanders a little, as a stroke drawn with a mouse does. The
## hastier the wizard (the less skilled), the
## more it wanders. It never botches a stroke on purpose (owner, 2026-11-09: no made-up mistakes); a
## stroke goes wrong only as a person's does,
## from the view moving under it or the ground shaking. Only in a fight: the strokes it
## draws to cross a gate or to get on are drawn with care.
func handed(points: PackedVector2Array) -> PackedVector2Array:
	var wander := lerpf(5.0, 2.0, brain.skill) * brain.clumsy
	var phase_a := brain.rng.randf() * TAU
	var phase_b := brain.rng.randf() * TAU
	var squash := Vector2.ONE
	var turn := 0.0
	var middle := Vector2.ZERO
	for p in points:
		middle += p
	middle /= maxf(float(points.size()), 1.0)
	var out := PackedVector2Array()
	for i in points.size():
		var k := float(i) / maxf(float(points.size() - 1), 1.0)
		var off := Vector2(sin(k * 7.0 + phase_a),
			cos(k * 5.0 + phase_b)) * wander + Vector2(brain.rng.randf_range(-1.0, 1.0),
			brain.rng.randf_range(-1.0, 1.0)) * 0.8
		var rel := (points[i] - middle) * squash
		out.append(middle + rel.rotated(turn) + off)
	return out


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
			wizard.center() + Vector2(side * 102.0, -6.0))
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


## The stroke of a spell that strikes a point.
func gate_stroke(spell_name: String, point: Vector2) -> PackedVector2Array:
	var spell: Spell = SpellData.spells[spell_name]
	var from: Vector2 = wizard.center()
	var side := signf(point.x - from.x)
	if spell.targeting == "cone":
		return breath_stroke(point)
	if not spell.drawn.has("at"):
		# the wind takes a cloud by its middle, which may lie off the point struck, down a slope
		if spell.clears.has("gas") and "wind" in spell.made_of:
			var mark := point
			var near := INF
			for node in brain.gates.gate_nodes():  # (untyped: it may be a freed object)
				if (is_instance_valid(node) and not node.is_queued_for_deletion()
						and node.global_position.distance_to(from) < near):
					near = node.global_position.distance_to(from)
					mark = node.global_position
			return BrainStrokes.line(from, from + (mark - from).normalized() * 90.0)
		var start: Vector2 = from + Vector2(side * 12.0, -6.0)
		return BrainStrokes.line(start, start + (point - start).normalized() * 90.0)
	var how := spell.drawn
	var spot := point
	if how["at"] in ["feet", "between", "ground"]:
		spot.y = ground_under(point)
	var off: Vector2 = how.get("off", Vector2.ZERO)
	spot += off
	return fitted(BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), spot,
		how["size"]))


## The height of the ground under a point.
func ground_under(point: Vector2) -> float:
	var hit := brain.ground.look_along(point + Vector2(0, -40), point + Vector2(0, 400), 1)
	return hit["position"].y if not hit.is_empty() else point.y
