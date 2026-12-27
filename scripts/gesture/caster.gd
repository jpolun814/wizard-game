class_name Caster
extends Node2D

## Casting input: hold a school mouse button, draw, release to resolve.
## Gesture origin is the cursor position when the button goes down.
## Emits cast_resolved for world effects, and misfired when a stroke does not match a spell.
## It reads one `InputRecord` a tick (`read`): the mouse buttons held and every cursor position
## since the last tick, in the world. A person's mouse and a brain's hand
## make the same record, so a stroke is read the same from either, and a server can read one that
## came over a wire. The stroke last made ready for the recognizer is
## this caster's own (`reader`), so that two casters reading two strokes in one frame do not read
## each other's.

signal cast_resolved(spell: String, targeting: String, origin: Vector2, aim: float,
	info: Dictionary)
signal misfired
# every stroke as drawn and what it was taken for: for the match log
signal stroke_read(mask: int, points: PackedVector2Array, gesture: String, score: float)
# a trail let go that is too short to be read: nothing is said to whoever drew it
signal stroke_short(mask: int, points: PackedVector2Array)

const TOLERANCE := 0.20                # the least $Q score that counts as a cast
const PUSH_RADIUS := 75.0  # a Push is one size, wherever its line points (owner, 2026-11-29)
const MIN_STROKE_LENGTH := 20.0  # shorter strokes are ignored as clicks
const MIN_POINT_SPACING := 2.0
const MIN_POINTS := 6  # a trail shorter than this is no stroke to be read
# a stroke whose buttons are held this long is cast one level higher (a charge)
const CHARGE_SECONDS := 4.0

@export var tolerance := TOLERANCE
@export var wall_tolerance_deg := 20.0  # straight strokes this close to vertical are walls
var anchor := Vector2.ZERO
var ground_check := Callable()  # set by the arena: true when a point is on solid ground
# screen areas (HUD modules) where a press doesn't start a cast
var blocked_rects: Array[Rect2] = []
var enabled := true  # whether a stroke is read at all (not while a typing box or the book is open)
# false where the server casts this person's strokes: the stroke is still drawn here, but
# nothing is cast twice
var casts := true
# true where the server casts this person's strokes and this machine casts them ahead of it (see
# CastSpawn.predict): a stroke that reads as a spell is cast here at once; one that means nothing is
# left to the server to say so
var predicts := false
var reader := StrokeReader.new()  # what a stroke was, once it is drawn
# How many ticks a stroke's reading may run behind its release, on a worker thread (0: read at
# once, as a person's is). A brain's hand has it: reading a stroke costs 20 to 45 ms, more than a
# tick, and a match of brains reads many. It is a count of ticks, so a match played again from its
# seed casts on the same tick whatever the machine; the tick waits for the reading if it is not
# done (Godot's WorkerThreadPool, the engine's own way: see its class reference).
var read_lag := 0
# how far a shaking hand wanders from the line it means to draw, in pixels (a bleeding wizard's: see
# Hemorrhage)
var tremor := 0.0
## Where the caster's character is, so a flick drawn toward it can be told from one drawn away.
var _dice: RandomNumberGenerator  # how the hand shakes
var _strokes := 0
# a stroke was put out with the buttons down: nothing new begins until they are let go
var _wait_for_release := false

var _bindings: Dictionary
var _stroke := PackedVector2Array()  # world-space points for drawing
var _origin := Vector2.ZERO
var _active_mask := 0  # every button held at any point during this stroke, as SpellData bits
var _held_ticks := 0  # the ticks this stroke's buttons were down, for the charge
var _stroke_color := Color.WHITE
var _emitter: CPUParticles2D
var _ended_ms := 0  # when the last stroke was released, so it can fade


# the last stroke glimpsed, and what it was taken for: a watcher makes up its mind about a stroke
# once, as reading costs time
var _glimpsed_key := []
var _glimpsed := {}
# the one stroke being read on a worker: its reader, reading, stroke and the ticks left
var _pending := {}
# glimpses begun on workers before they are asked for: {"mask", "points", "job"} (see begin_glimpse)
var _ahead: Array[Dictionary] = []


