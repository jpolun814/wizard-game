extends GdUnitTestSuite
## Layer: unit. A machine that plays alone, or hosts, decides what a spell does (SpellTargets.decides). The person's-machine case needs a
## real connection (offline, the engine counts every machine as the server), so a network check has to show it.


func test_a_machine_that_plays_alone_decides() -> void:
	assert_bool(SpellTargets.decides()).is_true()
