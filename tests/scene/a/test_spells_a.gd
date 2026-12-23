extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _target: Wizard


## A room of its own for each test: what one leaves on the wizard (a golem holds its breath and
## cannot chant) must not reach the next.
func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_target = WIZARD_SCENE.instantiate()
	_target.name = "SweepTarget"
	_target.human = false
	_lab.add_child(_target)
	_target.global_position = TestStage.floor_spot(_lab, -6)


func after_each() -> void:
	TestStage.close(_lab)


func test_even_half_of_spells_cast_and_expose_danger() -> void:
	var all_spells := SpellSweep.sorted_spells()
	var problems: Array[String] = []
	for idx in range(0, all_spells.size(), 2):
		var spell_name := all_spells[idx]
		SpellSweep.cast_and_check(_lab, spell_name, _target, problems)
		await wait_physics_frames(4)
		SpellSweep.verify_danger_nodes(_lab.get_tree(), problems, spell_name)
		if not _lab.player.global_position.is_finite():
			problems.append("%s: player position became non-finite" % spell_name)
		TestStage.clear_transient(_lab)
		await wait_physics_frames(1)
	assert_eq(problems.size(), 0, "Spell sweep A failures:\n%s" % "\n".join(problems))


func test_all_chants_backfire_and_breath_lock() -> void:
	var problems: Array[String] = []
	var spot := TestStage.floor_spot(_lab, -10)
	var wizard := _lab.player
	for chant_id: String in RitualInput.RITUALS:
		TestStage.reset_wizard(wizard, spot)
		wizard.lungs.air = Lungs.BREATH
		wizard.deep_breath_time = 0.0
		var ok := _lab.rituals.said(wizard, chant_id, 1.0, false)
		if not ok:
			problems.append("chant %s failed at accuracy 1.0" % chant_id)
		await wait_physics_frames(1)

	# Low accuracy must backfire and deal damage.
	TestStage.reset_wizard(wizard, spot)
	var before_hp := wizard.max_stamina
	var backfired_ok := _lab.rituals.said(wizard, "mending", 0.2, false)
	assert_false(backfired_ok)
	assert_lt(wizard.max_stamina, before_hp, "Garbled chant must deal backfire damage")

	# Holding breath must intentionally lock out chanting (owner design).
	TestStage.reset_wizard(wizard, spot)
	wizard.deep_breath_time = 5.0
	assert_false(_lab.rituals.said(wizard, "mending", 1.0, false))
	wizard.deep_breath_time = 0.0
	assert_eq(problems.size(), 0, "Chant sweep failures:\n%s" % "\n".join(problems))
