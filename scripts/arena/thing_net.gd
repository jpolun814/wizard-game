class_name ThingNet
extends Node

## Keeps what spells leave in the world (a Decoy, a Stone Wall, a Boulder, a Glowcap, a curse, a
## wound, a snail, a Vacuum's bubble, and whether oil or a plant has caught fire) the same on every
## machine of a network game. Every machine makes one of its own from the cast, under one name;
## one machine decides what becomes of it, and here tells the others, whose copies only show it.
## It is a child of the arena called "Things", so its messages find the same place everywhere, and
## one about a thing a machine has not got is let go.
##
## A thing told of has a method `heard`, which shows what it is told, and one that can be struck has
## `struck`.

const PLACED_EVERY := 0.05  # seconds between two words of where a walking thing is
const MISSED_KEPT := 64  # words kept about things this machine has not got (yet)

# the last word about each thing that was not here to take it: a machine that came in late may hear
# of a wall's wear before it is told of the wall (see StandingCasts)
var _missed := {}


func _init() -> void:
	name = "Things"


## True on the machine that decides what becomes of a thing: the server (or this machine when
## playing alone).
static func decides(_thing: Node) -> bool:
	return not Net.online() or Net.is_host()


## True for a sender whose word about a thing is taken (the server only).
static func _is_word_of(_thing: Node, sender: int) -> bool:
	return sender == 1


## The machine that decides says what has become of a thing, to those who can see it.
static func tell(thing: Node, what: Array) -> void:
	var arena := Arena.of(thing)
	if arena == null:
		return
	if thing is Node2D:
		NetSend.persistent(arena, arena.things, &"_told", (thing as Node2D).global_position,
			[String(thing.name), what])
	else:
		Net.send(arena.things, &"_told", [String(thing.name), what])


## The same for where a thing that walks is now, many times a second.
static func tell_place(thing: Node, what: Array) -> void:
	var arena := Arena.of(thing)
	if arena == null:
		return
	if thing is Node2D:
		NetSend.near(arena.things, &"_placed", (thing as Node2D).global_position,
			[String(thing.name), what])
	else:
		Net.send(arena.things, &"_placed", [String(thing.name), what])


## A thing is over before its time (a curse is washed off): on every machine, when this one decides
## for it. Its `heard` ends it, whatever it is told.
static func end(thing: Node) -> void:
	if decides(thing):
		tell(thing, [])
	thing.heard([])


## A blow on a thing: only the server (or solo play) decides damage.
static func strike(thing: Node, damage: float, at: Vector2) -> void:
	if decides(thing):
		thing.struck(damage, at)


@rpc("authority", "call_remote", "reliable")
func _told(thing_name: String, what: Array) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not get_parent().has_node(NodePath(thing_name)):
		_missed[thing_name] = [what, sender]
		if _missed.size() > MISSED_KEPT:
			_missed.erase(_missed.keys()[0])
		return
	var thing := _told_of(thing_name)
	if thing != null:
		thing.heard(what)


@rpc("authority", "call_remote", "unreliable")
func _placed(thing_name: String, what: Array) -> void:
	var thing := _told_of(thing_name)
	if thing != null:
		thing.placed(what)


## A thing made late takes the word that came before it did.
func apply_missed(thing: Node) -> void:
	var thing_name := String(thing.name)
	if _missed.has(thing_name) and thing.has_method(&"heard"):
		# (only from the one whose word would have been taken had the thing been here)
		if _is_word_of(thing, _missed[thing_name][1]):
			thing.heard(_missed[thing_name][0])
	_missed.erase(thing_name)


## The thing a message is about, when it comes from one whose word is taken (see _is_word_of).
func _told_of(thing_name: String) -> Node:
	var thing := get_parent().get_node_or_null(NodePath(thing_name))
	if thing == null or thing.is_queued_for_deletion() or not thing.has_method(&"heard"):
		return null
	return thing if _is_word_of(thing, multiplayer.get_remote_sender_id()) else null
