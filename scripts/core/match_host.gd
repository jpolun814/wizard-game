class_name MatchHost
extends Node

## The node the game runs under, as Godot's own best-practices page on scene organization has it: a
## Main node with the scene that is on
## show as its child, swapped by this node and not by the tree
## (https://docs.godotengine.org/en/4.7/tutorials/best_practices/scene_organization.html).
## A match goes through many scenes (the waiting room, a world, the loading screen, the next world,
## the epilogue), and the tree frees
## each scene it leaves; what a match carries from one to the next lives on this node (and not in a
## static), and is given down to each scene
## as it is made (`host` on the scene, `state` once there is one).

signal changed(scene: Node)

const MENU := "res://scenes/menu.tscn"

## The scene to show first when this node is made the game's own main scene. An AI tool that makes a
## host of its own leaves it empty.
@export var first := ""

var current: Node  # the scene on show
var state := MatchState.new()  # what the match in hand carries from one world to the next

var _cover: CanvasLayer  # the loading screen, kept over a world while it is built
var _gen: WorldGen  # a world being made ahead of its scene
var _art: Array[Resource] = []  # read ahead for the world under the cover, held until it is built


## Holds the state of the match the arena shows, taken from the host when the arena has none of its
## own (the room of a lab, which has none, makes a new one).
static func hold_state(arena: Arena) -> void:
	if arena.state == null:
		arena.state = arena.host.state if arena.host != null else MatchState.new()


## Leaves the network scene the game is in, so that a machine goes on alone.
static func leave_network_scene() -> void:
	if Net.online() and Net.scene != "":
		Net.enter_scene("")


## The scene on show in this tree: the host's, or (a scene that runs on its own) the tree's
## own.
static func shown(tree: SceneTree) -> Node:
	var host := tree.get_first_node_in_group(&"match_host") as MatchHost
	return host.current if host != null else tree.current_scene


func _ready() -> void:
	add_to_group(&"match_host")
	if first != "" and current == null:
		# (at once, so that a scene another autoload asks for in its own _ready, to come after, does)
		_swap(first)


## Shows another scene in place of this one, once the frame is over (as
## SceneTree.change_scene_to_file does).
func go(path: String) -> void:
	_swap.call_deferred(path)


## Shows a world with the screen on show kept over it until it is built and drawn.
func go_under_cover(packed: PackedScene, art: Array[Resource] = []) -> void:
	_art = art
	_swap_under_cover.call_deferred(packed)


## Begins to make the first world of a match on a thread, while the opening plays. The world takes
## it if it is still the one wanted.
func prepare_world() -> void:
	var seed_value := state.settle_seed()
	var opening := MatchState.new()  # planned as the world will plan it, leaving the match as it is
	opening.first_biome = state.first_biome
	opening.width_scale = state.width_scale
	opening.begin(seed_value)
	_drop_gen()
	_gen = WorldGen.new(seed_value, opening.plan())
	_gen.start()


## The world prepared ahead, if it is the one this seed and plan ask for; otherwise null.
func take_gen(seed_value: int, plan: Dictionary) -> WorldGen:
	if _gen == null or not _gen.matches(seed_value, plan):
		_drop_gen()
		return null
	var made := _gen
	_gen = null
	return made


## Shows this scene again, made anew.
func reload() -> void:
	go(current.scene_file_path)


func _swap(path: String) -> void:
	_retire_current()
	_show((load(path) as PackedScene).instantiate())


func _exit_tree() -> void:
	_drop_gen()


func _drop_gen() -> void:
	if _gen != null:
		_gen.wait()
		_gen = null


func _swap_under_cover(packed: PackedScene) -> void:
	var screen := current
	current = null
	_cover = CanvasLayer.new()
	_cover.layer = 101
	_cover.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_cover)
	screen.reparent(_cover)
	var world := packed.instantiate() as World
	world.building.sliced = true
	get_tree().paused = true
	Sfx.hold()
	_show(world, false)
	move_child(_cover, -1)  # the last child hears input first, and takes it from the world
	_lift_when_built(world, _cover)


func _lift_when_built(world: World, cover: CanvasLayer) -> void:
	if not world.building.done:
		await world.building.finished
	while get_tree().paused:  # a network game waits for everyone (see StartHold)
		await get_tree().process_frame
	for frame in 2:
		await get_tree().process_frame
	if not is_instance_valid(world) or cover != _cover:
		return
	_drop_cover()
	world.building.uncover()
	changed.emit(world)


func _drop_cover() -> void:
	if _cover != null:
		_cover.queue_free()
		_cover = null
	_art = []


func _retire_current() -> void:
	if _cover != null:  # gone before it was seen
		_drop_cover()
		get_tree().paused = false
		Sfx.release()
	if current != null:
		var old := current
		current = null
		remove_child(old)
		old.free()


func _show(scene: Node, announce := true) -> void:
	if "host" in scene:
		scene.host = self
	current = scene
	add_child(scene)
	if announce:
		changed.emit(scene)
