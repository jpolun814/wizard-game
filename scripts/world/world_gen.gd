class_name WorldGen
extends RefCounted

## A world's tiles and ways, made from its seed. Nothing here touches the scene tree, so the
## loading screen and the opening can have it made on a thread while they go on drawing.

var seed_value: int
var biome: String
var halls: bool
var size: Vector2i
## What WorldBuilder made and the map of the ways over it, once it is done.
var built := {}
var nav: WorldNav
## The outlines of the rock and of the castle stone, traced along with the rest (see Contour):
## {"rock": [...], "stone": [...]}.
var outlines := {}

var _task := -1


## `plan` is the match's plan for the world (see MatchState.plan).
func _init(from_seed: int, plan: Dictionary) -> void:
	seed_value = from_seed
	biome = plan["biome"]
	halls = plan["caves"]
	size = Vector2i(plan["width"], MatchState.HEIGHT)


## True when this is the world a seed and a plan ask for.
func matches(from_seed: int, plan: Dictionary) -> bool:
	return (seed_value == from_seed and biome == plan["biome"] and halls == plan["caves"]
		and size == Vector2i(plan["width"], MatchState.HEIGHT))


## Makes it on a worker thread.
func start() -> void:
	_task = WorkerThreadPool.add_task(run, true, "world generation")  # (waited for: high)


## False while a worker thread is still at it.
func done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


## Waits for the worker thread, which every task needs to be freed.
func wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Makes it here and now.
func run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	built = WorldBuilder.make(rng, biome, halls, size)
	var shut := WorldBuilder.shut(built)
	var spawns: Array[Vector2i] = built["spawns"]
	nav = WorldNav.new()
	nav.build(shut["cells"], built["size"].y, shut["barred"], spawns[0], shut["climbs"],
		spawns.slice(1))
	say_ground(nav, shut, built["size"].y)
	if halls:
		built["graph"].surface["cave_spots"] = CaveSpots.find(built, nav)
	# what the first brain and the caster would otherwise load as the world is built
	var bindings := SpellData.bindings()
	for mask: int in bindings:
		GestureLibrary.recognizer(bindings[mask].keys())
	outlines = {"rock": Contour.trace(built["cells"], false),
		"stone": Contour.trace(built["cells"], true)}


## The ground as it is, for the AI wizards' working out of ways (WorldNav.ground): what bars the
## way bars it. `shut` is what the map of the ways was made from (WorldBuilder.shut), with whatever
## has been dug out of it since: the two maps are of the same ground.
static func say_ground(ways: WorldNav, shut: Dictionary, depth: int) -> void:
	ways.ground_is(shut["cells"], depth, {}, shut["climbs"])
	# built now, while the world is made: the first look at a way over spells built it in play (about
	# 40 ms, one hitch)
	ways.ground()
