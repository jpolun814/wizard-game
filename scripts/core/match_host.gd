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

## The scene to show first when this node is made the game's own main scene. A test that makes a
## host of its own leaves it empty.
@export var first := ""

var current: Node  # the scene on show
var state := MatchState.new()  # what the match in hand carries from one world to the next


## Holds the state of the match the arena shows, taken from the host when the arena has none of its
## own (the room of a lab, which has none, makes a new one).
static func hold_state(arena: Arena) -> void:
	if arena.state == null:
		arena.state = arena.host.state if arena.host != null else MatchState.new()


## Leaves the network scene the game is in, so that a machine goes on alone.
static func leave_network_scene() -> void:
	if Net.online() and Net.scene != "":
		Net.enter_scene("")


## The scene on show in this tree: the host's, or (a test that runs a scene of its own) the tree's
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


## Shows this scene again, made anew.
func reload() -> void:
	go(current.scene_file_path)


## For tests: shows a scene the test has already made, the way go() shows one
## loaded by path. The test sets its fields before it calls this, so they are
## set before the scene readies.
func show_node(scene: Node) -> void:
	_show_node.call_deferred(scene)


func _show_node(scene: Node) -> void:
	_retire_current()
	_show(scene)


func _swap(path: String) -> void:
	_retire_current()
	_show((load(path) as PackedScene).instantiate())


func _retire_current() -> void:
	if current != null:
		var old := current
		current = null
		remove_child(old)
		old.free()


func _show(scene: Node) -> void:
	if "host" in scene:
		scene.host = self
	current = scene
	add_child(scene)
	changed.emit(scene)
