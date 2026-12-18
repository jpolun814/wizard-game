extends GdUnitTestSuite
## Layer: scene. The server's snapshot of a real wizard (WizardState.snapshot) is one the client takes, and it fits in one packet. A snapshot built
## by hand does not catch a value a real wizard holds: `firm` starts at Vector2.INF, and every snapshot of such a wizard was once thrown away.

const ONE_PACKET := 1392  # what one ENet packet carries; more is split, and lost when any part is


func _wizard() -> Wizard:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 60)
	return (host.current as Arena).player


## The snapshot as the server sends it, with every other seat's body in it.
func _sent(wizard: Wizard) -> PackedByteArray:
	var bodies := {}
	for seat in NetSnapshot.MAX_BODIES:
		bodies[1000000 + seat] = [Vector2(12345.5 + seat * 311.0, 2345.25), Vector2(-123.0, 45.0 + seat)]
	return NetSnapshot.encode(100000, 99999, WizardState.snapshot(wizard), bodies)


func _taken_and_small(wizard: Wizard, what: String) -> void:
	var packet := _sent(wizard)
	assert_bool(NetSnapshot.decode(packet) != null).override_failure_message("the client throws away a snapshot of %s" % what).is_true()
	assert_int(packet.size()).override_failure_message("a snapshot of %s is %d bytes" % [what, packet.size()]).is_less(ONE_PACKET)


func test_a_standing_wizard() -> void:
	_taken_and_small(await _wizard(), "a wizard standing in the room")


func test_a_wizard_that_has_not_stood_anywhere() -> void:
	var wizard := await _wizard()
	wizard.firm = Vector2.INF
	_taken_and_small(wizard, "a wizard that has not stood yet")


func test_a_flying_wizard() -> void:
	var wizard := await _wizard()
	wizard.flying = true
	wizard.firm = Vector2.INF
	wizard.fly_box = Rect2(0, 0, 4000, 2000)
	await SuiteRoom.frames(self, 30)
	_taken_and_small(wizard, "a flying wizard")
