extends GdUnitTestSuite
## Layer: scene (the HUD on the test stage, with a real wizard). Two rules: the stamina bar shows the stamina the wizard has (a bar that lies is a
## bar that misleads), and every status bubble has a tooltip that is a short fragment with no full stop (CLAUDE.md, status tooltips).
## Rules, not numbers: the test compares the bar with the wizard, never with a figure of the game's.

const SETTLE_FRAMES := 90
const SHOWN_FRAMES := 3  # the bar catches up in the frame after the stamina changes


func _room() -> Arena:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return host.current as Arena


func test_the_stamina_bar_follows_the_wizards_stamina() -> void:
	var arena := await _room()
	var wizard := arena.player
	wizard.infinite_time = 0.0
	var huds := arena.find_children("*", "Hud", true, false)
	assert_int(huds.size()).override_failure_message("the stage has no HUD (no Hud node under the arena)").is_greater(0)
	if huds.is_empty():
		return
	var bar: HudBar = (huds[0] as Hud).stamina_bar
	for target in [wizard.max_stamina * 0.25, wizard.max_stamina * 0.8]:
		wizard.stamina = target
		await SuiteRoom.frames(self, SHOWN_FRAMES)
		assert_float(bar.value_shown()) \
			.override_failure_message("the stamina bar shows %.2f while the wizard has %.2f" % [bar.value_shown(), wizard.stamina]) \
			.is_equal_approx(wizard.stamina, 0.5)


func test_every_status_bubble_has_a_tooltip_that_is_a_fragment_with_no_full_stop() -> void:
	var problems := PackedStringArray()
	for state: String in StatusBubbles.ORDER:
		if not StatusBubbles.TIPS.has(state):
			problems.append("%s: no tooltip" % state)
			continue
		var tip: String = str(StatusBubbles.TIPS[state]).strip_edges()
		if tip == "":
			problems.append("%s: the tooltip is empty" % state)
		elif tip.ends_with("."):
			problems.append("%s: the tooltip ends with a full stop" % state)
	assert_array(problems).override_failure_message("%d bubbles break the tooltip rule:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
