extends "res://tests/support/brain_test.gd"

## Time held up on an errand: only what brings it no nearer counts (#322), and a wizard that is
## stuck still comes to count as stuck.

const TICK := 0.1  # seconds: longer than a frame, so that few are needed


## On its way to a rival, along level ground from one column to another.
func _hunts(from: int, to: int) -> void:
	_brain.goal = "foe"
	_brain.goals.hunted = 1
	_brain.goals.hunted_to = Vector2i(to, 4)
	_lay(from, to)


func _lay(from: int, to: int) -> void:
	var path: Array[Vector2i] = []
	for x in range(from, to + signi(to - from), signi(to - from)):
		path.append(Vector2i(x, 4))
	_brain.route.set_path(path)


## Walks its route on, a tile a tick, for so many tiles.
func _walks(tiles: int) -> void:
	for _k in tiles:
		_brain.travel._note_progress(TICK)
		_brain.route._next += 1
		if _brain.route.done():
			_brain.goals.progress.way_ended(_brain.route.last())


func _stands(ticks: int) -> void:
	for _k in ticks:
		_brain.travel._note_progress(TICK)


func test_a_second_hunt_of_the_same_rival_is_not_held_up() -> void:
	_hunts(0, 6)
	_walks(6)
	_stands(3)  # (come up with them)
	_hunts(6, 46)
	_walks(30)
	assert_almost_eq(_brain.goals.progress.lost_now(), 0.0, TICK * 1.5, "it lost nothing by walking")


## It turned away before it had come all the way up to them.
func test_a_hunt_taken_up_again_after_the_rival_has_gone_off_is_not_held_up() -> void:
	_hunts(0, 6)
	_walks(4)
	_brain.goal = "explore"
	_lay(4, 9)
	_walks(3)
	_hunts(7, 47)
	_walks(30)
	assert_almost_eq(_brain.goals.progress.lost_now(), 0.0, TICK * 1.5)


## A way over ground it has not seen is walked a stretch at a time, and one may lead round.
func test_a_way_in_stretches_is_not_held_up() -> void:
	_hunts(0, 10)
	_walks(9)
	for k in 4:
		_lay(9 + k * 20, 30 + k * 20)
		_walks(20)
	assert_almost_eq(_brain.goals.progress.lost_now(), 0.0, TICK * 1.5)


func test_a_wizard_that_gets_no_nearer_comes_to_count_as_stuck() -> void:
	_hunts(0, 20)
	_walks(5)
	for _k in 10:  # it takes the same way up again and again, and gets nowhere
		_stands(10)
		_lay(5, 20)
	assert_gt(_brain.goals.progress.lost_now(), 8.5)


## Whoever it hunts walks to and fro past what holds it up: their steps are not its own.
func test_a_wizard_that_is_stuck_counts_as_stuck_though_its_rival_moves() -> void:
	_hunts(0, 20)
	_walks(5)
	for k in 10:
		_stands(10)
		_lay(5, 20 + (k % 3) * 2 - k)
	assert_gt(_brain.goals.progress.lost_now(), 8.5)


## It is thrown back each time it has got so far, and its rival is a step to one side by then.
func test_a_wizard_that_is_thrown_back_counts_as_stuck_though_its_rival_moves() -> void:
	_hunts(0, 20)
	for k in 10:
		_lay(0, 20 + k % 3)
		_walks(5)
		_stands(10)
	assert_gt(_brain.goals.progress.lost_now(), 8.5)


## Its rival comes to it, which is no doing of its own.
func test_what_failed_is_not_forgotten_because_the_rival_comes_nearer() -> void:
	_hunts(0, 20)
	_walks(2)
	_brain.goals.progress.failed(_brain.goals.current_key())
	_lay(2, 10)
	_stands(2)
	assert_eq(_brain.goals.progress.fails.size(), 1)


## It turns to something else and comes back to the same place, no better off.
func test_turning_away_and_back_does_not_forget_that_it_is_stuck() -> void:
	_hunts(0, 20)
	_walks(5)
	_stands(50)
	for _k in 3:
		_brain.goal = "explore"
		_lay(5, 2)
		_walks(2)
		_hunts(3, 20)
		_walks(2)
		_stands(20)
	assert_gt(_brain.goals.progress.lost_now(), 10.0)


## What came to nothing there is remembered when it walks up to it again.
func test_failures_are_not_forgotten_by_coming_near_again() -> void:
	_hunts(0, 6)
	_walks(5)
	_brain.goals.progress.failed(_brain.goals.current_key())
	_lay(1, 6)
	_walks(4)
	assert_gt(_brain.goals.progress.lost_now(), 0.0)
	assert_eq(_brain.goals.progress.fails.size(), 1, "the failure is forgotten")


## It has come up with its rival: that hunt came off, and the next is as likely to as any.
func test_coming_up_with_the_rival_makes_good_what_failed_before() -> void:
	_hunts(0, 6)
	_walks(2)
	_brain.goals.progress.failed(_brain.goals.current_key())
	_walks(4)
	_stands(1)
	assert_eq(_brain.goals.progress.lost_now(), 0.0)


## The walking part of a way by its spells is walked a tile at a time, and each is so much nearer.
func test_walking_a_leg_of_a_way_by_spells_is_not_held_up() -> void:
	_brain.goal = "foe"
	_brain.goals.hunted = 1
	var legs: Array[PlanLeg] = []
	for x in range(1, 31):
		var leg := PlanLeg.new()
		leg.kind = "walk"
		leg.to = Vector2i(x, 4)
		leg.seconds = float(MoveMap.TILE) / Wizard.SPEED
		legs.append(leg)
	_brain.go._legs = legs
	_brain.go._stage = "walk"
	_lay(0, 30)
	_walks(25)
	assert_almost_eq(_brain.goals.progress.lost_now(), 0.0, TICK * 1.5)
