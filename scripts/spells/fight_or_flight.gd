class_name FightOrFlight
extends Node2D

## Fight or Flight: the blood of whoever is under the sign is stirred, one way or the other, by
## chance. Half the time they fight: for a few
## seconds they cast spells at random, as many as they can pay for, and cannot cast the ones they
## would choose. The other half they flee: for
## the same few seconds they cannot move toward the one who cast it. Each spell they cast costs what
## it costs.
## Whichever it is, it is decided with the cast's own throw of the dice, so every machine of a
## network game sees the same.

const REACH := 90.0      # how close to the middle of the sign someone must be to be caught
const SECONDS := 6.0     # how long it holds
const CAST_EVERY := 0.8  # seconds between the spells of someone who fights
const FIGHT := Color("#ff3a3a")
const FLIGHT := Color("#d8ecff")
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var seconds := SECONDS  # grown with the level in _ready
# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var dice: RandomNumberGenerator
var target: Wizard
var caster: Wizard
var fights := false
# where its dice have got to: a copy made late throws on from there, not from the cast's seed
var _dice_state: int:
	get:
		return dice.state
	set(value):
		dice.state = value
var _age := 0.0
var _until_cast := 0.4


## Whoever is closest to a point, if they are near enough to be under the sign.
static func nearest_under(tree: SceneTree, point: Vector2) -> Wizard:
	return SpellTargets.nearest_to(SpellTargets.wizards(tree), point, REACH) as Wizard


func _ready() -> void:
	seconds = Spell.grown_for("Fight or Flight", "seconds", SECONDS, level)
	add_to_group("lasting")
	fights = dice.randf() < 0.5
	var color := FIGHT if fights else FLIGHT
	Fx.burst(get_parent(), target.center(), color, 18, 160.0, 0.5, true)
	Fx.impact(get_parent(), target.center(), color, 50.0)
	Sfx.cue("Fight or Flight", "heartbeat", target.center(), -2.0)
	if target.is_likeness():
		return  # the machine that plays them does the rest
	if fights:
		target.rage_time = seconds
	else:
		target.afraid_of = caster
		target.fear_time = seconds


func _physics_process(delta: float) -> void:
	_age += delta
	if not is_instance_valid(target) or target.dead or _age >= seconds:
		queue_free()
		return
	# (a cure takes the confusion off, and the casting goes with it; the machine that plays a wizard is
	# the one that knows)
	if fights and not target.is_likeness() and target.rage_time <= 0.0:
		queue_free()
		return
	global_position = target.center() + Vector2(0.0, -46.0)
	if fights and not target.is_likeness():
		_until_cast -= delta
		if _until_cast <= 0.0:
			_until_cast = CAST_EVERY
			_cast_at_random()


## One spell from those the wizard knows, drawn at random and a little way off from them, as a
## frenzied hand would. It is paid for like any.
func _cast_at_random() -> void:
	if target.is_frozen() or target.fainted or target.silenced():
		return
	var known: Array[Spell] = []
	for spell: Spell in SpellData.spells.values():
		if (spell.spell_name != "Fight or Flight" and target.ledger.knows_spell(spell.spell_name)
				and target.stamina >= spell.cost):
			known.append(spell)
	if known.is_empty():
		return
	var pick: Spell = known[dice.randi() % known.size()]
	var shape := GestureTemplates.preview_points(pick.gesture)
	if shape.size() < 2:
		return
	var low := shape[0]
	var high := shape[0]
	for point in shape:
		low = low.min(point)
		high = high.max(point)
	var middle := (low + high) * 0.5
	var flip := -1.0 if dice.randf() < 0.5 else 1.0
	var at := target.center() + Vector2(dice.randf_range(60.0, 220.0) * flip,
		dice.randf_range(-70.0, 10.0))
	var stroke := PackedVector2Array()
	for point in shape:
		stroke.append(at + Vector2((point.x - middle.x) * flip, point.y - middle.y))
	var hand := WizardHand.ensure_caster(target)
	hand.anchor = target.center()
	hand.cast_stroke(pick.buttons, stroke)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_until_cast", "fights", "_dice_state"])
