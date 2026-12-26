class_name TestWorlds
extends RefCounted

## The worlds of a match under a host of the test's own, for tests that need a built world.

const WORLD_SCENE := "res://scenes/world.tscn"

## The wizards' atlases of the worlds built so far, held so the next test's world does not read them
## from disk again: the engine lets go of a picture when the last world wearing it is freed.
static var _worn := {}


## A host whose match begins in a small world, always the same one. No match is recorded while it
## stands, and the recorder is as it was once it is gone.
static func host(owner: Node) -> MatchHost:
	var was := MatchRecorder.silent
	MatchRecorder.silent = true
	Dice.reset(5)
	var out := MatchHost.new()
	out.tree_exiting.connect(func() -> void: MatchRecorder.silent = was)
	owner.add_child(out)
	out.state.arrive_by_portal = false
	out.state.random_start = false
	out.state.width_scale = 0.35
	out.state.next_seed = 11
	return out


## The world a collapse of this one leads to, as the stage and biome asked for.
static func next(under: MatchHost, from: World, stage: int, biome: String) -> World:
	var vitals: Array[Dictionary] = []
	for seat: Wizard in from.seats:
		if seat == from.player:
			vitals.append({"alive": not seat.dead, "max": seat.max_stamina, "stamina": seat.stamina})
		elif is_instance_valid(seat) and not seat.dead:
			vitals.append({"alive": true, "max": seat.max_stamina, "stamina": seat.stamina})
		else:
			vitals.append({"alive": false})
	var state := under.state
	state.stage = stage - 1
	state.next_seed = state.advance(from.ledgers, vitals, Incantation.seed_count())
	state.forced_biome = biome
	under.go(WORLD_SCENE)
	return await built(under, from)


## The world being built, once it stands, with its AI wizards idle. Null when none comes.
static func built(under: MatchHost, previous: World = null) -> World:
	var tree := under.get_tree()
	for _i in 120:
		await tree.process_frame
		if under.current is World and under.current != previous:
			var world: World = under.current
			for rival: Wizard in world.rivals:
				if is_instance_valid(rival) and rival.brain != null:
					rival.brain.dormant = true
			for _k in 2:
				await tree.physics_frame
			for seat: Wizard in world.seats:
				if is_instance_valid(seat):
					hold_art(seat)
			return world
	return null


## Holds the atlases this wizard wears (see _worn).
static func hold_art(wizard: Wizard) -> void:
	for path in PartFrames.files(wizard.look):
		if not _worn.has(path):
			_worn[path] = load(path)
