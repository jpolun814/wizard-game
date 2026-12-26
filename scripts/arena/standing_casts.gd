class_name StandingCasts
extends Node

## What spells have left standing, for a machine that comes into the scene after they were cast
## (#350). A thing a spell makes stands for a latecomer if its script says so: `standing()` names
## what of it has changed since it was made, and `show_standing(state)`, where it has one, shows it
## as that says. Each machine keeps the casts of such things. When it hears that someone has come in
## it tells them the casts it drives, and how their things are now (`_is_mine_to_tell`). There the
## recipe is run again, quietly and with nothing written down or paid, and each thing is set as it
## is here. It is a child of the arena, so its messages find the same place everywhere.
##
## Burning ground stands too, though no cast made it as it is (lit oil, a lava ball): each patch is
## told as itself.
##
## Under the dedicated server the spawner sends the cast itself (see CastSpawn), and only the state
## of its things is said here.

var _arena: Arena
# {"data": [spell, targeting, origin, aim, info, wizard name, level, number, luck, their peer],
#  "things": [the nodes], "born": [where each was made]}
var _casts: Array[Dictionary] = []
var _told: Array[int] = []  # the machines here that have been told what stands
var _water_from := 0  # the machine whose word of the water has been taken, or 0


func _init(owner_arena: Arena) -> void:
	_arena = owner_arena
	name = &"Standing"


## Keeps a cast that was just made here, if anything it made stands. `info` is as the recipe got it.
func keep(c: SpellCast, info: Dictionary, made: Array) -> void:
	var things: Array = []
	var born: Array = []
	for node: Node in made:
		if _stands(node) and not node.is_queued_for_deletion():
			things.append(node)
			born.append((node as Node2D).global_position if node is Node2D else Vector2.ZERO)
	_prune()
	if things.is_empty():
		return
	_casts.append({"data": [c.spell, c.targeting, c.origin, c.aim, info, c.caster_name, c.level,
		c.number, _arena.state.dice.luck, c.caster.get_multiplayer_authority()],
		"things": things, "born": born})


## The people in this scene have changed: the ones newly here are told what stands.
func peers_changed() -> void:
	if not Net.online():
		return
	var here := Net.peers_here()
	for peer: int in here:
		if not _told.has(peer):
			_told.append(peer)
			_arena.terrain().tell_digs(peer)  # (before what stands on the ground)
			_tell(peer)
	for peer: int in _told.duplicate():
		if not here.has(peer):
			_told.erase(peer)


static func _stands(node: Node) -> bool:
	return node is Mob or node.has_method(&"standing")


## One who left and came back counts their casts from the start again, and what they cast next
## would take the name of a thing still standing: the count goes on from it.
static func _count_past(wizard: Wizard, number: int) -> void:
	if wizard != null:
		wizard.casts_made = maxi(wizard.casts_made, number)


func _prune() -> void:
	_casts = _casts.filter(func(cast: Dictionary) -> bool:
		return (cast["things"] as Array).any(_is_there))


static func _is_there(thing: Variant) -> bool:
	return is_instance_valid(thing) and not (thing as Node).is_queued_for_deletion()


## What is told of a cast that was kept: how each thing of it that stands is now. A body that is
## `dead` is kept (a shadow that has vanished is moved by the next cast of it), and nothing of it
## stands.
static func states_of(cast: Dictionary) -> Array:
	var states: Array = []
	for i: int in (cast["things"] as Array).size():
		var thing: Variant = cast["things"][i]
		if _is_there(thing) and not (thing is Wizard and (thing as Wizard).dead):
			states.append(state_of(thing, cast["born"][i]))
	return states


## What is told of the water spells have moved about.
func water() -> Array:
	return PondTelling.told(get_tree())


## The water another machine has, taken as burning ground is (see _left_burning).
@rpc("any_peer", "call_remote", "reliable")
func _poured(said: Array) -> void:
	hear_water(said, multiplayer.get_remote_sender_id())


## Every friend in the scene tells of its own water, and no two lie quite alike, so a puddle heard
## from two would be two puddles: one machine's word is taken, the first's.
func hear_water(said: Array, sender: int) -> void:
	if (Net.server_drives and sender != 1) or _water_from not in [sender, 0]:
		return
	_water_from = sender
	PondTelling.hear(_arena, said)


