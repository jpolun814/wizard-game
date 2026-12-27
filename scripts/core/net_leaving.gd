class_name NetLeaving
extends Node

## A line this machine has left, kept until what it had still to say has arrived. Closing an
## ENetMultiplayerPeer throws away whatever is still queued, so the engine's
## ENetPacketPeer.peer_disconnect_later is asked instead: each machine at the other end is told
## goodbye once it has everything. That takes the line a few more exchanges, so it is polled here,
## as the MultiplayerAPI no longer does. ENet's own time limit ends one whose other end has gone.

var _line: ENetMultiplayerPeer


func _init(line: ENetMultiplayerPeer) -> void:
	_line = line


## Lets go of a line: at once where there is nobody to say anything to, and otherwise through a
## node of this kind, added to `keeper`.
static func let_go(keeper: Node, peer: MultiplayerPeer) -> void:
	var line := peer as ENetMultiplayerPeer
	if line == null or line.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		peer.close()
		return
	line.refuse_new_connections = true
	var others := _joined(line)
	if others.is_empty():
		line.close()
		return
	for other: ENetPacketPeer in others:
		other.peer_disconnect_later()
	keeper.add_child(NetLeaving.new(line))


## Gives up on every line `keeper` still holds, with what has not arrived: a host's port is wanted
## for its next game.
static func drop_all(keeper: Node) -> void:
	for child: Node in keeper.get_children():
		if child is NetLeaving:
			(child as NetLeaving)._line.close()
			keeper.remove_child(child)
			child.queue_free()


static func _joined(line: ENetMultiplayerPeer) -> Array[ENetPacketPeer]:
	return line.host.get_peers().filter(func(other: ENetPacketPeer) -> bool:
		return other.get_state() != ENetPacketPeer.STATE_DISCONNECTED)


func _process(_delta: float) -> void:
	_line.poll()
	while _line.get_available_packet_count() > 0:
		_line.get_packet()  # (what they still say is for a game this machine has left)
	# (a joiner's line closes by itself once its goodbye is answered)
	if (_line.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED
			or _joined(_line).is_empty()):
		queue_free()


func _exit_tree() -> void:
	_line.close()
