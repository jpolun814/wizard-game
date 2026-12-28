extends GutTest

## The motes of a heal over time are seen by others (#419): the machine that drives the wizard marks
## it, and a likeness shows what the mark says, however late it came to be.

var _lab: Lab
var _likeness: Wizard


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(20)
	_likeness = ArenaSpawns.add_person(_lab, 5, TestStage.floor_spot(_lab, -7))
	_likeness.set_multiplayer_authority(2)
	_likeness.net_position = _likeness.global_position


func after_each() -> void:
	TestStage.close(_lab)


func test_a_heal_over_time_shows_on_the_likeness_for_as_long_as_it_goes_on() -> void:
	var driven := _lab.player
	for kind: String in ["breathe", "mud_mask"]:
		driven.max_stamina = 100.0
		if kind == "breathe":
			SelfMending.breathe(driven)
		else:
			SelfMending.mud_mask(driven)
		await _tell()
		assert_eq(_motes(), [kind], "shown")
		await wait_physics_frames(10)
		assert_eq(_motes(), [kind], "and one of them, not one a frame")
		driven.mending.end()
		await _tell()
		assert_eq(_motes(), [], "gone with the heal")


func test_the_motes_of_one_who_is_faded_from_sight_are_not_seen() -> void:
	var driven := _lab.player
	driven.max_stamina = 100.0
	SelfMending.breathe(driven)
	driven.fade_time = 10.0
	await _tell()
	assert_eq(_motes(), ["breathe"])
	for child: Node in _likeness.get_children():
		if child is MendAura:
			assert_false((child as MendAura).is_visible_in_tree(), "hidden with the body")


## What the synchronizer would carry, carried.
func _tell() -> void:
	WizardNet.tell_others(_lab.player)
	_likeness.marks = _lab.player.marks
	await wait_physics_frames(3)


func _motes() -> Array:
	var kinds: Array = []
	for child: Node in _likeness.get_children():
		if child is MendAura and not child.is_queued_for_deletion():
			kinds.append((child as MendAura).kind)
	return kinds
