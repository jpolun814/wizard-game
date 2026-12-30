extends NetworkStage

## Under the dedicated server, blows are struck and logged on the server itself (#475 Phase E);
## BlowNews and Wizard._log_blow were retired. These tests verify the snapshot-cannot-fell guard.


func after_each() -> void:
	Net.interest.active = false
	Net.interest.seen = {}
	super()


## A fall comes on the server's reliable line, behind the blow that did it: a snapshot, which can
## overtake that, does not fell the person's wizard and close their log.
func test_a_snapshot_does_not_fell_the_persons_wizard() -> void:
	var world := await _first_world()
	_join_the_server()
	var own := ArenaSpawns.add_person(world, multiplayer.get_unique_id(), world.player.global_position)
	own.set_physics_process(false)
	var told := WizardState.snapshot(own)
	told["dead"] = true
	WizardPredict.reconcile(own, told, 0)
	assert_false(own.dead)
