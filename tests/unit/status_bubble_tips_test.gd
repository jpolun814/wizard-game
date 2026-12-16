extends GdUnitTestSuite
## Layer: unit (no tree). Every status bubble has a tooltip that is a short fragment with no full stop (CLAUDE.md, status tooltips).
## Moved from tests/scene/hud_test.gd: it reads only StatusBubbles' tables, so it needs no room.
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

