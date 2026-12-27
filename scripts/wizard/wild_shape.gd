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
const CLAW_DELAY := 4.0 / 12.0     # the paw lands this long after the bear starts to rear up
# the frames of "release" (bear.py) that draw the slash: the paw comes down through them
const CLAW_FIRST := 4
const CLAW_FRAMES := 3
const PICTURES := "res://art/chars/bear"

static var speed := Motion.number("Wild Shape", "body", "pace")    # how much faster a bear runs
var on: bool = false  # the wizard has taken the shape of a bear
var wizard: Wizard
# what stamina and most stamina the wizard had before, which they have again when the shape is gone
var _kept_stamina := 0.0
var _kept_max := 0.0
var _claw_cool := 0.0
# time until a swipe that has begun lands; below zero it is coming down, until the slash is gone
var _claw_in := -1.0
var _claw_struck: Array[int] = []  # whom this swipe has struck, each once
var _was_left := false  # the left button was down the last frame (a swipe is a click)


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## What one frame of a swipe strikes with: all that is drawn ahead of the bear's middle, its paw and
## the slash behind it.
static func blow(frame: int, facing: float) -> Drawn:
	return _drawn([frame], facing)


## All that a whole swipe passes through: what one who weighs a swipe asks of.
static func swing(facing: float) -> Drawn:
	return _drawn(range(CLAW_FIRST, CLAW_FIRST + CLAW_FRAMES), facing)


static func _drawn(frames: Array, facing: float) -> Drawn:
	var sheet := CharFrames.build(PICTURES, Wizard.ANIMATIONS)
	var pictures: Array[Texture2D] = []
	for frame: int in frames:
		pictures.append(sheet.get_frame_texture("release", frame))
	var corner := WizardShow.frame_offset("bear") - pictures[0].get_size() * 0.5
	return Drawn.of(pictures, corner, facing, true)


## The wizard becomes a bear.
## The bear's stamina: `stamina_now` is the cast's grown value (STAMINA at level 1).
func begin(stamina_now := STAMINA) -> void:
	if on or wizard.dead or wizard.is_likeness():
		return
	wizard.golem.end()
	# (the cast was refused already where there is no room: see SpellLimits)
	var spot := FormBody.room(wizard, FormBody.BEAR)
	if spot == Vector2.INF:
		return
	wizard.global_position = spot
	on = true
	_kept_stamina = wizard.stamina
	_kept_max = wizard.max_stamina
	wizard.max_stamina = stamina_now
	wizard.stamina = stamina_now
	wizard.pen.drop()
	_claw_cool = 0.0
	_claw_in = -1.0
	FormBody.fit(wizard)
	WizardShow.dress(wizard)
	Fx.burst(wizard.get_parent(), wizard.center(), Color(0.55, 0.5, 0.7), 18, 160.0, 0.5, true)
	Sfx.cue("Wild Shape", "summon", wizard.center())


## The bear is gone: the wizard stands as they were, with the stamina they had. `later` is for a
## blow or a spell that ends it from inside a physics callback, where the engine changes no shape.
func end(later := false) -> void:
	if not on:
		return
	on = false
	wizard.max_stamina = _kept_max
	wizard.stamina = minf(_kept_stamina, wizard.max_stamina)
	_claw_in = -1.0
	if later:
		FormBody.shrink.call_deferred(wizard, FormBody.BEAR)
	else:
		FormBody.shrink(wizard, FormBody.BEAR)
	WizardShow.dress(wizard)
	Fx.burst(wizard.get_parent(), wizard.center(), Color(0.55, 0.5, 0.7), 18, 160.0, 0.5, true)


## The driving machine has changed shape: a likeness only dresses to match.
func follow(shown: bool) -> void:
	if on != shown:
		on = shown
		FormBody.fit(wizard)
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
	FormBody.fit(wizard)


func tick(delta: float) -> void:
	_claw_cool -= delta
	if WizardStatus.stops_swing(wizard):
		_claw_in = -1.0
	var sweep := CLAW_FRAMES / _claw_fps()
	if _claw_in > -sweep:
		_claw_in -= delta
		if _claw_in < 0.0 and _claw_in > -sweep:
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
	_claw_struck.clear()
	WizardShow.rear_up(wizard, CLAW_COOLDOWN)


static func _claw_fps() -> float:
	return CharFrames.build(PICTURES, Wizard.ANIMATIONS).get_animation_speed("release")


## The claws cut whoever the frame now shown meets, seen or not, and whom they have not cut already.
func _land() -> void:
	if wizard.replaying:
		return  # (a replay plays no sound or particles, and nothing but the server deals the blow)
	var shown := floori(maxf(-_claw_in, 0.0) * _claw_fps() + 0.001)
	var frame := CLAW_FIRST + mini(shown, CLAW_FRAMES - 1)
	for body in Fist.struck(wizard, blow(frame, wizard.facing)):
		if body.get_instance_id() in _claw_struck:
			continue
		_claw_struck.append(body.get_instance_id())
		var at := SpellTargets.center_of(body)
		if SpellTargets.decides():
			Blows.land(body, CLAW_DAMAGE, wizard)
		Sfx.cue("Wild Shape", "hurt", at, 3.0)  # only a swipe that lands is heard
		Fx.burst(wizard.get_parent(), at, Color(0.9, 0.25, 0.3), 6, 120.0, 0.3, true)
