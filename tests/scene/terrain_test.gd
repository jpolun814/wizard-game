extends GdUnitTestSuite
## Layer: scene (the test stage with `pools` set: a pond and a pit of lava, each in a basin dug for it, held in the group "ponds").
## Here: a wizard that stands in the pond is wet; one that stands in the lava is set alight. The laws are the game's: water wets and lava burns,
## whatever stands in them. Rules, not numbers: nothing pins how long the wet or the burn lasts.
## Limit: this proves the body is wet or alight, not how the water or the fire looks or sounds.

const SETTLE_FRAMES := 90
const IN_IT_FRAMES := 60


func _room() -> Arena:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.pools = true
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return host.current as Arena


func _pit(arena: Arena, want_lava: bool) -> Pond:
	for node: Node in arena.get_tree().get_nodes_in_group("ponds"):
		var pond := node as Pond
		if pond != null and pond.lava == want_lava:
			return pond
	return null


func _stand_in(wizard: Wizard, pond: Pond) -> void:
	# Above the middle of the pit, a little over the surface, so that the body drops into it.
	wizard.global_position = pond.position + Vector2(pond.width / 2.0, -40.0)


func test_a_wizard_standing_on_the_ground_is_on_the_floor() -> void:
	var arena := await _room()
	assert_bool(arena.player.is_on_floor()).override_failure_message("a wizard on the ground of the room is not on the floor").is_true()


func test_a_wizard_in_the_pond_is_wet() -> void:
	var arena := await _room()
	var pond := _pit(arena, false)
	assert_object(pond).override_failure_message("the stage has no pond (no Pond with lava = false in the group \"ponds\")").is_not_null()
	if pond == null:
		return
	var wizard := arena.player
	wizard.infinite_time = 0.0
	_stand_in(wizard, pond)
	await SuiteRoom.frames(self, IN_IT_FRAMES)
	assert_bool(wizard.is_wet()) \
		.override_failure_message("a wizard that stood in the pond for %d frames is not wet (it is at x=%.1f, the pond spans x=%.1f to %.1f)" % [IN_IT_FRAMES, wizard.global_position.x, pond.position.x, pond.position.x + pond.width]) \
		.is_true()


func test_a_wizard_in_the_lava_is_set_alight() -> void:
	var arena := await _room()
	var pit := _pit(arena, true)
	assert_object(pit).override_failure_message("the stage has no lava pit (no Pond with lava = true in the group \"ponds\")").is_not_null()
	if pit == null:
		return
	var wizard := arena.player
	wizard.infinite_time = 0.0
	_stand_in(wizard, pit)
	var alight := false
	for i in IN_IT_FRAMES:
		await SuiteRoom.frames(self, 1)
		alight = alight or wizard.is_burning()  # (judged by the body itself: alight at some frame while in the lava)
	assert_bool(alight) \
		.override_failure_message("a wizard that stood in the lava for %d frames was never alight" % IN_IT_FRAMES) \
		.is_true()
