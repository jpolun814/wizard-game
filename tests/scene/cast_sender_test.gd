extends GdUnitTestSuite
## Layer: scene. A cast said over the network is believed only from the machine that drives the wizard (Casting.may_cast_for). On the
## dedicated server the server drives every person's wizard, so a person's machine that says a cast for anyone, itself included, is refused.

const SERVER := 1
const PERSON := 1100


func _wizard() -> Wizard:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 5)
	return (host.current as Arena).player


func test_the_machine_that_drives_a_wizard_may_say_its_cast() -> void:
	var wizard := await _wizard()
	wizard.set_multiplayer_authority(SERVER)
	assert_bool(Casting.may_cast_for(wizard, SERVER)).is_true()


func test_a_person_may_not_say_a_cast_for_the_wizard_the_server_drives() -> void:
	var wizard := await _wizard()
	wizard.set_multiplayer_authority(SERVER)
	assert_bool(Casting.may_cast_for(wizard, PERSON)).override_failure_message("a person's machine was believed").is_false()