func _ready() -> void:
	_bindings = SpellData.bindings()
	for mask: int in _bindings:  # the examples are made once, now, and shared: not at the first cast
		GestureLibrary.recognizer(_bindings[mask].keys())
		GestureLibrary.ready_likeness(_bindings[mask].keys())
	# Sparks that trail the cursor while a stroke is being drawn.
	_emitter = Fx.trail(Color.WHITE, 36, 0.5, 180.0)
	_emitter.scale_amount_min = 0.4
	_emitter.scale_amount_max = 1.0
	_emitter.emitting = false
	add_child(_emitter)


## What a tick says of the hand: the buttons held at its end and the cursor's way while one was
## down. A stroke begins at the first position with a button down, grows with
## each position while one is held, and is read in the tick they are all let go (the positions of
## that tick are the last of it).
func read(record: InputRecord) -> void:
	if not _pending.is_empty():
		_pending["left"] = int(_pending["left"]) - 1
		if int(_pending["left"]) <= 0:
			_conclude_pending()
	if not enabled:
		return
	if record.hands_taken:
		# the chant box or the menu has the person's hands: the stroke is put out, and the zero buttons
		# such a record shows are not the button being let go
		clear_stroke()
		return
	var held := record.buttons
	var samples := record.cursor
	if _wait_for_release:
		_wait_for_release = held != 0
		return
	if _active_mask == 0:
		if held != 0 and not samples.is_empty():
			_begin(samples[0])
			_active_mask = held
			_held_ticks = 1
			for k in range(1, samples.size()):
				_extend(samples[k])
		return
	if held != 0 and not record.beyond_time:
		_held_ticks += 1
	for point in samples:
		_extend(point)
	if held != 0:
		# buttons pressed later in the stroke add to the school, so Left then Middle is Left + Middle
		_active_mask |= held
	else:
		_end()


func _process(_delta: float) -> void:
	_update_emitter()
	queue_redraw()


## While a stroke is being drawn, sparks follow the cursor in the school's color.
func _update_emitter() -> void:
	var drawing := _active_mask != 0
	_emitter.emitting = drawing
	if drawing and not _stroke.is_empty():
		_emitter.global_position = _stroke[_stroke.size() - 1]
		_stroke_color = _school_color(_active_mask)
		_emitter.color_ramp = Fx.fade_ramp(_stroke_color)


## The color of the school that a button combination casts; white if it casts nothing.
## True while a stroke is being drawn.
func is_drawing() -> bool:
	return _active_mask != 0


## The stroke being drawn, in the world; empty while none is.
func stroke() -> PackedVector2Array:
	return _stroke if is_drawing() else PackedVector2Array()


## The color of the school whose buttons are held for the stroke being drawn.
func drawing_color() -> Color:
	return _school_color(_active_mask)


func _school_color(mask: int) -> Color:
	for school in SpellData.SCHOOL_BUTTONS:
		if SpellData.SCHOOL_BUTTONS[school] == mask:
			return SpellData.SCHOOL_COLORS[school]
	return Color.WHITE


## True when a point of the screen is on a HUD module, so clicking it doesn't start a cast. (A thing
## of the person's own screen: it is what the person's machine asks when a button goes down.)
func blocks(at: Vector2) -> bool:
	for rect in blocked_rects:
		if rect.has_point(at):
			return true
	return false


## Pause casting while another input (the ritual box or spellbook) has focus.
func set_casting_enabled(on: bool) -> void:
	if not on:
		clear_stroke()
	enabled = on
	set_process(on)


## Wipes the trail from the screen. A caster that stops processing never redraws, so a trail it was
## showing (being drawn, or fading) would stay frozen there.
func clear_stroke() -> void:
	# (a stroke put out while the buttons are down is not begun again by the same press, however often
	# it is put out: only `read` seeing the buttons let go ends the wait)
	_wait_for_release = _wait_for_release or _active_mask != 0
	_active_mask = 0
	_stroke = PackedVector2Array()
	queue_redraw()


## Says that the hand holding the buttons has really let them go, so the next buttons down are a new
## press. For a hand that is the game's own to move (a brain's pen): a person's is believed only
## when their record shows no button held (see `read`).
func hand_let_go() -> void:
	_wait_for_release = false


func _begin(at: Vector2) -> void:
	_strokes += 1
	_dice = null  # (made when a hand first shakes: see _extend)
	_origin = at
	_stroke = PackedVector2Array([_origin])
	_stroke_color = Color.WHITE


