class_name Dice
extends RefCounted

## Everything left to chance comes from the world's seed (the owner, 2026-11-25). Nothing in the game calls `randf()`, `randi()`, `pick_random()` or `shuffle()` of its own
## (tests/unit/dice_test.gd): it takes its dice from here.
##
##   (each match owns one Dice, `state.dice`, and everything in it asks `Dice.at(node)`)
##   Dice.of([who, what...])  dice of their own for one thing in the world (a creature, a volcano, a brain): the same seed and the same thing throw the same, whatever else has thrown
##   Dice.branch()            dice of their own for what a spell makes; they come from the cast (who cast it, and their how-manieth it is), so every machine of a match has the same
##   wizard.dice()            what befalls one wizard
##   Dice.looks               what is only seen or heard. How often these are thrown follows the frames, so nothing that touches the play may use them
##   Dice.fresh()             a new number that no seed decides: only to choose a seed, or for what a person asks to be picked for them
##
## The dice of one thing do not hang on another's, or a spark more on a slow machine would change who is hit.

var seed_value := 0   # the seed of the world (or of the room) that is now
var begun := 0        # how many places have begun, so that what keeps dice knows when they are of a place that is gone
var _cast := Dice._any()
static var salt := OS.get_environment("WIZARD_SEED").to_int()  # 0 in a game; a test's runs are told apart by it (see SteadyRun)
static var looks := _any()
static var _fresh := _any()


## A world, or a room, begins: from here on everything is thrown from its seed.
func begin(world_seed: int) -> void:
	seed_value = world_seed
	begun += 1
	looks = of(["looks"])  # (what is only seen or heard is one stream for the whole process: nothing that touches the play reads it)
	_cast = of(["cast"])
	seed(hash([salt, seed_value]))  # (the engine's own particles and sounds throw the global dice)


func of(thing: Array) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([salt, seed_value, thing])
	return dice


## The luck of one cast of one wizard, which is sent to every machine with it.
func luck_of(wizard_name: String, cast_number: int) -> int:
	return hash([salt, seed_value, "cast", wizard_name, cast_number])


## What is made from now on is made by a cast with this luck.
func cast(luck: int) -> void:
	_cast.seed = luck


func branch() -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = _cast.randi()
	return dice


static func fresh() -> int:
	return _fresh.randi()


## For a test: everything is thrown anew from this number (with the world's seed, when one begins).
## A match already in play (`in_play`) begins its throws over again as well.
static func reset(number: int, in_play: Dice = null) -> void:
	salt = number
	if in_play != null:
		in_play.begin(in_play.seed_value)
	else:
		looks = Dice.new().of(["looks"])
	_fresh.seed = hash([salt, "fresh"])


## The dice of the match the node is in (through the world it stands in), or, for a node standing in none, blank ones that are thrown away.
static func at(node: Node) -> Dice:
	var arena := Arena.of(node)
	if arena == null:
		return Dice.new()
	arena.hold_state()
	return arena.state.dice


static func _any() -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	if OS.get_environment("WIZARD_SEED") != "":  # a steady run comes out the same every time
		dice.seed = hash(OS.get_environment("WIZARD_SEED").to_int())
	else:
		dice.randomize()
	return dice
