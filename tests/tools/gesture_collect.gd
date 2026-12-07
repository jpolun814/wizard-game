extends Control

## Collects the person's strokes for spells they are asked to draw, so a recognizer can be judged on what was meant (not on what the reader decided).
## Spells are picked at random, repeats included, 100 to a sitting. It never says how a stroke was read, so nobody draws to please the reader.
##
##   godot --path . res://tests/tools/gesture_collect.tscn
##   ... -- spell=Push        asks for that spell only
##   ... -- fill=10           asks only for shapes saved fewer than 10 times, until every shape has that many
##
## Each stroke is one XML file in user://gesture_samples, in the format of the $1 recognizer's published samples
## (https://depts.washington.edu/acelab/proj/dollar/index.html): a Gesture element holding Point X Y T. X and Y are screen pixels (divide by the Zoom
## attribute for the world's pixels, which the caster reads) and T is milliseconds. Spell, Buttons and Zoom are attributes added for this game.

const SITTING := 100
const SHORTEST := 20.0  # as the caster: anything shorter is a click
const ZOOM := 1.5       # the game camera's
const BITS := {MOUSE_BUTTON_LEFT: SpellData.LEFT, MOUSE_BUTTON_RIGHT: SpellData.RIGHT, MOUSE_BUTTON_MIDDLE: SpellData.MIDDLE}
const NAMES := {SpellData.LEFT: "Left", SpellData.RIGHT: "Right", SpellData.MIDDLE: "Middle"}

var folder := "user://gesture_samples"
var only := ""  # one spell to ask for, or any
var fill := 0   # drawings wanted of every shape, or 0 to ask at random without end

var _dice := RandomNumberGenerator.new()
var _spell: Spell
var _saved: Array[String] = []  # the files of this sitting, the newest last
var _asked: Array[Spell] = []   # and what each was asked for
var _held := 0
var _mask := 0
var _points: Array = []  # [Vector2, milliseconds]


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			folder = arg.substr(4)
		elif arg.begins_with("spell="):
			only = arg.substr(6)
		elif arg.begins_with("fill="):
			fill = int(arg.substr(5))
	Input.use_accumulated_input = false  # every movement of the mouse, not one a frame
	DirAccess.make_dir_recursive_absolute(folder)
	_dice.randomize()
	_ask(_pick())


## A spell at random; with `fill`, a shape that is still short at random, then a spell drawn that way. Null when none is short.
func _pick() -> Spell:
	var all: Array = SpellData.spells.values().filter(func(s: Spell) -> bool: return s.gesture != "" and (only == "" or s.spell_name == only))
	if fill > 0:
		var short := _short()
		if short.is_empty():
			return null
		var shapes := short.keys()
		var shape: String = shapes[_dice.randi_range(0, shapes.size() - 1)]
		all = all.filter(func(s: Spell) -> bool: return s.gesture == shape)
	return all[_dice.randi_range(0, all.size() - 1)]


## The shapes saved fewer than `fill` times, each with how many it still needs.
func _short() -> Dictionary:
	var have := {}
	for file in DirAccess.get_files_at(folder):
		var shape := file.get_slice("~", 0)
		have[shape] = int(have.get(shape, 0)) + 1
	var out := {}
	for spell: Spell in SpellData.spells.values():
		if spell.gesture != "" and int(have.get(spell.gesture, 0)) < fill:
			out[spell.gesture] = fill - int(have.get(spell.gesture, 0))
	return out


func _ask(spell: Spell) -> void:
	if spell == null:
		$Count.text = "Every shape has %d. Press Esc to close." % fill
		_spell = null
		return
	_spell = spell
	$Page/Column/Spell.text = spell.spell_name
	var wanted := PackedStringArray()
	for bit: int in NAMES:
		if spell.buttons & bit:
			wanted.append(NAMES[bit])
	$Page/Column/Buttons.text = " + ".join(wanted) + " mouse"
	for old in $Page/Column/Shape.get_children():
		old.queue_free()
	$Page/Column/Shape.add_child(StrokePreview.new(GestureTemplates.preview_points(spell.gesture), GestureTemplates.preview_ground(spell.gesture), 220.0))
	$Count.text = "%d of %d" % [_saved.size() + 1, SITTING] if _saved.size() < SITTING else "All %d done. Press Esc to close." % SITTING
	if fill > 0 and _saved.size() < SITTING:
		$Count.text += "    (%d left in all)" % _short().values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_tree().quit()
		elif event.keycode == KEY_BACKSPACE and not _saved.is_empty() and _held == 0:
			DirAccess.remove_absolute(_saved.pop_back())
			_ask(_asked.pop_back())
	elif event is InputEventMouseButton and BITS.has(event.button_index) and _saved.size() < SITTING and _spell != null:
		if event.pressed:
			if _held == 0:
				_mask = 0
				_points = []
				$Trail.clear_points()
				$Trail.default_color = SpellData.SCHOOL_COLORS[_spell.school]
			_held |= BITS[event.button_index]
			_mask |= BITS[event.button_index]
			_add(event.position)
		elif _held & BITS[event.button_index]:
			_held &= ~BITS[event.button_index]
			_add(event.position)
			if _held == 0:
				_finish()
	elif event is InputEventMouseMotion and _held != 0:
		_add(event.position)


func _add(at: Vector2) -> void:
	_points.append([at, Time.get_ticks_msec()])
	$Trail.add_point(at)


func _finish() -> void:
	var length := 0.0
	for i in range(1, _points.size()):
		length += _points[i][0].distance_to(_points[i - 1][0])
	if length / ZOOM < SHORTEST:
		return
	var path := "%s/%s~%d.xml" % [folder, _spell.gesture, int(Time.get_unix_time_from_system() * 1000.0)]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		$Count.text = "Could not save to " + folder
		return
	var now := Time.get_datetime_dict_from_system()
	file.store_line('<?xml version="1.0" encoding="utf-8" standalone="yes"?>')
	file.store_line('<Gesture Name="%s" Subject="1" Speed="natural" Number="%d" NumPts="%d" Millseconds="%d" AppName="wizard-game" AppVer="1" Date="%04d-%02d-%02d" TimeOfDay="%02d:%02d:%02d" Spell="%s" Buttons="%d" Zoom="%s">' % [
		_spell.gesture, _saved.size() + 1, _points.size(), _points[-1][1] - _points[0][1], now.year, now.month, now.day, now.hour, now.minute, now.second,
		_spell.spell_name.xml_escape(true), _mask, ZOOM])
	for p: Array in _points:
		file.store_line('  <Point X="%d" Y="%d" T="%d" />' % [roundi(p[0].x), roundi(p[0].y), p[1]])
	file.store_line("</Gesture>")
	file.close()
	_saved.append(path)
	_asked.append(_spell)
	_ask(_pick())
