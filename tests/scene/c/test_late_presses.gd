extends NetworkStage

## What a person pressed in records the dedicated server read and had no time to walk (#450): a
## jump, a punch or a wild shape's click is done once, with the next record that is walked.

const PERSON := 2
# enough that all but the first two and the last four are late
const BURST := 40
const MID := 10


## A person's wizard on the server, standing on the ground, and alone there.
func _served() -> Wizard:
	var world := await _world_on_the_server([PERSON])
	for node: Node in get_tree().get_nodes_in_group("mobs"):
		node.free()
	var person := world.seats[0]
	for i in range(1, world.seats.size()):
		var wizard: Wizard = world.seats[i]
		if is_instance_valid(wizard):
			if i == 1:
				# keep one inert wizard standing so MatchEnd does not end the test match
				wizard.brain = null
				wizard.set_physics_process(false)
			else:
				wizard.free()
	var hold := world.get_node_or_null(^"StartHold")
	if hold != null:
		hold.free()  # (the world is held until everyone is in, who here never will be)
	get_tree().paused = false
	await _play(person, {}, 60)
	assert_true(person.is_on_floor(), "no ground to jump from")
	return person


## The next records of this person, each with the fields its place is given.
func _records(count: int, fields: Dictionary) -> Array:
	var queue := NetInput.queue_in(Net.queues, PERSON)
	var out: Array = []
	for k in count:
		var record := InputRecord.new()
		record.tick = queue.applied + 1 + k
		for field: String in fields.get(k, {}):
			record.set(field, fields[k][field])
		out.append(record)
	return out


## Gives these records all at once, as a stall does, then idle ones one a tick. Says what the body
## did: how high it rose, and how many jumps, punches and claws it began.
func _burst(person: Wizard, fields: Dictionary) -> Dictionary:
	NetInput.queue_in(Net.queues, PERSON).add(_records(BURST, fields))
	return await _play(person, {}, 60)


func _play(person: Wizard, fields: Dictionary, ticks: int) -> Dictionary:
	var queue := NetInput.queue_in(Net.queues, PERSON)
	var seen := {"rose": 0.0, "jumps": 0, "punches": 0, "claws": 0, "slams": 0}
	var from := person.global_position.y
	var sent := queue.applied + BURST
	var was := _clocks(person)
	for frame in ticks:
		var record := InputRecord.new()
		sent += 1
		record.tick = sent
		for field: String in fields.get(frame, {}):
			record.set(field, fields[frame][field])
		queue.add([record])
		await get_tree().physics_frame
		var now := _clocks(person)
		seen["rose"] = maxf(seen["rose"], from - person.global_position.y)
		seen["jumps"] += 1 if now[0] < -100.0 and was[0] >= -100.0 else 0
		seen["punches"] += 1 if now[1] > was[1] else 0
		seen["claws"] += 1 if now[2] > was[2] else 0
		seen["slams"] += 1 if now[3] > was[3] else 0
		was = now
	return seen


## What moves when the body begins something: its rise or fall, and the clocks of its blows.
func _clocks(person: Wizard) -> Array:
	return [person.velocity.y, person.punch.timers()["cool"], person.bear.timers()["claw_cool"],
		person.golem.timers()["slam_cool"]]


func test_a_jump_pressed_in_a_late_record_is_jumped_once() -> void:
	var person: Wizard = await _served()
	var seen := await _burst(person, {MID: {"jump": true}, MID + 10: {"jump": true}})
	assert_eq(seen["jumps"], 1)
	assert_gt(seen["rose"], 40.0, "a press never let go is a full jump")


func test_a_jump_let_go_in_the_same_stall_is_a_short_one() -> void:
	var person: Wizard = await _served()
	var full := await _burst(person, {MID: {"jump": true}})
	await _play(person, {}, 60)
	var short := await _burst(person, {MID: {"jump": true}, MID + 2: {"jump_released": true}})
	assert_eq(short["jumps"], 1)
	assert_lt(short["rose"], float(full["rose"]) * 0.6, "it was let go, so it is a hop")


