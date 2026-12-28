class_name PerfTimer
extends RefCounted

## Times one part of the game (the planner, the goals, the steering, a brain, the scenery, a portal,
## the liquids, the terrain) for the performance
## recorder (`PerfRecorder`). A part's time is its OWN time: a part that runs inside another (the
## planner inside a brain's thinking) is taken out of
## the outer part, so the parts of a frame add up to no more than the frame and nothing is counted
## twice. `begin` and `end` push and pop a stack;
## the recorder reads and clears the totals once a frame. Each name is also a custom monitor
## (Godot's Performance monitors, shown in the debugger
## as "wizard/<name>"), whose value is the last frame's own time in seconds, since a time monitor
## takes seconds.
## Read-only: it never touches the game, never uses Dice, and costs one test when no recorder is
## attached (`active`).

## True only while a PerfRecorder is attached: when false, begin and end return at once.
static var active := false
# open parts, innermost at _sp - 1: parallel arrays avoid allocating a Dictionary per begin/end
static var _stack_name: Array[StringName] = []
static var _stack_began := PackedInt64Array()
static var _stack_inside := PackedInt64Array()
static var _sp := 0
static var _frame := {}        # name -> own usec this frame, since the recorder last read them
# name -> own usec of the last frame the recorder read, for the custom monitor
static var _last := {}
static var _names: Array[StringName] = []  # the names registered as monitors, once each


## Starts timing a part. Its name is registered as a monitor the first time it is used while a
## recorder is attached.
static func begin(name: StringName) -> void:
	if not active:
		return
	if not _names.has(name):
		_names.append(name)
		Performance.add_custom_monitor("wizard/%s" % name, Callable(PerfTimer, "last_seconds").bind(name),
			[], Performance.MONITOR_TYPE_TIME)
	if _sp >= _stack_name.size():
		_stack_name.append(name)
		_stack_began.append(Time.get_ticks_usec())
		_stack_inside.append(0)
	else:
		_stack_name[_sp] = name
		_stack_began[_sp] = Time.get_ticks_usec()
		_stack_inside[_sp] = 0
	_sp += 1


## Stops the innermost part, which must be `name` (a mismatched end is ignored, so a missed begin
## cannot corrupt the others).
static func end(name: StringName) -> void:
	if not active or _sp == 0 or _stack_name[_sp - 1] != name:
		return
	_sp -= 1
	var took: int = Time.get_ticks_usec() - _stack_began[_sp]
	# its own time: the parts inside it are someone else's
	_frame[name] = int(_frame.get(name, 0)) + took - _stack_inside[_sp]
	if _sp > 0:
		_stack_inside[_sp - 1] += took


## The recorder takes the frame's own totals (in usec, by name) and clears them. Called once a
## frame, after everything else has run.
static func take_frame() -> Dictionary:
	var out := _frame.duplicate()
	for name in out:
		_last[name] = out[name]
	_frame.clear()
	return out


## The custom monitor's value: the last frame's own time for this part, in seconds (called by the
## debugger through `Performance`).
static func last_seconds(name: StringName) -> float:
	return float(_last.get(name, 0)) / 1000000.0


## Forgets everything between two attachments of a recorder (a tool may attach more than one).
static func reset() -> void:
	_sp = 0
	_frame.clear()
	_last.clear()
