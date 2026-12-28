class_name CastSpawn
extends Node

## How a cast reaches the machines of people the dedicated server plays for: one spawned node per
## cast (Godot's MultiplayerSpawner; docs: classes/class_multiplayerspawner in the 4.7 manual).
## The server spawns it; every machine runs the same recipe from the same data (`_make`), so the
## picture is the spell's own; the node owns what the recipe made, and when the server's spell is
## over it frees the node, which ends the copies on every machine (`_on_despawned`). A machine that
## is not the server has no way to spawn one, so a forged cast has nothing to arrive by. Only the
## machines that were in the scene when the cast was made are sent it (a `CastNode`'s visibility),
## so a machine arriving later is not shown old spells starting over. Which of them is decided by
## `Interest.audience`: a spell only its caster sees goes to the caster alone, a passing one to the
## people it can reach.

# the groups of nodes that are played forward when they arrive late (see _catch_up): what they do to
# a walk each tick (touchers, pullers) and what happens to a person at a moment they decide (timed)
const CATCHING_UP := ["touchers", "pullers", "timed"]

const PREDICTION_TICKS := 150  # a cast made ahead that the server has not answered goes after this
const PREDICTION_MATCH := 2  # ticks the server's cast may be from the tick it was made ahead on

var arena: Arena
var _spawner := MultiplayerSpawner.new()
var _holder := Node.new()
# the person's casts made here ahead of the server:
# {"spell", "tick", "number", "luck", "went", "made", "origin"}
var _predicted: Array[Dictionary] = []


func _init(owner_arena: Arena) -> void:
	arena = owner_arena
	name = &"CastSpawn"
	_holder.name = &"Casts"
	_spawner.name = &"Spawner"
	_spawner.spawn_function = _make
	add_child(_holder)
	add_child(_spawner)
	_spawner.spawn_path = NodePath("../Casts")
	_spawner.despawned.connect(_on_despawned)


## The server makes a cast, here and on the machines that are in this scene.
func spawn_cast(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	wizard: Wizard, luck: int) -> void:
	var heard := Net.interest.audience(arena, SpellData.spells.get(spell), origin, wizard.peer,
		Net.peers_here(), Net.interest.persons)
	# (how far along each person's own records the server was when it cast: see _catch_up)
	var then := {}
	for peer: int in Net.peers_here():
		then[peer] = record_tick(peer)
	_spawner.spawn([spell, targeting, origin, aim, info, String(wizard.name), luck, heard, then])


## On the server: the tick of this person's record that is being played now.
static func record_tick(peer: int) -> int:
	# (a cast made before this tick's records are taken is a record behind the count; tried
	# only when a record is waiting, and a flytrap under 5% loss was then 100 px, not 0)
	var queue := NetInput.queue_in(Net.queues, peer)
	var ahead := queue.taken_frame != Engine.get_physics_frames()
	return queue.applied + (1 if ahead else 0)


## The person's own cast, made here at once from their stroke, as the server will make it from the
## same records (Unreal's gameplay abilities predict the same way: the client acts with a key the
## server's answer carries back, and a refused one is undone; docs: FPredictionKey in the 4.27 API,
## and the GASDocumentation prediction chapter). The key is the spell and the tick of the record
## that
## made it: the server's cast says the tick it made it on (`then`), and `_make` takes this over.
func predict(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	wizard: Wizard, luck: int) -> void:
	wizard.made.erase(spell)
	arena.state.dice.cast(luck)
	info["ahead"] = true  # (not written down until the server has made it: see SpellSpawner)
	var before := wizard.casts_made
	arena.spawn_spell(spell, targeting, origin, aim, info, wizard)
	var made: Array = wizard.made.get(spell, [])
	for node: Variant in made:
		if is_instance_valid(node):
			# (a replay of ticks before this one must not be given what was made after them)
			(node as Node).set_meta(&"made_at", wizard.input_tick)
	# (a fire spell started under water fizzles: it was never counted)
	_predicted.append({"spell": spell, "tick": wizard.input_tick, "number": info.get("number", 0),
		"luck": luck, "went": wizard.casts_made > before, "made": made, "origin": origin})


## The server refused the stroke of this tick, whose cast would have had this number: the cast made
## here ahead of it ends, and the count of casts goes back, so the next cast has the server's luck.
## The ones made here after it were counted, and threw their dice, as if it had been cast, so they
## end too and the server's own are made here whole. It is known by its tick, or, where records
## were lost and the server ended the stroke later, by its number. Nothing ends when no cast was
## made ahead of it (the stroke was refused here as well, or meant nothing, or it was a chant).
func reject_predicted(tick: int, number: int) -> void:
	for entry: Dictionary in _predicted:
		var at := int(entry["tick"])
		if (absi(at - tick) <= PREDICTION_MATCH
				or (entry["number"] == number and at <= tick + PREDICTION_MATCH)):
			reject_after(at - 1)
			return


## The server dropped a stroke: every cast made ahead of a record it had not read is undone.
func reject_after(applied: int) -> void:
	for entry: Dictionary in _predicted.duplicate():
		if int(entry["tick"]) > applied:
			_predicted.erase(entry)
			_end_predicted(entry)


## The server's cast is not the one made here, so what it takes the place of ends before it is made:
## the cast made ahead under its number (the luck is thrown from the number), which the server ended
## on another tick, or read as another spell, when records were lost on the way; and any made ahead
## of a record the server is now past, which it never cast. Those made ahead after it still wait for
## their own answer. (Unity's netcode does the same: a predicted spawn that matches none of the
## server's is destroyed. docs: Netcode for Entities 1.5, manual/ghost-spawning)
func _end_overtaken(data: Array) -> void:
	var tick := _tick_here(data) + PREDICTION_MATCH
	for entry: Dictionary in _predicted.duplicate():
		if entry["luck"] == int(data[6]) or int(entry["tick"]) <= tick:
			_predicted.erase(entry)
			_end_predicted(entry)