## What is told of the burning ground there is now.
func patches() -> Array:
	var states: Array = []
	for node: Node in get_tree().get_nodes_in_group("patches"):
		if _is_there(node):
			states.append(state_of(node, (node as Node2D).global_position))
	return states


func _tell(peer: int) -> void:
	_prune()
	if Net.server_drives and not Net.is_host():
		return
	var poured := water()  # (after the pits, which it lies in: see Arena._peers_changed)
	if not poured.is_empty():
		_poured.rpc_id(peer, poured)
	var burning := patches()
	if not burning.is_empty():
		_left_burning.rpc_id(peer, burning)
	for cast: Dictionary in _casts:  # (in the order they were cast: a shadow before what it casts)
		var data: Array = cast["data"]
		var states := states_of(cast)
		if states.is_empty():
			continue
		if Net.server_drives:
			if int(data[9]) == peer:  # (the server's copy of the one who came back counts anew too)
				_count_past(_arena.get_node_or_null(NodePath(String(data[5]))) as Wizard, int(data[7]))
			var spawned := _arena.casts.show_to(peer, data, cast["things"])
			if spawned != "":
				_made_before.rpc_id(peer, data, states, spawned)
		elif _is_mine_to_tell(int(data[9]), peer):
			_made_before.rpc_id(peer, data, states, "")


## Whether this machine tells a newcomer of a cast whose wizard this person drives: it is its own;
## or the newcomer's own, which they no longer have, having left and come back; or its driver is not
## in this scene (left the game, or away from the room), and then every machine that has it says it
## and the first word is taken.
func _is_mine_to_tell(authority: int, newcomer: int) -> bool:
	return (authority == multiplayer.get_unique_id() or authority == newcomer
		or not Net.is_here(authority))


## Whether a machine's word of a cast is taken. Under the dedicated server only the server's is, as
## what is made of a cast strikes. Between friends it is the host's, or its wizard's driver's, or,
## for this machine's own old cast or one whose driver is away, that of anyone who has it.
func _may_say(sender: int, authority: int) -> bool:
	if sender == 1 or Net.server_drives:
		return sender == 1
	return (sender == authority or authority == multiplayer.get_unique_id()
		or not Net.is_here(authority))


@rpc("any_peer", "call_remote", "reliable")
func _made_before(data: Array, states: Array, spawned: String) -> void:
	# (who drives the wizard is this machine's to say, where it has the wizard)
	var wizard := _arena.get_node_or_null(NodePath(String(data[5]))) as Wizard
	var authority := wizard.get_multiplayer_authority() if wizard != null else int(data[9])
	if not _may_say(multiplayer.get_remote_sender_id(), authority):
		return
	for cast: Dictionary in _casts:
		var had: Array = cast["data"]
		# (by where it was drawn too: one who came back counts their casts from the start again)
		if had[0] == data[0] and had[2] == data[2] and had[5] == data[5] and had[7] == data[7]:
			return  # (it was sent here as it was cast, or another has told it)
	var things := make(data, states)
	if spawned != "":
		_arena.casts.hold(spawned, things)


## The burning ground another machine has: each patch is made here as it is there, or, where this
## one has it already (told by another machine), is set so. Between friends any machine may say it,
## as with pits; under the dedicated server only the server.
@rpc("any_peer", "call_remote", "reliable")
func _left_burning(states: Array) -> void:
	if Net.server_drives and multiplayer.get_remote_sender_id() != 1:
		return
	for state: Dictionary in states:
		var at: Vector2 = state["at"]
		var patch: Hazard = null
		for node: Node in get_tree().get_nodes_in_group("patches"):
			if _is_there(node) and (node as Hazard).global_position.distance_to(at) < 1.0:
				patch = node
		if patch == null:
			patch = Hazard.lay(at, state["values"]["width"], state["values"]["_life"])
			_arena.add_child(patch)
		set_state(patch, state)


