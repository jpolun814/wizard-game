extends GutTest

## On a machine that joined a game the other wizards have no brain either, so "no brain" does not
## name this machine's own wizard: the group "player" does (#389).

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _theirs: Wizard


func before_each() -> void:
	_lab = TestStage.open(self)
	_theirs = WIZARD_SCENE.instantiate()
	_theirs.peer = 77  # another person's
	_lab.add_child(_theirs)
	_lab.move_child(_theirs, 0)  # first in the tree
	await wait_physics_frames(2)
	_theirs.set_physics_process(false)
	_theirs.global_position = _lab.player.global_position + Vector2(400.0, -200.0)


func after_each() -> void:
	for flare: Node in get_tree().get_nodes_in_group("flares"):
		flare.free()
	TestStage.close(_lab)


func test_the_wand_turns_about_this_machines_own_wizard() -> void:
	assert_null(_theirs.brain)
	assert_false(_theirs.is_in_group("player"))
	assert_eq(get_tree().get_first_node_in_group("wizards"), _theirs, "theirs is met first")
	assert_eq(WandCursor._player(), _lab.player)


func test_another_persons_darkvision_lights_nothing_on_this_screen() -> void:
	var dark := Node.new()
	dark.add_to_group("darkness")
	_lab.add_child(dark)
	_lab.rituals.give_sight(_theirs)
	_lab.rituals.give_sight(_lab.player)
	for flare: Flare in get_tree().get_nodes_in_group("flares"):
		var lamps := flare.find_children("*", "PointLight2D", true, false).size()
		assert_eq(lamps, 1 if flare.caster == _lab.player else 0, str(flare.caster.name))
