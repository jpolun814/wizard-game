class_name SeatPeer
extends MultiplayerPeerExtension

const ID := 2  # the seat's id: not the server's (1), so is_host() is false
var _announced := false
## A peer that is only an identity, for a test that plays a person's machine in one process: this machine's id is 2, it is
## connected, and nothing is ever sent. With it installed, multiplayer.is_server() is false, as on a person's machine. A
## real link is not made: that stays a network check.

## Connecting until the first poll has announced the server: a person's machine sends nothing before its line is up (Net checks the
## status before it sends a record), and the engine refuses a call to a peer it has not been told of.
func _get_connection_status() -> ConnectionStatus:
	return CONNECTION_CONNECTED if _announced else CONNECTION_CONNECTING

func _get_unique_id() -> int:
	return ID

func _get_packet_script() -> PackedByteArray:
	return PackedByteArray()

func _get_available_packet_count() -> int:
	return 0

func _get_max_packet_size() -> int:
	return 1200

func _get_packet_channel() -> int:
	return 0

func _get_packet_mode() -> TransferMode:
	return TRANSFER_MODE_RELIABLE

func _is_server() -> bool:
	return false

## The server (id 1) is connected to this seat, as on a person's machine: the engine only sends a call to a peer it has been told
## is connected, so the first poll says so (the acknowledgment of a snapshot is an RPC to the server).
func _poll() -> void:
	if not _announced:
		_announced = true
		peer_connected.emit(1)

func _close() -> void:
	pass

func _disconnect_peer(_peer: int, _force: bool) -> void:
	pass

func _get_transfer_channel() -> int:
	return 0

func _set_transfer_channel(_channel: int) -> void:
	pass

func _get_transfer_mode() -> TransferMode:
	return TRANSFER_MODE_RELIABLE

func _set_transfer_mode(_mode: TransferMode) -> void:
	pass

func _set_target_peer(_peer: int) -> void:
	pass

func _put_packet_script(_buffer: PackedByteArray) -> Error:
	return OK


