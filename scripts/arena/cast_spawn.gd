class_name CastSpawn
extends Node

## How a cast reaches the machines of people the dedicated server plays for: one spawned node per
## cast (Godot's MultiplayerSpawner; docs: classes/class_multiplayerspawner in the 4.7 manual).
## The server spawns it; every machine runs the same recipe from the same data (`_make`), so the
## picture is the spell's own; the node owns what the recipe made, and when the server's spell is
## over it frees the node, which ends the copies on every machine (`_on_despawned`). A machine that
## is not the server has no way to spawn one, so a forged cast has nothing to arrive by. Only the
## machines that were in the scene when the cast was made are sent it (a `CastNode`'s visibility),
## so a machine arriving later is not shown old spells starting over.

var arena: Arena
var _spawner := MultiplayerSpawner.new()
var _holder := Node.new()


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
	_spawner.spawn([spell, targeting, origin, aim, info, String(wizard.name), luck,
		Net.peers_here()])


## Runs on every machine, the server included: the same recipe, once.
func _make(data: Array) -> Node:
	var cast := CastNode.new()
	cast.visible_to = data[7]
	var wizard := arena.get_node_or_null(NodePath(String(data[5]))) as Wizard
	if wizard != null:
		wizard.made.erase(String(data[0]))  # (a cast that fizzles makes nothing: not the last one's)
	arena.state.dice.cast(int(data[6]))
	if wizard != null:
		arena.spawn_spell(String(data[0]), String(data[1]), data[2], float(data[3]), data[4], wizard)
		cast.made = wizard.made.get(String(data[0]), [])
	return cast


## Another machine's cast is over: what it made here ends too.
func _on_despawned(node: Node) -> void:
	if node is CastNode:
		(node as CastNode).end_made()
