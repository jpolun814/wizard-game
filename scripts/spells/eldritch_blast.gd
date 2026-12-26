class_name EldritchBlast
extends Node2D

## Eldritch Blast: a beam of crackling dark energy that leaves the caster along the arrow and
## strikes the first thing in its way at once. Ground and stone
## stop it; it reaches only so far. It is not a shot that can be turned or dodged once loosed: the
## cover to take is a wall, or the distance.

const RANGE := 640.0
const HARM := 16
const THICK := 12.0        # the solid part of its picture, across (beam_segments.png)
const COLOR := Color("#9a6ad0")

var caster: Wizard
var aim := 0.0

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var harm := HARM  # grown with the level in _ready


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self




func _ready() -> void:
	harm = roundi(Spell.grown_for("Eldritch Blast", "harm", HARM, level))
	var from := global_position  # (where the cast says it leaves the staff: see SpellCast.from_hand)
	var beam := Beam.from(self, Vector2.from_angle(aim), RANGE, THICK,
		SpellTargets.still_here(caster) as Wizard)
	var target := beam.struck
	var tip := beam.tip
	_show_beam(from, tip)
	if target != null:
		SpellTargets.hurt(target, harm, "Shadow", false, false, self)
		Fx.burst(get_parent(), tip, COLOR, 14, 160.0, 0.4, true)
		Fx.impact(get_parent(), tip, COLOR, 36.0)
	else:
		Fx.burst(get_parent(), tip, COLOR, 6, 80.0, 0.3, true)
	Sfx.cue("Eldritch Blast", "blast", from, -2.0)
	get_tree().create_timer(0.5).timeout.connect(queue_free)


## The beam: a rope of dark energy, drawn for the game, laid from the staff to where it struck, with
## a glow at its start.
func _show_beam(from: Vector2, tip: Vector2) -> void:
	BoltLine.lay(get_parent(), from, tip, BoltLine.BEAMS, 0.4)
	Fx.pop(get_parent(), from, "circle_05", COLOR, 40.0, 0.25, 1.4)


func danger_at(_point: Vector2) -> bool:
	return false
