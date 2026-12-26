class_name Earthquake
extends Node

## An earthquake that shakes the whole arena for several seconds. The screen shakes harder than a
## blow shakes it (GameCamera.QUAKE_GAIN), and everything on the ground is
## knocked from side to side on a beat. While it lasts, strokes drawn on the ground are nudged by
## the same shake as the screen, and ranged enemies aim wide.

const SECONDS := 6.0
const BEAT := 0.4
const KNOCK := 160.0
const AIM_DEGREES := 6.0
const QUAKE_BLOW := 12.0     # what each beat takes off it
const WALLS_FALL_AT := 1.0   # seconds in, when the walls raised anywhere in the world come down

var caster: Wizard  # who cast it
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var knock := KNOCK  # grown with the level in _ready
var _age := 0.0
var _beat := 0.0
var _side := 1.0
var _walls_fallen := false
# the knock it gave a person's own wizard, by the tick of theirs it came on (see touch)
var _knocked := {}

func _ready() -> void:
	knock = Spell.grown_for("Earthquake", "knock", KNOCK, level)
	add_to_group("earthquakes")
	add_to_group("timed")
	add_to_group("touchers")
	GameCamera.shake_scene(get_tree(), 0.6)
	Sfx.cue("Earthquake", "rumble", null, 0.0)


## True while an earthquake is shaking the ground.
static func is_shaking(tree: SceneTree) -> bool:
	return tree.get_first_node_in_group("earthquakes") != null


## A beat's knock on a person's own wizard in a replay (the group "touchers"): this node does not
## run there, so the knock it gave on a tick of theirs is given again on that tick.
func touch(body: Wizard) -> void:
	var tick := body.input_tick - body.replay_back
	if body.replaying and _knocked.has(tick):
		body.push(Vector2(_knocked[tick], 0.0))


func _physics_process(delta: float) -> void:
	_age += delta
	_beat -= delta
	GameCamera.shake_scene(get_tree(), 0.05)
	if not _walls_fallen and _age >= WALLS_FALL_AT:
		# the whole world shakes, so a slab of stone raised on any of it comes down, wherever it stands
		_walls_fallen = true
		for wall: StoneWall in get_tree().get_nodes_in_group("walls"):
			if not wall.is_queued_for_deletion():
				wall.crumble()
	if _beat <= 0.0:
		_beat = BEAT
		_side = -_side
		for mob in get_tree().get_nodes_in_group("mobs"):
			if not mob.is_dead():
				mob.knock_back(Vector2(_side * knock, 0.0))
		# the whole world shakes: a wall of brick is worn down wherever it stands
		for thing in get_tree().get_nodes_in_group("breakables"):
			if thing is RockWall:
				thing.take_blow_near(thing.covers_center(), QUAKE_BLOW)
		for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
			if not wizard.dead and wizard.is_on_floor():
				wizard.push(Vector2(_side * knock, 0.0))
				if WizardNet.is_mine(wizard):
					_knocked[wizard.input_tick] = _side * knock
					_knocked.erase(wizard.input_tick - WizardPredict.KEPT)
	if _age >= SECONDS:
		queue_free()


## Rewind: its own record (`_knocked`) says on which ticks it knocked.


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_beat", "_side", "_walls_fallen"])
