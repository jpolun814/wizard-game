class_name StatusEffects
extends Node

## The timed conditions on a body (slowed, hasted, muted, shielded...). Each one is a Timer node
## that counts itself down
## in the physics step, so nothing has to decrement it by hand: ask has() or left(), and start() to
## set or lengthen one.

## A condition has run out on its own (not been cleared).
signal ended(status: StringName)

var _timers := {}  # name -> Timer


## Starts a condition for this many seconds, or lengthens it if it is already on for less.
func start(status: StringName, seconds: float) -> void:
	if seconds > left(status):
		set_left(status, seconds)


## Sets what is left of a condition outright; zero or less ends it.
func set_left(status: StringName, seconds: float) -> void:
	var timer := _timer(status)
	if seconds <= 0.0:
		timer.stop()
	else:
		timer.start(seconds)


func left(status: StringName) -> float:
	var timer: Timer = _timers.get(status)
	return 0.0 if timer == null or timer.is_stopped() else timer.time_left


## A tick of play that happens without the engine's physics step: every running condition has this
## much less left. A replay (WizardPredict.reconcile) takes several ticks in no time at all, and the
## conditions count down only in the engine's own step, so without this a condition the server has
## counted down is still on here for as many ticks as were replayed. One that runs out ends then,
## as the engine's timer would end it, so the replayed ticks after it are not slowed by it.
func advance(seconds: float) -> void:
	for timer: Timer in _timers.values():
		if timer.is_stopped():
			continue
		var left := timer.time_left - seconds
		if left <= 0.0:
			timer.stop()
			timer.timeout.emit()
		else:
			timer.start(left)


func has(status: StringName) -> bool:
	return left(status) > 0.0


func _timer(status: StringName) -> Timer:
	if not _timers.has(status):
		var timer := Timer.new()
		timer.one_shot = true
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
		timer.name = status
		timer.timeout.connect(func() -> void: ended.emit(status))
		add_child(timer)
		_timers[status] = timer
	return _timers[status]
