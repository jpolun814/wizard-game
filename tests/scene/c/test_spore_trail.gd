extends GutTest

## Where a cone of spores was, tick by tick, is asked only by a replay, and only a machine that
## predicts replays: it is kept there, and nowhere else.

var _lab: Lab


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(20)


func after_each() -> void:
	Net.server_drives = false
	TestStage.close(_lab)


func test_a_machine_that_replays_keeps_where_the_spores_were() -> void:
	Net.server_drives = true
	var puff := await _spores()
	assert_gt(puff._trail.size(), 5)
	var last: Array = puff._trail[-1]
	var before: Array = puff._trail[-4]
	assert_ne(last[0]["pos"], before[0]["pos"], "each tick its own, not the puffs as they are now")


func test_alone_nothing_is_kept() -> void:
	var puff := await _spores()
	assert_eq(puff._trail.size(), 0)


func _spores() -> SporePuff:
	var puff := SporePuff.new()
	puff.dice = _lab.state.dice.branch()
	puff.caster = _lab.player
	_lab.add_child(puff)
	await wait_physics_frames(10)
	return puff
