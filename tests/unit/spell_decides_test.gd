extends GdUnitTestSuite
## Layer: unit. A machine that plays alone, or hosts, decides what a spell does (SpellTargets.decides). A person's machine does not: it is
## handed the server's word (a SeatPeer, tests/support/seat_peer.gd, makes is_host() false, as on a person's machine), and the person's-machine
## case that needs the real link (the server's word arriving over it) stays a network check.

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
