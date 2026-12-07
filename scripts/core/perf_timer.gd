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
# open parts, innermost last: {name, began (usec), inside (usec spent in parts begun within it)}
static var _stack: Array = []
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
	_stack.append({"name": name, "began": Time.get_ticks_usec(), "inside": 0})


## Stops the innermost part, which must be `name` (a mismatched end is ignored, so a missed begin
## cannot corrupt the others).
static func end(name: StringName) -> void:
	if not active or _stack.is_empty() or _stack[-1]["name"] != name:
		return
	var part: Dictionary = _stack.pop_back()
	var took: int = Time.get_ticks_usec() - int(part["began"])
	# its own time: the parts inside it are someone else's
	_frame[name] = int(_frame.get(name, 0)) + took - int(part["inside"])
	if not _stack.is_empty():
		_stack[-1]["inside"] = int(_stack[-1]["inside"]) + took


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


## Forgets everything between two attachments of a recorder (a check may attach more than one).
static func reset() -> void:
	_stack.clear()
	_frame.clear()
	_last.clear()
