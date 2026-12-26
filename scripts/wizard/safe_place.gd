class_name SafePlace
extends RefCounted

## Where a wizard last stood safely (on the ground, out of the water), noted a little at a time, for
## a second chance or a fall out of the world to bring them back to. Reached as `wizard.safe_place`.

const EVERY := 0.4  # how often it is noted

var wizard: Wizard
var _at := Vector2.INF
var _wait := 0.0


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## The last safe place noted, or INF before there is one.
func at() -> Vector2:
	return _at


## The timers, as plain values for a snapshot (WizardState).
func timers() -> Dictionary:
	return {"at": _at, "wait": _wait}


## Sets them back to what timers() gave.
func set_timers(t: Dictionary) -> void:
	_at = t["at"]
	_wait = t["wait"]


func tick(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or wizard.dead:
		return
	_wait = EVERY
	var standing := wizard.is_on_floor() or wizard.flying
	if (standing and not wizard.lungs.submerged() and wizard.burning_time <= 0.0
			and wizard.max_stamina > 0.0):
		_at = wizard.global_position
