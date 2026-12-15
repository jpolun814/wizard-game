extends GdUnitTestSuite
## Layer: scene (a real waiting room with a real wizard). The laws of water and fire on the wizard's own body, not a stand-in:
## wet then set alight does not burn; burning then soaked stops burning.
## Not covered yet (said in the report): every state in BodyStates.TABLE put on and cleared through the way the game applies it. The game's
## public way for most of them is the strikes/helps data of a spell (Wizard.apply_debuff covers only some kinds), so the chapter's "ask if there
## is no public way" applies and is left to the owner.

const SETTLE_FRAMES := 90


func _wizard() -> Wizard:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var wizard: Wizard = (host.current as Arena).player
	wizard.infinite_time = 0.0
	return wizard


func test_a_wet_wizard_cannot_be_set_alight() -> void:
	var wizard := await _wizard()
	Substances.soak(wizard)
	Substances.ignite(wizard)
	await SuiteRoom.frames(self, 5)
	assert_bool(wizard.is_burning()).override_failure_message("a wet wizard was set alight and is burning").is_false()


func test_a_burning_wizard_is_put_out_by_water() -> void:
	var wizard := await _wizard()
	Substances.ignite(wizard)
	assert_bool(wizard.is_burning()).override_failure_message("the wizard did not catch fire to begin with").is_true()
	Substances.soak(wizard)
	await SuiteRoom.frames(self, 5)
	assert_bool(wizard.is_burning()).override_failure_message("water did not put out the wizard's fire").is_false()
	assert_bool(wizard.is_wet()).override_failure_message("the wizard was put out but is not wet").is_true()


## Every state the game has a public way to put on a wizard: the way the game's own spells and terrain do it (Wizard.apply_debuff, freeze,
## grant_haste, faint, and Substances for the wet, the burning and the oiled). Each must show on the wizard's bubbles straight after. The states
## with no public way are listed in the report, not guessed at here.
const PUBLIC_WAYS := {
	"slowed": "slow",       # apply_debuff("slow", ...)
	"dazed": "daze",        # apply_debuff("daze", ...)
	"tangled": "tangle",    # apply_debuff("tangle", ...)
	"silenced": "mute",     # apply_debuff("mute", ...): the silence of a muted wizard
	"hasted": "haste",      # grant_haste
	"frozen": "freeze",     # freeze
	"unconscious": "faint",  # faint
	"wet": "soak",          # Substances.soak
	"burning": "ignite",    # Substances.ignite
	"oiled": "oil",         # Substances.oil
}


func test_every_state_with_a_public_way_shows_on_the_bubbles() -> void:
	var problems := PackedStringArray()
	for state in PUBLIC_WAYS:
		var wizard := await _wizard()
		match PUBLIC_WAYS[state]:
			"slow": wizard.apply_debuff("slow", 5.0)
			"daze": wizard.apply_debuff("daze", 5.0)
			"tangle": wizard.apply_debuff("tangle", 5.0)
			"mute": wizard.apply_debuff("mute", 5.0)
			"haste": WizardStatus.grant_haste(wizard, 5.0)
			"freeze": wizard.freeze(5.0)
			"faint": wizard.faint()
			"soak": Substances.soak(wizard)
			"ignite": Substances.ignite(wizard)
			"oil": Substances.oil(wizard)
		await SuiteRoom.frames(self, 3)
		if not wizard.bubbles.states().has(state):
			problems.append("%s: put on the wizard (%s), it does not show on the bubbles (the bubbles show %s)" % [state, PUBLIC_WAYS[state], str(wizard.bubbles.states().keys())])
		wizard.get_parent().queue_free()
		await SuiteRoom.frames(self, 2)
	assert_array(problems).override_failure_message("%d states do not show:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


## What the other machines are sent (Wizard.shown_states): every state with a public way to put it on,
## with its clock where it has one. A machine that is not the driver shows exactly this (see StatusBubbles).
func test_the_driving_machine_sends_every_state_with_its_clock() -> void:
	var problems := PackedStringArray()
	for state in PUBLIC_WAYS:
		var wizard := await _wizard()
		match PUBLIC_WAYS[state]:
			"slow": wizard.apply_debuff("slow", 5.0)
			"daze": wizard.apply_debuff("daze", 5.0)
			"tangle": wizard.apply_debuff("tangle", 5.0)
			"mute": wizard.apply_debuff("mute", 5.0)
			"haste": WizardStatus.grant_haste(wizard, 5.0)
			"freeze": wizard.freeze(5.0)
			"faint": wizard.faint()
			"soak": Substances.soak(wizard)
			"ignite": Substances.ignite(wizard)
			"oil": Substances.oil(wizard)
		await SuiteRoom.frames(self, 3)
		if not wizard.shown_states.has(state):
			problems.append("%s: not sent to the other machines (sent: %s)" % [state, str(wizard.shown_states.keys())])
		wizard.get_parent().queue_free()
		await SuiteRoom.frames(self, 2)
	assert_array(problems).override_failure_message("%d states are not sent:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_a_timed_state_is_sent_with_its_seconds_left() -> void:
	var wizard := await _wizard()
	wizard.apply_debuff("slow", 5.0)
	await SuiteRoom.frames(self, 3)
	var left: float = wizard.shown_states.get("slowed", -2.0)
	assert_float(left).override_failure_message("slowed was sent as %s, not about 5 seconds" % left).is_between(4.0, 5.0)
