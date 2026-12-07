class_name BrainBaits
extends RefCounted

## The false pages a brain has laid (a Mirage's) and how long each one may stand. The rival
## may take a false page for a real one, so the brain counts them when it weighs an attack.

var _until: Array = []  # until when each false page it has laid may stand


## It has laid a false page of its own, at the time `now`.
func laid(now: float) -> void:
	_until.append(now + Mirage.LIFE)


## How many of its false pages still stand at the time `now`.
func standing(now: float) -> int:
	_until = _until.filter(func(until: float) -> bool: return until > now)
	return _until.size()