func _extend(at: Vector2) -> void:
	var p := at
	if tremor > 0.0:
		if _dice == null:
			# how this hand shakes on this stroke: the match's own dice
			_dice = Dice.at(self).of(["hand", _strokes])
		p += Vector2(_dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0)) * tremor
	if p.distance_to(_stroke[_stroke.size() - 1]) >= MIN_POINT_SPACING:
		_stroke.append(p)


func _end() -> void:
	var mask := _active_mask
	var held_ticks := _held_ticks
	_ended_ms = Time.get_ticks_msec()
	_active_mask = 0

	var relative := PackedVector2Array()
	for p in _stroke:
		relative.append(p - _origin)

	if StrokeMeasure.length(relative) < MIN_STROKE_LENGTH:
		# too short to be a spell: silent, since the stroke itself shows it was not one (a click on a
		# flare snuffs it)
		stroke_short.emit(mask, _stroke)
		return

	var options: Dictionary = _bindings.get(mask, {})
	if read_lag > 0:
		_conclude_pending()  # (one at a time: a reader is one stroke's)
		_pending = {"job": _start_reading(relative, _origin, options, tolerance), "mask": mask,
			"relative": relative, "options": options, "left": read_lag, "anchor": anchor,
			"stroke": _stroke.duplicate(), "origin": _origin, "held": held_ticks}
		return
	reader.wall_tolerance_deg = wall_tolerance_deg
	_conclude(mask, relative, options, reader.read(relative, _origin, options), anchor, held_ticks)


## Sets a worker to read a stroke. It is given a reader of its own and copies of what it reads, and
## writes only into the job's `out`: `_finish_reading` waits for it.
func _start_reading(relative: PackedVector2Array, origin: Vector2, options: Dictionary,
	least: float) -> Dictionary:
	var mine := StrokeReader.new()
	mine.wall_tolerance_deg = wall_tolerance_deg
	var out: Array[StrokeReading] = [null]
	var task := WorkerThreadPool.add_task(func() -> void:
		out[0] = _read_ahead(mine, relative, origin, options, least),
		true)  # (waited for: high)
	return {"reader": mine, "out": out, "task": task}


static func _finish_reading(job: Dictionary) -> StrokeReading:
	WorkerThreadPool.wait_for_task_completion(int(job["task"]))
	return job["out"][0]


## The worker's part of a stroke read behind: the read, and of a shape sure enough to be cast how
## close it is to the book's picture, which would else be worked out on the main thread as it casts.
## (The rules that judge it afterwards only turn one straight stroke into another, and all of those
## are measured against the same picture.)
static func _read_ahead(by: StrokeReader, relative: PackedVector2Array, origin: Vector2,
	options: Dictionary, least: float) -> StrokeReading:
	var reading := by.read(relative, origin, options)
	if reading.gesture != "" and reading.score >= least:
		reading.likeness = by.likeness(relative, reading.gesture)
	return reading


## What a stroke read is taken for: judged by the game's rules, reported, and cast.
func _conclude(mask: int, relative: PackedVector2Array, options: Dictionary,
	reading: StrokeReading, anchor_then: Vector2, held_ticks: int) -> void:
	reading.info["held"] = held_ticks  # how long the buttons were down, for the charge (see charged)
	reader.settle(reading, relative, options, _stroke, anchor_then, ground_check)
	stroke_read.emit(mask, _stroke, reading.gesture, reading.score)
	if casts or predicts:
		_resolve(relative, options, reading)


## The stroke read on a worker, waited for and taken. It is concluded as it was drawn, whatever has
## been begun since.
func _conclude_pending() -> void:
	if _pending.is_empty():
		return
	var job := _pending
	_pending = {}
	var reading := _finish_reading(job["job"])
	var kept_stroke := _stroke
	var kept_origin := _origin
	_stroke = job["stroke"]
	_origin = job["origin"]
	reader = job["job"]["reader"]
	_conclude(int(job["mask"]), job["relative"], job["options"], reading, job["anchor"],
		int(job["held"]))
	_stroke = kept_stroke
	_origin = kept_origin


func _exit_tree() -> void:
	if not _pending.is_empty():
		_finish_reading(_pending["job"])
		_pending = {}
	for begun in _ahead:
		_finish_reading(begun["job"])
	_ahead.clear()


## The spells these buttons have a shape for.
func spells_on(mask: int) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in _bindings.get(mask, {}).values():
		out.append(entry.spell)
	return out


