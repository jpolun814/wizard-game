extends GutTest

## A wizard's states are written out for the other machines' likenesses (`shown_states`). Alone
## there is no likeness to read them, so they are not built; once the game is opened to others they
## are there from the first word.

var _lab: Lab


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(20)


func after_each() -> void:
	Net.leave()
	TestStage.close(_lab)


func test_a_game_opened_to_others_tells_them_the_states_a_wizard_is_in() -> void:
	var wizard := _lab.player
	wizard.wet_time = 5.0
	WizardNet.tell_others(wizard)
	assert_eq(wizard.shown_states, {}, "alone: nothing is written out")
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_server(0), OK)
	multiplayer.multiplayer_peer = peer
	WizardNet.tell_others(wizard)
	assert_true(wizard.shown_states.has("wet"), "opened: the others are told")