## Makes a cast that was made while this machine was away, and sets what it made as `states` say.
## Returns what stands of it.
func make(data: Array, states: Array) -> Array:
	var wizard := _arena.get_node_or_null(NodePath(String(data[5]))) as Wizard
	var info: Dictionary = (data[4] as Dictionary).duplicate(true)
	info["number"] = data[7]
	# whom it was aimed at is said, as it is not for this machine to find by the stroke
	for state: Dictionary in states:
		if state.has("on"):
			info["on"] = state["on"]
			info["on_at"] = state["on_at"]
	_count_past(wizard, int(data[7]))
	var cast := SpellCast.new(_arena, data[0], data[1], data[2], data[3], info, wizard)
	cast.caster_name = data[5]
	cast.level = data[6]
	cast.late = true
	cast.states = states
	_arena.state.dice.cast(int(data[8]))
	var was_muted: bool = Sfx.muted
	Sfx.muted = true
	var made := _arena.spawner.make(cast)
	var things := _set_states(made, states, wizard)
	Sfx.muted = was_muted
	if wizard != null:
		wizard.made[data[0]] = things
	if not things.is_empty():
		var born: Array = things.map(func(thing: Node) -> Vector2:
			return (thing as Node2D).global_position if thing is Node2D else Vector2.ZERO)
		for i: int in things.size():
			born[i] = things[i].get_meta(&"born", born[i])
		_casts.append({"data": data, "things": things, "born": born})
	return things


## Sets each thing the recipe made to the state told of it. What it made that nothing was told of
## (the puffs and sparks of its making, and a thing already gone) is taken away.
func _set_states(made: Array, states: Array, wizard: Wizard) -> Array:
	var things: Array = []
	var left: Array = made.duplicate()
	for state: Dictionary in states:
		var best: Node = null
		for node: Node in left:
			if not _stands(node) or node.get_script().resource_path != state["kind"]:
				continue
			if best == null or _off(node, state) < _off(best, state):
				best = node
		if best == null:
			continue
		left.erase(best)
		things.append(best)
		best.set_meta(&"born", state["born"])
		set_state(best, state)
		if wizard != null:
			best.set_meta("caster", wizard)
		_arena.things.apply_missed(best)
	for node: Node in left:
		if not node.is_queued_for_deletion():
			# (taken out of the tree now, so that its name is free and it never takes a step)
			node.get_parent().remove_child(node)
			node.queue_free()
	return things


static func _off(node: Node, state: Dictionary) -> float:
	return (node as Node2D).global_position.distance_squared_to(
		state["born"]) if node is Node2D else 0.0


## Whom a thing was said to hold (see `state_of`): by name, or, for one whose name is not the same
## on every machine, whoever is where they were. Null where no one was said.
static func held(arena: Arena, said: Dictionary) -> Node2D:
	var named := arena.get_node_or_null(NodePath(String(said.get("on", "")))) as Node2D
	if named != null or not said.has("on_at"):
		return named
	return SpellTargets.nearest_to(SpellTargets.all(arena.get_tree()), said["on_at"], Hex.REACH)


## How a thing is now, as plain values.
static func state_of(thing: Node, born: Vector2) -> Dictionary:
	var values := {}
	for field: String in _fields(thing):
		var value: Variant = thing.get(field)
		values[field] = value.duplicate() if value is Array or value is Dictionary else value
	var state := {"kind": thing.get_script().resource_path, "born": born, "values": values}
	if thing is Node2D:
		var node := thing as Node2D
		state["at"] = node.global_position
		state["turn"] = node.rotation
		state["size"] = node.scale
	# (whom it holds: its `target`, or for one that holds someone without aiming at them, `held()`)
	var aimed: Variant = thing.call(&"held") if thing.has_method(&"held") else thing.get(&"target")
	if is_instance_valid(aimed) and aimed is Node2D:
		var aimed_name := String((aimed as Node).name)
		state["on"] = "" if aimed_name.begins_with("@") else aimed_name
		state["on_at"] = SpellTargets.center_of(aimed)
	return state


static func _fields(thing: Node) -> PackedStringArray:
	var fields := PackedStringArray(Mob.RAISED) if thing is Mob else PackedStringArray()
	if thing.has_method(&"standing"):
		fields.append_array(thing.standing())
	return fields


static func set_state(thing: Node, state: Dictionary) -> void:
	if thing is Node2D:
		var node := thing as Node2D
		node.global_position = state["at"]
		node.rotation = state["turn"]
		node.scale = state["size"]
		node.reset_physics_interpolation()
	# (the thing's own list is gone by, never the names another machine sent)
	for field: String in _fields(thing):
		if state["values"].has(field):
			thing.set(field, state["values"][field])
	if thing.has_method(&"show_standing"):
		thing.call(&"show_standing", state)
