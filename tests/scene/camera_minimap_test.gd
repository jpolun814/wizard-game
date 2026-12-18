extends GdUnitTestSuite
## Layer: scene (the test stage, with the wizard's own camera; then the minimap, which its chant brings into view).
## Here: the camera zooms to the game's zoom (the one the art is drawn for: CLAUDE.md rule 5) and follows the wizard when it walks, and the
## chant "Rite of the Land" (minimap) makes the minimap visible. Rules, not numbers: the test reads the zoom the art is drawn for from
## the constant in the code's own comment (1.5), and compares the camera with the wizard, never with a camera figure of the game's.

const SETTLE_FRAMES := 90
const WALK_FRAMES := 60


func _room() -> Arena:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return host.current as Arena


func test_the_camera_zooms_to_the_art_scale() -> void:
	var arena := await _room()
	var camera: Camera2D = arena.player.get_node("Camera2D")
	# CLAUDE.md rule 5: one pixel is one world pixel and the camera zoom is 1.5 (whole-number scales only for art).
	assert_vector(camera.zoom) \
		.override_failure_message("the camera zoom is %s, not 1.5 (CLAUDE.md rule 5)" % str(camera.zoom)) \
		.is_equal_approx(Vector2(1.5, 1.5), Vector2(0.001, 0.001))


func test_the_camera_follows_the_wizard_when_it_walks() -> void:
	var arena := await _room()
	var wizard := arena.player
	var camera: Camera2D = wizard.get_node("Camera2D")
	var wizard_before := wizard.global_position.x
	var camera_before := camera.global_position.x
	SuiteTape.give(wizard, SuiteTape.walk(1.0, WALK_FRAMES))
	await SuiteRoom.frames(self, WALK_FRAMES)
	var wizard_moved := wizard.global_position.x - wizard_before
	var camera_moved := camera.global_position.x - camera_before
	assert_float(wizard_moved).override_failure_message("the wizard did not walk right (moved %.1f)" % wizard_moved).is_greater(1.0)
	assert_float(camera_moved) \
		.override_failure_message("the wizard walked %.1f right but the camera moved only %.1f" % [wizard_moved, camera_moved]) \
		.is_greater(wizard_moved * 0.5)


func test_the_minimap_chant_brings_the_minimap_into_view() -> void:
	var arena := await _room()
	ArenaDebug.learn_every_page(arena)
	var minimaps := arena.find_children("*", "Minimap", true, false)
	assert_int(minimaps.size()).override_failure_message("the arena has no Minimap node").is_greater(0)
	if minimaps.is_empty():
		return
	var minimap: Minimap = minimaps[0]
	assert_bool(minimap.visible).override_failure_message("the minimap is shown before its chant is said").is_false()
	SuiteTape.give(arena.player, SuiteTape.say(RitualInput.RITUALS["minimap"]["text"]))
	await SuiteRoom.frames(self, 20)
	assert_bool(minimap.visible).override_failure_message("saying the minimap chant did not show the minimap").is_true()


func test_the_minimap_chant_shows_the_minimap_in_a_world() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var world := host.current as World
	var person: Wizard = null
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if WizardNet.is_person(wizard):
			person = wizard
	assert_object(person).override_failure_message("the world has no wizard of the person's").is_not_null()
	if person == null or world == null:
		return
	person.ledger.armed = false
	ArenaDebug.learn_every_page(world)
	var minimaps := world.find_children("*", "Minimap", true, false)
	assert_int(minimaps.size()).override_failure_message("the world has no Minimap node").is_greater(0)
	if minimaps.is_empty():
		return
	SuiteTape.give(person, SuiteTape.say(RitualInput.RITUALS["minimap"]["text"]))
	await SuiteRoom.frames(self, 20)
	assert_bool((minimaps[0] as Minimap).visible).override_failure_message("in a world, saying the minimap chant did not show the minimap").is_true()
