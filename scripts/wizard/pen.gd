class_name Pen
extends RefCounted

## The hand of a brain's wizard on the mouse: it moves the cursor along the stroke it means to draw,
## a few positions a tick, with a button down, and lets go at the end.
## What it makes is only samples on the tick's `InputRecord` (the cursor's positions and the buttons
## held); the wizard's `Caster` reads them as it reads a person's
## mouse, and the spell is cast when it is let go. It must lie on the screen when it is begun, only
## one is drawn at a time, none while a chant is being typed, and the
## view moving with the wizard drags it as it is drawn (the cursor is held on the screen, and the
## screen moves). Reached as `wizard.pen`.

const DRAW_TIME := 0.8  # how long a brain's wizard takes to draw a spell

var wizard: Wizard
# how many strokes it has begun: a stroke of the same place and shape drawn again is another stroke
var number := 0
# where the hand means to move the cursor, on the screen it had when it began
var _stroke := PackedVector2Array()
var _time := 0.0  # what is left of the drawing
var _total := DRAW_TIME
var _mask := 0  # the buttons it holds down
var _sent := 0  # how many of the stroke's positions have been put on a record
var _shake := Callable()  # what the screen's shaking, or a bleeding hand's, does to a position
# the positions as they were put on the records: the trail a rival sees
var _drawn := PackedVector2Array()
var _drag_from := Vector2.ZERO  # the middle of the view when the stroke was begun


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## Starts drawing a stroke in front of the wizard with these buttons down. It takes draw_time, and
## the spell is cast when the buttons come up (see Caster). Being hit hard
## while drawing breaks the spell (see Wizard.take_damage). `shake` moves a position the way a
## shaking screen or hand does. Returns false when the stroke cannot be begun.
func begin(points: PackedVector2Array, mask: int, draw_time := DRAW_TIME,
	shake := Callable()) -> bool:
	if active() or wizard.chant_box.open or (wizard.brain != null and wizard.brain.chant.is_typing()):
		return false
	for point in points:
		if not wizard.eyes.on_screen(point):
			return false  # no one draws off the edge of their screen
	number += 1
	_drag_from = wizard.eyes.center()
	_stroke = points
	_drawn = PackedVector2Array()
	_sent = 0
	_mask = mask
	_shake = shake
	# (no sound here: the same sound for every spell was not liked; each spell makes its own when it is
	# cast)
	_time = draw_time
	_total = draw_time
	return true


## True from the moment the stroke is begun until the tick its last position is sent and the buttons
## are let go.
func active() -> bool:
	return _time > 0.0


## Each tick: the positions the hand has reached by now go on the record, with the view's travel so
## far taken into them (a person's stroke is recorded in the world, under
## a moving screen), and in the tick the time is up the last of them go on it with no button down:
## the hand lets go, and the stroke is read.
func tick(delta: float) -> void:
	if _time <= 0.0:
		return
	_time -= delta
	var count := _stroke.size() if _time <= 0.0 else clampi(int(_stroke.size() * (1.0 - _time
		/ _total)), 1, _stroke.size())
	var moved := wizard.eyes.center() - _drag_from
	var record := wizard.pad.record
	while _sent < count:
		var at := _stroke[_sent] + moved
		if _shake.is_valid():
			at = _shake.call(at)
		_drawn.append(at)
		record.cursor.append(at)
		_sent += 1
	if _time > 0.0:
		record.buttons |= _mask
	else:
		_stroke = PackedVector2Array()


## The stroke is dropped without a word (a bear, a faint, a death): the hand lets go, and what was
## drawn is not read.
func drop() -> void:
	_time = 0.0
	_stroke = PackedVector2Array()
	_drawn = PackedVector2Array()
	wizard.casting = false
	if wizard.caster != null:
		wizard.caster.clear_stroke()
		if wizard.brain != null:
			# the pen is a brain's hand, so it has let go; a person's button may still be down, and theirs
			# (on a server) is read by this same caster
			wizard.caster.hand_let_go()
		wizard.pad.record.buttons = 0
		wizard.pad.record.cursor = PackedVector2Array()


## Where the cursor was put down for the last stroke it began, whether it is still being drawn or
## was let go.
func last_drawn() -> PackedVector2Array:
	return _drawn


## How much of the stroke is drawn, from 0 to 1 (nothing when no stroke is being drawn): a trail on
## the screen shows as much.
func drawn_share() -> float:
	return clampf(1.0 - _time / _total, 0.0, 1.0) if _time > 0.0 else 0.0


## Seconds the stroke still has to run.
func time_left() -> float:
	return maxf(_time, 0.0)


## The part of the stroke drawn so far: it grows as the spell does.
func so_far() -> PackedVector2Array:
	if _time <= 0.0 or _drawn.size() < 2:
		return PackedVector2Array()
	return _drawn
