class_name SlowTurn
extends RefCounted

## When a brain's slow turn comes: not before so many ticks have gone since its last, and only on a
## tick Minds gives it.

var _every: int
var _waited := 0         # ticks since the last slow turn
var _unthought := 0.0    # the time since then


func _init(every: int) -> void:
	_every = every


## A tick goes by. When it is a slow turn, the time since the last one; else a negative figure.
func tick(delta: float, given: bool) -> float:
	_unthought += delta
	_waited += 1
	if not given or _waited < _every:
		return -1.0
	var since := _unthought
	_unthought = 0.0
	_waited = 0
	return since


## Whether the coming tick is a slow turn, should Minds give it one.
func comes_next() -> bool:
	return _waited + 1 >= _every


## What the time since the last slow turn comes to with the coming tick's.
func by_next(delta: float) -> float:
	return _unthought + delta
