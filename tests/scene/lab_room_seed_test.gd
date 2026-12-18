extends GdUnitTestSuite
## Layer: scene. The waiting room's seed is the same number on every machine (issue #5). A cast's luck is made from the room's
## seed, so a person's machine and the server must draw the same one: the room's seed used to come from Dice.fresh(), a
## stream each process advances on its own, so a server that had drawn more often than a joiner had a different room.
## This test opens the room and requires its seed to be Lab.ROOM_SEED.


func test_the_waiting_room_has_the_fixed_seed() -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	var seed_value: int = host.state.dice.seed_value
	assert_int(seed_value).override_failure_message("the waiting room's seed is %d, not the fixed Lab.ROOM_SEED" % seed_value).is_equal(Lab.ROOM_SEED)