func test_a_punch_pressed_in_late_records_is_swung_once() -> void:
	var person: Wizard = await _served()
	var seen := await _burst(person, {MID: {"punch": true}, MID + 20: {"punch": true}})
	assert_eq(seen["punches"], 1)


func test_a_bears_click_made_in_late_records_swipes_once() -> void:
	var person: Wizard = await _served()
	person.bear.begin()
	await _play(person, {}, 10)
	var click := {"buttons": SpellData.LEFT}
	var seen := await _burst(person, {MID: click, MID + 1: click})
	assert_eq(seen["claws"], 1)


## A button held into the stall, let go and pressed again in it: the body never saw it up, and the
## click is still one.
func test_a_bear_clicking_again_within_the_stall_swipes_once() -> void:
	var person: Wizard = await _served()
	person.bear.begin()
	var held := {}
	for k in 90:
		held[k] = {"buttons": SpellData.LEFT}
	await _play(person, held, 90)  # (the first swipe is over, and the button still down)
	for k in [MID, MID + 1, MID + 2]:
		held[k] = {}
	var seen := await _burst(person, held)
	assert_eq(seen["claws"], 1)


func test_a_golems_click_made_in_late_records_swings_once() -> void:
	var person: Wizard = await _served()
	person.golem.begin()
	await _play(person, {}, 240)  # (it has risen and stands)
	var click := {"buttons": SpellData.LEFT}
	var seen := await _burst(person, {MID: click, MID + 1: click})
	assert_eq(seen["slams"], 1)


## A Space typed with the chant box open is a letter's key: nothing jumps.
func test_a_jump_key_in_an_open_chant_box_does_not_jump() -> void:
	var person: Wizard = await _served()
	var seen := await _burst(person, {MID - 2: {"enter": true}, MID: {"jump": true}})
	assert_true(person.chant_box.open, "the box was never opened")
	assert_eq(seen["jumps"], 0)


## A record with these fields.
func _record(fields := {}) -> InputRecord:
	var out := InputRecord.new()
	for field: String in fields:
		out.set(field, fields[field])
	return out


## S held since before the stall, and the let go key with it, are not presses made during it; one
## that goes down during it is.
func test_only_a_key_that_went_down_in_the_stall_is_carried() -> void:
	var owed := NetInput.Presses.new()
	var held := {"drop": true, "dive": true, "let_go": true}
	owed.pay(_record(held))
	owed.keep(_record(held), false)
	var next := _record()
	owed.pay(next)
	assert_eq([next.drop, next.dive, next.let_go], [false, false, false])
	owed.keep(_record(held), false)
	owed.keep(_record(), false)
	next = _record()
	owed.pay(next)
	assert_eq([next.drop, next.dive, next.let_go], [true, true, true])
	next = _record()
	owed.pay(next)
	assert_eq([next.drop, next.dive, next.let_go], [false, false, false], "done twice")


## A jump let go and then pressed again is a jump still held. A release with no press in the stall
## cuts short the jump already walked.
func test_a_jump_and_its_release_are_carried_in_the_order_made() -> void:
	var owed := NetInput.Presses.new()
	owed.keep(_record({"jump": true}), false)
	owed.keep(_record({"jump_released": true}), false)
	owed.keep(_record({"jump": true}), false)
	var next := _record()
	owed.pay(next)
	assert_eq([next.jump, next.jump_released], [true, false])
	owed.keep(_record({"jump_released": true}), false)
	next = _record()
	owed.pay(next)
	assert_eq([next.jump, next.jump_released], [false, true])
	owed.keep(_record({"jump_released": true}), false)
	next = _record({"jump": true})
	owed.pay(next)
	assert_eq([next.jump, next.jump_released], [true, false], "the release was of the jump before")


## Clicks made in a wizard's own body draw, and are read by the hand: none is carried.
func test_a_click_outside_a_wild_shape_is_not_carried() -> void:
	var owed := NetInput.Presses.new()
	owed.keep(_record({"buttons": SpellData.LEFT}), false)
	var next := _record()
	owed.pay(next)
	assert_eq(next.buttons, 0)