## What a stroke seen on the screen would be taken for, without casting anything: {"spell",
## "targeting", "rect" (the box it fills, in the world), "from", "to"}, or nothing
## when it is not a shape the buttons have a spell for. This is how a person watching a rival draw
## reads the trail, from as much of it as is drawn.
func glimpse(mask: int, world_points: PackedVector2Array) -> Dictionary:
	var relative := _seen_stroke(world_points)
	if relative.is_empty():
		return {}
	var key := [mask, world_points[0], world_points.size()]  # re-read as the stroke evolves
	if key == _glimpsed_key:
		return _glimpsed.duplicate()
	_glimpsed_key = key
	_glimpsed = _glimpse(mask, world_points, relative)
	return _glimpsed.duplicate()


## Begins on a worker the glimpse that is to be asked for of these points with these buttons:
## `glimpse` of the same waits for it and takes it instead of reading. It is the same answer either
## way, so nothing hangs on how quick the worker is.
func begin_glimpse(mask: int, world_points: PackedVector2Array) -> void:
	var relative := _seen_stroke(world_points)
	if relative.is_empty():
		return
	var job := _start_reading(relative, world_points[0], _bindings.get(mask, {}), INF)
	_ahead.append({"mask": mask, "points": world_points.duplicate(), "job": job})


## Lets go of the glimpses begun and never asked for, those a worker is done with: without a wait.
func reap_glimpses() -> void:
	for i in range(_ahead.size() - 1, -1, -1):
		var job: Dictionary = _ahead[i]["job"]
		if WorkerThreadPool.is_task_completed(int(job["task"])):
			_finish_reading(job)
			_ahead.remove_at(i)


## A trail on the screen as a stroke to be read (from where it began), or nothing while there is too
## little of it.
static func _seen_stroke(world_points: PackedVector2Array) -> PackedVector2Array:
	var relative := PackedVector2Array()
	if world_points.size() >= MIN_POINTS:
		for p in world_points:
			relative.append(p - world_points[0])
		if StrokeMeasure.length(relative) < MIN_STROKE_LENGTH:
			relative.clear()
	return relative


## The reading of a trail: the one begun for it, waited for, or else one made now.
func _reading_of(mask: int, world_points: PackedVector2Array, relative: PackedVector2Array,
	options: Dictionary) -> StrokeReading:
	for i in _ahead.size():
		if _ahead[i]["mask"] == mask and _ahead[i]["points"] == world_points:
			return _finish_reading(_ahead.pop_at(i)["job"])
	reader.wall_tolerance_deg = wall_tolerance_deg
	return reader.read(relative, world_points[0], options)


func _glimpse(mask: int, world_points: PackedVector2Array,
	relative: PackedVector2Array) -> Dictionary:
	var options: Dictionary = _bindings.get(mask, {})
	var reading := _reading_of(mask, world_points, relative, options)
	var entry = options.get(reading.gesture)
	if entry == null or reading.score < tolerance:
		return {}
	var box := GestureTemplates.bounds(relative)
	return {"spell": entry.spell, "targeting": entry.targeting,
		"rect": Rect2(world_points[0] + box.position, box.size), "from": world_points[0],
		"to": world_points[world_points.size() - 1]}


## A stroke read: a spell is cast from it, when the shape is close enough and the buttons have a
## spell for it, and a misfire is reported when not.
func _resolve(relative: PackedVector2Array, options: Dictionary, reading: StrokeReading) -> void:
	var gesture := reading.gesture
	var info := reading.info
	var entry = options.get(gesture)
	# A cast that works shows its name where it was drawn (the arena does that), so only failures are
	# reported here.
	if reading.score < tolerance or entry == null:
		if casts:
			misfired.emit()
		return
	var run := relative[relative.size() - 1] - relative[0]
	var aim := 0.0
	var along := Spell.DIRECTIONAL.has(entry.targeting)
	if along:
		aim = run.angle()
		info["length"] = run.length()
	# Directional spells leave from the stroke's start; positional ones center on the drawn shape.
	var spawn := _origin if along else _stroke_center()
	if entry.targeting == "angled":
		# Angled spells (Push) are where the stroke began and point at where it ended.
		spawn = _origin
		aim = run.angle()
		info["radius"] = PUSH_RADIUS
	elif entry.targeting == "shape":
		# Shapes are placed where they were drawn, so the arena works from info rather than one point.
		spawn = _origin
	if info.has("center"):
		spawn = info["center"]
	if info.has("aim"):
		aim = info["aim"]
	if entry.targeting == "pointed":  # a bolt goes the way the arrow points
		# a whip goes the way the wave was drawn, at whatever angle, not only left or right
		aim = StrokeMeasure.far_way(relative).angle()
	# The box the stroke was drawn in, wherever it was drawn: a shape fills it (the circle round a
	# target is the box its ice fills), and a boulder hangs from its top.
	var box := GestureTemplates.bounds(relative)
	info["rect"] = Rect2(_origin + box.position, box.size)
	info["start"] = _origin
	info["pen"] = _stroke[_stroke.size() - 1]  # where the hand ended: the side it turned the body to
	if entry.targeting == "shape" and info["line"].is_empty():
		info["line"] = StrokeMeasure.to_world(relative, _origin)
	info["extent"] = box.size  # how big it was drawn, for spells that grow with it
	info["accuracy"] = (reading.likeness if reading.likeness >= 0.0
			else reader.likeness(relative, gesture))
	cast_resolved.emit(entry.spell, entry.targeting, spawn, aim, info)


