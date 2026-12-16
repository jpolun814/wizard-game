class_name Punch
extends RefCounted

## A punch (the P key): a blow with the bare fist, the weapon put away, for no stamina. It is weak
## on purpose: it does a little harm when nothing else can be done, and
## it is held back by a cooldown of its own. It is not a spell, so it does not use the safety that
## follows a hit (a punch starts none, and one is not stopped
## by it), which is how a punch and a spell can both land together. Reached as `wizard.punch`.

const DAMAGE := 1
const COOLDOWN := 0.25
const REACH := 46.0       # from the middle of the body, to the front
const HEIGHT := 50.0      # how far above or below the middle of the body it still reaches
const DELAY := 0.08       # the blow lands this long after the swing begins

var wizard: Wizard
var _cool := 0.0
var _land_in := -1.0   # time until a swing that has begun lands


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## What a frame does: a press of the punch key (the record's punch edge, whoever's hand it is)
## swings, and a swing lands a moment after it begins.
## The punch's timers, as plain values for a snapshot (WizardState).
func timers() -> Dictionary:
	return {
		"cool": _cool,
		"land_in": _land_in
	}


## Sets the timers back to what timers() gave.
func set_timers(t: Dictionary) -> void:
	_cool = t["cool"]
	_land_in = t["land_in"]


func tick(delta: float) -> void:
	_cool -= delta
	if _land_in >= 0.0:
		_land_in -= delta
		if _land_in < 0.0:
			_land()
	if wizard.pad.punches():
		swing()


## Whether another swing may begin.
func rested() -> bool:
	return _cool <= 0.0


## A swing, which is asked for on the pad (a person's P, a brain within reach of a rival).
func swing() -> bool:
	if (wizard.dead or wizard.fainted or wizard.asleep or wizard.is_frozen() or wizard.bear.on
			or wizard.golem.on or wizard.casting or _cool > 0.0):
		return false
	_cool = COOLDOWN
	_land_in = DELAY
	WizardShow.show_punch(wizard)
	Sfx.cue("punch", "swing", wizard.global_position, -8.0)
	return true


## The blow reaches whoever is in front of the wizard, close enough, and in the open.
func _land() -> void:
	var tree := wizard.get_tree()
	for body in SpellTargets.all(tree):
		if body == wizard or not SpellTargets.affects(body):
			continue
		var at := SpellTargets.center_of(body)
		var to := at - wizard.center()
		if absf(to.x) > REACH + 14.0 or absf(to.y) > HEIGHT or to.x * wizard.facing < -6.0:
			continue
		if SpellTargets.sight_blocked(tree, wizard.center(), at):
			continue
		MatchStats.of(wizard).strike(wizard)
		if body.is_in_group("wizards"):
			# (false: no safety follows it, and none stops it)
			body.take_damage(DAMAGE, false, false, null, wizard)
		else:
			body.take_damage(DAMAGE, "", false, wizard)
		MatchStats.of(wizard).strike(null)
		Sfx.cue("punch", "hit", at, -4.0)
		Fx.burst(wizard.get_parent(), at, Color(0.9, 0.85, 0.8), 4, 90.0, 0.2, true)
