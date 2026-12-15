extends GdUnitTestSuite
## Layer: scene. A bonded familiar goes on into the next world (33_familiars.md; the world's side of a collapse). A
## collapse hands the match's ledgers on (WorldStages.collapse -> MatchState.advance: the same Ledger objects), and the
## next world takes them when it is carried (WorldPages: world.ledgers = state.ledgers). This opens that next world
## the way a carried match does and checks the bonded wizard still has its familiar and its body. Header limit: the
## collapse's own screen fade is not run here; the hand-over it makes is.
## Stays on a real world: the subject is the next world taking the carried ledgers (the world's side of a collapse).


func test_a_bonded_familiar_goes_on_into_the_next_world() -> void:
	var held := Pages.start_empty(World.WIZARDS)
	held[0].set_familiar("Fire")
	var seats: Array[Dictionary] = []
	for _seat in World.WIZARDS:
		seats.append({"alive": true, "max": 200, "stamina": 200})
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	state.advance(held, seats, Incantation.seed_count())  # what a collapse does with the ledgers
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := host.current as World
	assert_bool(world.carried).override_failure_message("the next world was not opened as carried").is_true()
	var wizard: Wizard = world.player
	assert_str(wizard.ledger.familiar) \
		.override_failure_message("the bonded familiar did not go on into the next world: it is '%s'" % wizard.ledger.familiar) \
		.is_equal("Fire")
	Familiar.keep(wizard)
	await SuiteRoom.frames(self, 2)
	assert_bool(wizard.has_meta(&"familiar")) \
		.override_failure_message("the bonded wizard has no familiar body in the next world").is_true()
