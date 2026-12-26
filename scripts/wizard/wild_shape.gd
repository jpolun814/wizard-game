class_name WildShape
extends RefCounted

## Wild Shape: a wizard who has become a brown bear. Their own stamina is put aside, the bear has a
## pool of its own, and it can only run, jump and claw. When
## the pool is gone, from time, swipes or blows, the wizard is back with what they had. Reached as
## `wizard.bear`.

# the bear has a pool of strength of its own, and the wizard keeps theirs aside: a single blow ends
# the shape, and nothing else does
const STAMINA := 1.0
const CLAW_DAMAGE := 12
# a swipe is the whole of rearing up, striking and coming down on all fours again (bear.py's
# "release")
const CLAW_COOLDOWN := 8.0 / 12.0
const CLAW_REACH := 80.0   # from the middle of the body, to the front
const HEIGHT := 60.0       # how far above or below its middle a swipe still reaches
const CLAW_DELAY := 4.0 / 12.0     # the paw lands this long after the bear starts to rear up

static var speed := Motion.number("Wild Shape", "body", "pace")    # how much faster a bear runs
var on: bool = false  # the wizard has taken the shape of a bear
var wizard: Wizard
# what stamina and most stamina the wizard had before, which they have again when the shape is gone
var _kept_stamina := 0.0
var _kept_max := 0.0
var _claw_cool := 0.0
var _claw_in := -1.0  # time until a swipe that has begun lands
var _was_left := false  # the left button was down the last frame (a swipe is a click)


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## The wizard becomes a bear.
## The bear's stamina: `stamina_now` is the cast's grown value (STAMINA at level 1).
func begin(stamina_now := STAMINA) -> void:
	if on or wizard.dead or wizard.is_likeness():
		return
	wizard.golem.end()
	on = true
	_kept_stamina = wizard.stamina
	_kept_max = wizard.max_stamina
	wizard.max_stamina = stamina_now
	wizard.stamina = stamina_now
	wizard.pen.drop()
	_claw_cool = 0.0
	_claw_in = -1.0
	WizardShow.dress(wizard)
	Fx.burst(wizard.get_parent(), wizard.center(), Color(0.55, 0.5, 0.7), 18, 160.0, 0.5, true)
	Sfx.cue("Wild Shape", "summon", wizard.center())


## The bear is gone: the wizard stands as they were, with the stamina they had.
func end() -> void:
	if not on:
		return
	on = false
	wizard.max_stamina = _kept_max
	wizard.stamina = minf(_kept_stamina, wizard.max_stamina)
	_claw_in = -1.0
	WizardShow.dress(wizard)
	Fx.burst(wizard.get_parent(), wizard.center(), Color(0.55, 0.5, 0.7), 18, 160.0, 0.5, true)


## The driving machine has changed shape: a likeness only dresses to match.
func follow(shown: bool) -> void:
	if on != shown:
		on = shown
		WizardShow.dress(wizard)


## A heal while a bear: the wizard under it is mended, and has it when the shape ends.
func mend(amount: int) -> void:
	_kept_max = minf(_kept_max + amount, Wizard.MAX_STAMINA)
	_kept_stamina = minf(_kept_stamina + amount, _kept_max)


## What a werebear's frame does: a click of the left button swipes, a swipe lands a moment after it
## begins.
## The bear's claw timers, as plain values for a snapshot (WizardState). Its shape is in the
## snapshot as bear_on.
func timers() -> Dictionary:
	return {
		"kept_stamina": _kept_stamina,
		"kept_max": _kept_max,
		"claw_cool": _claw_cool,
		"claw_in": _claw_in,
		"was_left": _was_left
	}


## Sets the timers back to what timers() gave.
func set_timers(t: Dictionary) -> void:
	_kept_stamina = t["kept_stamina"]
	_kept_max = t["kept_max"]
	_claw_cool = t["claw_cool"]
	_claw_in = t["claw_in"]
	_was_left = t["was_left"]


func tick(delta: float) -> void:
	_claw_cool -= delta
	if WizardStatus.stops_swing(wizard):
		_claw_in = -1.0
	if _claw_in >= 0.0:
		_claw_in -= delta
		if _claw_in < 0.0:
			_land()
	var left := wizard.pad.held(SpellData.LEFT)
	if left and not _was_left:
		claw()
	_was_left = left


## True while it is up on its hind legs for a swipe: it cannot walk, turn or jump until it is down
## on all fours.
func reared() -> bool:
	return on and _claw_cool > 0.0


## A swipe of the claws, which is asked for on the pad with a click of the left button.
func claw() -> void:
	if not on or wizard.dead or wizard.fainted or wizard.is_frozen() or _claw_cool > 0.0:
		return
	_claw_cool = CLAW_COOLDOWN
	_claw_in = CLAW_DELAY
	WizardShow.rear_up(wizard, CLAW_COOLDOWN)


## The claws reach whoever is in front of the wizard, close enough, and in the open.
func _land() -> void:
	if wizard.replaying:
		return  # (a replay plays no sound or particles, and nothing but the server deals the blow)
	var tree := wizard.get_tree()
	for body in SpellTargets.all(tree):
		if body == wizard:
			continue
		var at := SpellTargets.center_of(body)
		var to := at - wizard.center()
		if absf(to.x) > CLAW_REACH + 20.0 or absf(to.y) > HEIGHT or to.x * wizard.facing < -10.0:
			continue
		if SpellTargets.sight_blocked(tree, wizard.center(), at, wizard):
			continue
		if SpellTargets.decides():
			Blows.land(body, CLAW_DAMAGE, wizard)
		Sfx.cue("Wild Shape", "hurt", at, 3.0)  # only a swipe that lands is heard
		Fx.burst(wizard.get_parent(), at, Color(0.9, 0.25, 0.3), 6, 120.0, 0.3, true)
