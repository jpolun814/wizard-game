class_name Updraft
extends Node2D

## Updraft: a column of rising air that stands where it was drawn for the rest of the world. Anyone
## who walks into it is carried up, and
## the wind lets go of them at the top. Any number can be raised.

const STREAKS := 7
# the spell's level when cast (SpellCast.add sets it)
var level := 1
var lift: Dictionary = {}
var width := 0.0
var height := 0.0

# gusts of the same pale wind as a Gust and a Push, climbing the column
var _streaks: Array[AnimatedSprite2D] = []


func _ready() -> void:
	lift = Motion.of_level("Updraft", "lift", level)
	width = lift["wide"]
	height = lift["high"]
	add_to_group("lasting")
	add_to_group("updrafts")
	add_to_group("touchers")
	global_position = SpellTargets.drawn_ground(get_world_2d(), global_position)
	z_index = 2
	for i in STREAKS:
		var gust := PixelFx.sprite("wind_bolt", 14.0)
		gust.rotation = -PI * 0.5  # the wind stands on end
		gust.frame = i
		add_child(gust)
		_streaks.append(gust)
	Sfx.cue("Updraft", "whirl", global_position, -14.0)
	Fx.smoke(get_parent(), global_position, Color(0.85, 0.9, 0.95, 0.5), 5, 24.0, 40.0)


func _physics_process(delta: float) -> void:
	for i in _streaks.size():
		var rise := fmod(Time.get_ticks_msec() * 0.00035 * height + i * height / STREAKS, height)
		_streaks[i].position = Vector2(((i * 37) % int(width * 0.8)) - width * 0.4, -rise)
		_streaks[i].modulate = Color(SpellData.SCHOOL_COLORS["Air"], 0.8 * (1.0 - rise / height))
	for body: Node2D in SpellTargets.all(get_tree()):
		if not _holds(body):
			continue
		if body is Wizard and body.is_likeness() and not WizardNet.is_mine(body):
			continue  # the machine that plays them lifts them
		if body is Wizard:
			continue  # (a wizard is lifted by WizardStep, on every tick: see touch)
		body.velocity.y = Motion.lifted(lift, body.velocity.y, delta)


## The lift on a wizard in the column (the group "touchers"): a person's machine asks again for
## every tick it plays over, since this node does not run in a replay.
func touch(body: Wizard) -> void:
	if body.is_likeness() and not WizardNet.is_mine(body):
		return  # (the machine that plays them lifts them)
	if _holds(body):
		body.velocity.y = Motion.lifted(lift, body.velocity.y, WizardPredict.DELTA)
		WizardMotion.free_from_ground(body)


## True for a body standing in the column.
func _holds(body: Node2D) -> bool:
	var at := SpellTargets.center_of(body) - global_position
	return absf(at.x) <= width * 0.5 and at.y <= 30.0 and at.y >= -height


func danger_at(_point: Vector2) -> bool:
	return false


## Rewind: nothing it reads changes (its place and reach are fixed).


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray([])
