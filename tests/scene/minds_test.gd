extends GdUnitTestSuite
## Layer: scene (a real world is run frame by frame, from the seed).
## Here: every AI wizard reads the same world in a tick whatever its place in the scene tree (docs/handoff/28_server_bot_audit.md, C6; `Minds`).
## Two brains in sight of each other are run in either order in the tree. Before `Minds`, the brain earlier in the tree had moved and cast when the next
## one looked.

const SETTLE_FRAMES := 20


func before_test() -> void:
	Net.dedicated = true  # (set back in after_test: the autoload outlives the test)


func after_test() -> void:
	Net.dedicated = false


## Two brains in sight of each other, one of whom moves: what each knows of the other's place when it thinks is where the other stood at the end of
## the last tick, whichever of them is first in the tree (`known[...]["at"]` is taken while thinking). With the brains thinking one after another
## in their wizards' own turns, the later one would know the earlier one's place a step on.
func _watch_pair(swap: bool) -> Dictionary:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 2
	var host := await SuiteRoom.open_node(self, stage)
	var arena := host.current as Arena
	var pair: Array[Wizard] = []
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard.brain != null and pair.size() < 2:
			pair.append(wizard)
	for wizard in pair:
		wizard.brain.set_level(BrainLevel.LEVELS)
	var result := {"looks": 0, "late": 0, "moved": 0}
	if pair.size() < 2:
		host.queue_free()
		await SuiteRoom.frames(self, 2)
		return result
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if not pair.has(wizard):
			wizard.brain = null
	if swap:
		var low := mini(pair[0].get_index(), pair[1].get_index())
		var high := maxi(pair[0].get_index(), pair[1].get_index())
		var early: Wizard = pair[0] if pair[0].get_index() == low else pair[1]
		var late: Wizard = pair[1] if early == pair[0] else pair[0]
		arena.move_child(late, low)
		arena.move_child(early, high)
	pair[1].global_position = pair[0].global_position + Vector2(90.0, 0.0)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var before := {pair[0]: pair[0].global_position, pair[1]: pair[1].global_position}
	var last := {}  # each wizard -> the record it had of the other at the last tick, to tell a new look from an old one
	# A look already in a brain's record before the watch began (the rivals see each other while the room settles) has no `before` to
	# be judged against, so it is not counted as a look of this watch: seed `last` with it, and count only looks made during the watch.
	for k in 2:
		var me0 := pair[k]
		last[me0] = me0.brain.sight.known.get(pair[1 - k].get_instance_id(), {})
	for tick in 120:
		await SuiteRoom.frames(self, 1)
		for k in 2:
			var me := pair[k]
			var other := pair[1 - k]
			var entry: Dictionary = me.brain.sight.known.get(other.get_instance_id(), {})
			var fresh: bool = not entry.is_empty() and not is_same(entry, last.get(me, null))
			last[me] = entry
			if fresh and float(entry["age"]) <= 0.0:
				result["looks"] += 1
				if (entry["at"] as Vector2).distance_to(before[other]) > 0.01:
					result["late"] += 1
				if other.global_position.distance_to(before[other]) > 0.01:
					result["moved"] += 1
		before = {pair[0]: pair[0].global_position, pair[1]: pair[1].global_position}
	host.queue_free()
	await SuiteRoom.frames(self, 2)
	return result


func test_a_brain_reads_where_the_other_stood_at_the_end_of_the_last_tick_in_either_order() -> void:
	for swap in [false, true]:
		var seen := await _watch_pair(swap)
		assert_int(seen["looks"]).override_failure_message("the two brains never saw each other (swap %s): the probe is blind" % swap).is_greater(5)
		assert_int(seen["moved"]).override_failure_message("neither moved while in sight (swap %s): the probe cannot tell the orders apart" % swap).is_greater(0)
		assert_int(seen["late"]).override_failure_message("a brain knew another's place a step on, from this tick's own move (swap %s)" % swap).is_equal(0)
