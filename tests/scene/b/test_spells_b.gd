extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _target: Wizard


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_target = WIZARD_SCENE.instantiate()
	_target.name = "SweepTargetB"
	_target.human = false
	_lab.add_child(_target)
	_target.global_position = TestStage.floor_spot(_lab, -6)


func after_all() -> void:
	TestStage.close(_lab)


func test_odd_half_of_spells_cast_and_expose_danger() -> void:
	var all_spells := SpellSweep.sorted_spells()
	var problems: Array[String] = []
	for idx in range(1, all_spells.size(), 2):
		var spell_name := all_spells[idx]
		SpellSweep.cast_and_check(_lab, spell_name, _target, problems)
		await wait_physics_frames(4)
		SpellSweep.verify_danger_nodes(_lab.get_tree(), problems, spell_name)
		if not _lab.player.global_position.is_finite():
			problems.append("%s: player position became non-finite" % spell_name)
		TestStage.clear_transient(_lab)
		await wait_physics_frames(1)
	assert_eq(problems.size(), 0, "Spell sweep B failures:\n%s" % "\n".join(problems))