## The tick of this machine's own records the server made a cast on.
static func _tick_here(data: Array) -> int:
	return int((data[8] as Dictionary).get(Net.my_id(), -1000))


func _end_predicted(entry: Dictionary) -> void:
	for node: Variant in entry["made"]:
		if not is_instance_valid(node) or (node as Node).is_queued_for_deletion():
			continue
		var thing: Node = node
		if thing.has_method(&"end"):
			thing.call(&"end")
		else:
			thing.queue_free()
		# (a freed node keeps its name to the end of the frame, and the server's own may be made in this
		# one: it would be renamed, and the server's word of it, which goes by name, would find nothing)
		if thing.is_queued_for_deletion() and thing.is_inside_tree():
			thing.get_parent().remove_child(thing)
	if arena.player != null and entry["went"]:
		arena.player.casts_made = maxi(arena.player.casts_made - 1, 0)


func _physics_process(_delta: float) -> void:
	while (not _predicted.is_empty()
			and Net.input_ticks - int(_predicted[0]["tick"]) > PREDICTION_TICKS):
		_end_predicted(_predicted.pop_front())


## The one cast made ahead that is the server's cast too: the same spell, on the tick it names, with
## the same luck. Nothing when there is none (the server's cast is then made here whole).
func _take_predicted(data: Array) -> Dictionary:
	if _predicted.is_empty() or arena.player == null:
		return {}
	var tick := _tick_here(data)
	for entry: Dictionary in _predicted:
		if (entry["spell"] == data[0] and entry["luck"] == int(data[6])
				and absi(int(entry["tick"]) - tick) <= PREDICTION_MATCH):
			_predicted.erase(entry)
			return entry
	return {}


## On the server: a person has come in after a cast whose things still stand. The spawner sends
## them the cast's node from now on, with nothing to run (see `_make`). Gives the node's name, or ""
## when they are not to be told of it.
func show_to(peer: int, data: Array, things: Array) -> String:
	var spell: Spell = SpellData.spells.get(data[0])
	if spell != null and spell.secret and peer != int(data[9]):
		return ""
	for cast: CastNode in _holder.get_children():
		for thing: Variant in things:
			if is_instance_valid(thing) and cast.made.has(thing):
				cast.show_to(peer)
				return String(cast.name)
	return ""


## On a machine that came in late: what it made again for a cast is that cast's, and ends with it.
func hold(spawned: String, made: Array) -> void:
	var cast := _holder.get_node_or_null(NodePath(spawned)) as CastNode
	if cast != null:
		cast.made = made


## Runs on every machine, the server included: the same recipe, once.
func _make(data: Array) -> Node:
	var cast := CastNode.new()
	cast.see(data[7])
	# (sent to one who came in after it: StandingCasts says what of it still stands)
	if not Net.is_host() and not (data[7] as Array).has(Net.my_id()):
		return cast
	var wizard := arena.get_node_or_null(NodePath(String(data[5]))) as Wizard
	var ahead := _take_predicted(data) if wizard == arena.player else {}
	if not ahead.is_empty():
		cast.made = ahead["made"]  # (made on this machine already, on the tick the server made it)
		if ahead["went"]:
			arena.spawner.note(String(data[0]), data[4], wizard)
		return cast
	if wizard != null and wizard == arena.player:
		_end_overtaken(data)
	if wizard != null:
		wizard.made.erase(String(data[0]))  # (a cast that fizzles makes nothing: not the last one's)
	arena.state.dice.cast(int(data[6]))
	if wizard != null:
		arena.spawn_spell(String(data[0]), String(data[1]), data[2], float(data[3]), data[4], wizard)
		cast.made = wizard.made.get(String(data[0]), [])
		_catch_up(cast.made, data[8])
	return cast


## On a person's machine the world runs ahead of the server by the records of theirs not yet
## answered (their wizard is that far ahead), and a cast that reaches them was made that long ago.
## What it does to a walk every tick (a slow, a pull) is played that many ticks forward at once, so
## it is at the same point as the server's when the person's prediction meets it (as in Unreal's
## networking, which advances a replicated object by the latency, and in netfox's rollback).
func _catch_up(made: Array, then: Dictionary) -> void:
	if Net.is_host() or arena.player == null:
		return
	# (the server cast when it had applied this many of this person's records, and the person has
	# played on from there: those are the ticks it is behind by. A cast is made in a wizard's own
	# step, after the record of the tick was taken, so the node first acts in the next tick, and the
	# count already holds the cast's tick. A node must not be made before the records are taken: the
	# sweep's offsets 0 and 1 differ by a tick for one made before and one made after)
	var late := maxi(Net.input_ticks - int(then.get(Net.my_id(), Net.input_ticks)), 0)
	for node: Node in made:
		if not is_instance_valid(node):
			continue
		if node.has_method(&"catch_up"):
			node.call(&"catch_up", late)  # (one that must not act on bodies while it runs ahead)
		elif CATCHING_UP.any(func(group: String) -> bool: return node.is_in_group(group)):
			for tick in late:
				node._physics_process(WizardPredict.DELTA)
				# a toucher's effect on a wizard is made by WizardStep on each tick, not in this node's
				# physics: so each late tick makes the touches here, as its physics did (issue #3)
				if node.is_in_group("touchers"):
					for wizard: Wizard in node.get_tree().get_nodes_in_group("wizards"):
						node.touch(wizard)


## Another machine's cast is over: what it made here ends too.
func _on_despawned(node: Node) -> void:
	if node is CastNode:
		(node as CastNode).end_made()
