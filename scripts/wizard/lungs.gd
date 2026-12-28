class_name Lungs
extends RefCounted

## A wizard's air, and the water around it: whether the head is under the surface, how long the
## breath lasts, and what happens when it is gone. Reached as
## `wizard.lungs`.

const BREATH := 8.0  # seconds under water before the wizard starts to drown
# seconds the Blessing of the Deep Breath holds the wizard's breath: it counts down from the chant
const DEEP_BREATH := 45.0
# most stamina lost per second while out of breath, and it does not come back by itself
const DROWN_RATE := 3.0
const HEAD_BELOW := 10.0  # the head is under when the surface is this far above the top of the hood

var wizard: Wizard
# seconds of air left while the breath is held without the Blessing of the Deep Breath
var air := BREATH
var smothered := false  # the air is drawn out of the wizard's lungs (Vacuum sets and clears this)
var _smother_rate := DROWN_RATE  # what a smothering drains a second: Vacuum's, grown with its level
var _smotherer: Variant = null  # whose doing the smothering is
# what a breath run out has taken that the play log has not been told, what held the breath as it
# was taken, and whose doing that was
var _untold := 0.0
var _untold_cause := ""
var _untold_by: Variant = null
var _time := 0.0
var _surface := INF  # the height of the surface of that liquid
var _lava := false


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## Standing in water or lava: counts for a moment after each call, so leaving it is noticed at once.
func soak(surface_y: float, lava: bool) -> void:
	_surface = surface_y
	_lava = lava
	_time = 0.15


## The moment of being wet runs out, unless the liquid says again.
func dry(delta: float) -> void:
	_time = maxf(_time - delta, 0.0)


## The height of the surface of the water the wizard is in, or INF when it is in none.
func surface() -> float:
	return _surface if _time > 0.0 and not _lava else INF


## True when the wizard's head is under the surface of water.
func submerged() -> bool:
	var tall := FormBody.height(FormBody.of(wizard))
	return _time > 0.0 and not _lava and wizard.global_position.y - tall + HEAD_BELOW > _surface


## True while the wizard holds their breath, for any reason: under water, in the Blessing of the
## Deep Breath, in a block of ice, or with the air drawn out of
## them. Gas does no harm to anyone holding their breath, and nobody can chant.
func holding() -> bool:
	# (stone does not breathe)
	return (submerged() or smothered or wizard.deep_breath_time > 0.0 or wizard.is_frozen()
			or wizard.golem.on)


## The air is drawn out of the wizard's lungs (`by` says whose doing it is), or let back in. They
## hold their breath as they do under water, with what air they have.
func smother(on: bool, rate := DROWN_RATE, by: Wizard = null) -> void:
	smothered = on
	_smother_rate = rate
	_smotherer = by


## What a breath run out has just taken goes into the play log as a blow does, so that a fall of it
## has its cause there. It is no blow, and nothing else hears of it. It comes in a sliver a tick, so
## it is told a second's worth at a time, and all that is left with the `last` of their stamina.
func tell_loss(amount: float, last: bool) -> void:
	var cause := "drowning"
	if smothered:
		cause = "Vacuum"
	elif wizard.is_frozen() and not submerged():
		cause = "ice"
	var by: Variant = _smotherer if smothered else null
	if _untold > 0.0 and cause != _untold_cause:
		_tell(floorf(_untold))
		_untold = 0.0
	_untold += amount
	_untold_cause = cause
	_untold_by = by
	if last:
		_tell(ceilf(_untold - 0.001))  # (not one more for what a float has drifted by)
		_untold = 0.0
	elif _untold >= (_smother_rate if smothered else DROWN_RATE):
		_tell(floorf(_untold))


func _tell(amount: float) -> void:
	if amount < 1.0:
		return
	_untold -= amount
	var by: Wizard = _untold_by if is_instance_valid(_untold_by) else null
	MatchRecorder.blow(wizard, by, _untold_cause, amount)


## The chant cannot be said under water, so the lungs are full when it takes hold, and breathing
## starts again, full, when it ends.
func grant_deep(seconds: float) -> void:
	wizard.deep_breath_time = seconds
	air = BREATH


## While the breath is held (under water, or with the air drawn out) the air runs down, and once it
## The breath's timers, as plain values for a snapshot (WizardState). A replay sets them back, so a
## drowning body replays from the breath it had. The liquid's surface and whether it is lava are the
## world's, read again each tick, so they are not sent: a surface sent as infinity (no liquid) would
## differ from a seat's copy every tick.
func timers() -> Dictionary:
	return {
		"air": air,
		"smothered": smothered,
		"smother_rate": _smother_rate,
		"time": _time,
	}


## Sets the timers back to what timers() gave.
func set_timers(t: Dictionary) -> void:
	air = t["air"]
	smothered = t["smothered"]
	_smother_rate = t["smother_rate"]
	_time = t["time"]


## Every tick: when the breath is gone, maximum stamina drains too until the wizard breathes again.
## That loss is only made good the usual ways. The Blessing of the Deep Breath holds the breath
## without using the air.
func tick(delta: float) -> void:
	if wizard.dead:
		return
	if wizard.deep_breath_time > 0.0 or wizard.golem.on:
		air = BREATH
	# (in a block of ice there is no breathing either)
	elif submerged() or smothered or wizard.is_frozen():
		if air > 0.0:
			air = maxf(air - delta, 0.0)
		else:
			WizardBody.drown(wizard, (_smother_rate if smothered else DROWN_RATE) * delta)
	else:
		air = minf(air + delta * BREATH * 2.0, BREATH)
		_tell(floorf(_untold))  # breathing again: what was taken is not left untold
