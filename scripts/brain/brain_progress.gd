class_name BrainProgress
extends RefCounted

## How each errand of an AI wizard (see BrainGoals) is getting on: the time spent on it that brought
## it no nearer, and the tries of it that came to nothing. Both make an errand worth less and less
## until another is worth more, so nothing is given up at a set time.

var brain: WizardBrain
var wizard: Wizard
# errand -> seconds spent on it that brought it no nearer
var lost := {}
# errand -> tries of it that came to nothing
var fails := {}

# errand -> how it stands with its way: {"to", the tile the way ends on; "left", the seconds of it
# still to go; "least", the least that has been left of it; "nearest", the least of any way there}
var _toward := {}
var _last_key: Variant = null


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## One frame of its way: time that brings it no nearer than it has been is lost. `left` is the
## seconds of the way there are still, INF when there is no way to measure, and `to` the tile the
## way ends on. When that changes (its rival has moved, or this is the next stretch of a way it
## could not see the end of), the way is longer or shorter by no doing of its own, so what it is
## measured against changes by as much, and what it lost before stands. That is made good only by
## coming nearer than it has ever been: a wizard that is stuck steps to and fro.
func note_progress(delta: float, left: float, to := WorldNav.NONE) -> void:
	var key: Variant = brain.goals.current_key()
	# (errands are named by numbers, words and tiles, which cannot be compared with each other)
	if typeof(key) != typeof(_last_key) or key != _last_key:
		if _last_key != null and float(lost.get(_last_key, 0.0)) > 0.0:
			# it turned to something else still held up
			MatchRecorder.event(wizard, "held",
				{"id": wizard.get_instance_id(), "lasted": snappedf(float(lost[_last_key]), 0.01),
				"left_it": true})
		_last_key = key
	if key == null:
		return
	if left != INF:
		if not _toward.has(key):
			_toward[key] = {"to": to, "left": left, "least": left, "nearest": left}
			return
		var way: Dictionary = _toward[key]
		var moved: float = left - way["left"]
		way["left"] = left
		if to != way["to"]:
			way["to"] = to
			way["least"] += moved
			way["nearest"] = minf(way["nearest"], left)
			return
		if left < way["nearest"]:
			way["nearest"] = left
			fails.erase(key)
			_no_longer_held(key)
		if left < way["least"]:
			way["least"] = left
			return
	lost[key] = float(lost.get(key, 0.0)) + delta


## A way has been gone to its end. By the rival it hunts, that is to have come up with them.
func way_ended(at: Vector2i) -> void:
	var off := (at - brain.goals.hunted_to).abs()
	if brain.goal == "foe" and maxi(off.x, off.y) <= BrainGoals.BY_A_FOE:
		came_up_with(brain.goals.hunted)


## It has come up with a rival, near enough to stand by them or to strike at them: that hunt came
## off, whatever went wrong on the way, and the next is a new one.
func came_up_with(foe: int) -> void:
	var key := "foe %d" % foe
	_no_longer_held(key)
	fails.erase(key)
	_toward.erase(key)


func _no_longer_held(key: Variant) -> void:
	if float(lost.get(key, 0.0)) > 0.0:
		MatchRecorder.event(wizard, "held",
			{"id": wizard.get_instance_id(), "lasted": snappedf(float(lost[key]), 0.01)})
	lost.erase(key)


## Something it tried for this errand came to nothing (see `BrainGoals._score` for what that
## costs it).
func failed(key: Variant) -> void:
	fails[key] = int(fails.get(key, 0)) + 1


## The ground has changed: what could not be done may be done now.
func forget_failures() -> void:
	lost.clear()
	_toward.clear()
	fails.clear()


## What it has lost on the errand it is on.
func lost_now() -> float:
	var key: Variant = brain.goals.current_key()
	return float(lost.get(key, 0.0)) + float(fails.get(key,
		0)) / 2.0 / BrainPriors.num("cast_rate") if key != null else 0.0
