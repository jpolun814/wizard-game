extends GdUnitTestSuite
## Layer: audit (a loop over every state of a kind: every state in BodyStates.TABLE, so one added later is covered the day it is added).
## Here: each state the body can be in is shown to the player (an icon's place in StatusBubbles.ORDER, a name, a tooltip), and every state a spell
## puts on or takes off someone is a state the game knows. Rules, not numbers: nothing pins how long a state lasts.
## Status tooltips say what the state does, as short fragments with no full stops (CLAUDE.md, player-facing words).


func test_every_state_in_the_body_table_is_shown_with_a_name_and_a_tip() -> void:
	var problems := PackedStringArray()
	for state: String in BodyStates.TABLE:
		if not StatusBubbles.ORDER.has(state):
			problems.append("%s: not in StatusBubbles.ORDER, so no bubble is drawn for it" % state)
		if not StatusBubbles.NAMES.has(state):
			problems.append("%s: no name in StatusBubbles.NAMES" % state)
		if not StatusBubbles.TIPS.has(state):
			problems.append("%s: no tooltip in StatusBubbles.TIPS" % state)
	assert_array(problems) \
		.override_failure_message("%d states are not shown in full:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_every_bubble_has_a_state_the_body_table_knows() -> void:
	var problems := PackedStringArray()
	for state: String in StatusBubbles.ORDER:
		if not BodyStates.TABLE.has(state) and not StatusBubbles.NAMES.has(state):
			problems.append("%s is drawn as a bubble but is not a state anywhere" % state)
	assert_array(problems).override_failure_message("%d bubbles name no state:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_state_a_spell_applies_or_removes_is_a_known_state() -> void:
	var problems := PackedStringArray()
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		for state in spell.applies + spell.removes:
			if not StatusBubbles.NAMES.has(state) and not BodyStates.TABLE.has(state):
				problems.append("%s names the state '%s', which the game does not have" % [spell_name, state])
	assert_array(problems).override_failure_message("%d spell states are unknown:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_tooltip_says_what_the_state_does_with_no_full_stop() -> void:
	# CLAUDE.md: status tooltips are short fragments with no full stop at their end.
	var problems := PackedStringArray()
	for state: String in StatusBubbles.TIPS:
		var tip: String = str(StatusBubbles.TIPS[state]).strip_edges()
		if tip == "":
			problems.append("%s: its tooltip is empty" % state)
		elif tip.ends_with("."):
			problems.append("%s: its tooltip ends with a full stop: '%s'" % [state, tip])
	assert_array(problems).override_failure_message("%d tooltips break the rule:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