## Center of the drawn shape's bounding box. For a circle this is the circle's center,
## even though the stroke started on its edge.
func _stroke_center() -> Vector2:
	var min_p := _stroke[0]
	var max_p := _stroke[0]
	for p in _stroke:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	return (min_p + max_p) * 0.5


## 1 while drawing; after release it fades to nothing over about half a second.
func _stroke_alpha() -> float:
	if _active_mask != 0:
		return 1.0
	return clampf(1.0 - (Time.get_ticks_msec() - _ended_ms) / 450.0, 0.0, 1.0)


func _draw() -> void:
	if _stroke.size() >= 2:
		# A glow in the school's color, with a bright core, so the stroke reads as magic.
		var c := _stroke_color
		var a := _stroke_alpha()
		draw_polyline(_stroke, Color(c.r, c.g, c.b, 0.12 * a), 6.0)
		draw_polyline(_stroke, Color(c.r, c.g, c.b, 0.4 * a), 3.0)
		draw_polyline(_stroke, Color(c.r, c.g, c.b, a).lightened(0.5), 2.0)  # keeps the alpha
	if _active_mask != 0 and not _stroke.is_empty():
		# the orb sits on the pen (it was drawn at the world's own origin, a circle hanging in the air)
		draw_set_transform(_stroke[_stroke.size() - 1])
		Fx.draw_orb(self, 4.0, _stroke_color, Color.WHITE)
		draw_set_transform(Vector2.ZERO)


## Whether a stroke of this shape, drawn with this spell's buttons, would be read as that spell:
## nothing is cast.
func reads_as(spell_name: String, buttons: int, relative: PackedVector2Array) -> bool:
	return reads(reader, _bindings.get(buttons, {}), relative, spell_name, tolerance)


## The same of a stroke read with these options, for what has no caster.
static func reads(by: StrokeReader, options: Dictionary, relative: PackedVector2Array,
	spell_name: String, least: float) -> bool:
	var reading := by.read(relative, Vector2.ZERO, options)
	var entry = options.get(reading.gesture)
	return entry != null and reading.score >= least and entry.spell == spell_name


## Casts a stroke that was not drawn with the mouse (a spell's own, for Fight or
## Flight), read as a drawn one is, from its first position to its last.
## It does not go through `read`: the points are taken as they are given, with none dropped for
## lying close together.
func cast_stroke(mask: int, points: PackedVector2Array) -> void:
	_strokes += 1
	_held_ticks = 0
	_dice = null
	_stroke = points
	_origin = points[0]
	_active_mask = mask
	_end()
	# (a caster that is not running, one made for Fight or Flight, never redraws: the stroke it was
	# given would hang there, frozen, in perfect lines)
	if not is_processing():
		var fade := create_tween()
		fade.tween_method(func(_k: float) -> void: queue_redraw(), 0.0, 1.0, 0.5)
		fade.tween_callback(clear_stroke)


## Whether a cast was charged: its buttons were held for CHARGE_SECONDS, so it is cast one level
## higher.
static func charged(info: Dictionary) -> bool:
	return int(info.get("held", 0)) >= int(CHARGE_SECONDS * Engine.physics_ticks_per_second)


## The level a cast is made and paid at: the caster's level for the spell, one higher when it is
## charged.
static func level_for(level: int, info: Dictionary) -> int:
	return level + (1 if charged(info) else 0)
