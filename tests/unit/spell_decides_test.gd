extends GdUnitTestSuite
## Layer: unit. A machine that plays alone, or hosts, decides what a spell does (SpellTargets.decides). A person's machine does not: it is
## handed the server's word (the probe below installs a peer whose unique id is 2, so is_host() is false, as on a person's machine), and
## the person's-machine case that needs the real link (the server's word arriving over it) stays a network check.

## A peer that is only an identity: this machine's id is 2, it is connected, and nothing is ever sent. It is the one thing a person's
## machine has in one process that the offline engine does not: a multiplayer id other than the server's.
class SeatPeer:
	extends MultiplayerPeerExtension

	func _get_connection_status() -> ConnectionStatus:
		return CONNECTION_CONNECTED

	func _get_unique_id() -> int:
		return 2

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

	func _poll() -> void:
		pass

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


var _kept_peer: MultiplayerPeer = null
var _kept_drives := false


func before_test() -> void:
	_kept_peer = multiplayer.multiplayer_peer
	_kept_drives = Net.server_drives


func after_test() -> void:
	Net.server_drives = _kept_drives
	multiplayer.multiplayer_peer = _kept_peer


func test_a_machine_that_plays_alone_decides() -> void:
	assert_bool(SpellTargets.decides()).is_true()


func test_a_person_s_machine_does_not_decide_what_the_server_drives() -> void:
	multiplayer.multiplayer_peer = SeatPeer.new()
	Net.server_drives = true
	assert_bool(multiplayer.is_server()).override_failure_message("the probe seat is not a seat: is_server() is true").is_false()
	assert_bool(SpellTargets.decides()).override_failure_message("a person's machine decides a hit the server drives").is_false()
