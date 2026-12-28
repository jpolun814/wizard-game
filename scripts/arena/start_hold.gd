class_name StartHold
extends Node

## Holds a world of a network game still until every person in the match is in it. Each machine
## gets there in its own time (the opening cut-scene, then building the world), and a server that
## has no cut-scene to watch would otherwise play the match for many seconds without them. This is
## the engine's documented lobby pattern, start once every peer has loaded
## (https://docs.godotengine.org/en/4.7/tutorials/networking/high_level_multiplayer.html), with the
## scene each machine already says it is in (Net.enter_scene) as the "loaded" message. Everyone is
## held, not only the host, so that nobody walks about in a world the host has not started. A person
## who leaves is not waited for, and one who is still not in WAIT_SECONDS after the hold began is
## dropped, so that nobody holds a match for ever.
##
## The 30 seconds is the owner's decision (2026-12-09).

const WAIT_SECONDS := 30.0


var _begun := false
var _deadline: SceneTreeTimer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_deadline = get_tree().create_timer(WAIT_SECONDS, true)  # (it counts while the game is paused)


func _process(_delta: float) -> void:
	if _begun:
		return
	get_tree().paused = true  # (a pause menu opened and shut while waiting would let the world go)
	if not Net.is_host():
		return
	if _deadline.time_left <= 0.0:
		for peer: int in Net.roster.duplicate():
			if peer != 0 and peer != Net.my_id() and not Net.is_here(peer):
				Net.kick(peer, "not in the world %d seconds after the others" % int(WAIT_SECONDS),
					Net.TOO_SLOW)
	if _everyone_in():
		_begin.rpc()


## Leaving the world, for whatever reason, never leaves the game paused behind it.
func _exit_tree() -> void:
	if not _begun:
		get_tree().paused = false


func _everyone_in() -> bool:
	for peer: int in Net.roster:
		if peer != 0 and peer != Net.my_id() and not Net.is_here(peer):
			return false
	return true


@rpc("authority", "call_local", "reliable")
func _begin() -> void:
	_begun = true
	get_tree().paused = false
	set_process(false)
