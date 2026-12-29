extends NetworkStage

## What the dedicated server keeps of a person's body, told the same on their own machine (#408).

const DELTA := 1.0 / 60.0
const LAG := 6  # ticks between the server's word of a record and its arrival
const PERSON := 2


## What a match records, kept in memory.
class Catcher:
	extends MatchRecorder

	var rows: Array = []

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	func _write(type: String, fields := {}) -> void:
		rows.append([type, fields.duplicate()])


## A person's wizard on their own machine and, standing for the server's copy of it, one driven
## here. Both take the same idle records; the server's word of each arrives LAG ticks later.
class Pair:
	var own: Wizard
	var server: Wizard
	var corrections := 0
	var ignored: Array[String] = []  # (what only a real server would have the copy share)
	var _words := {}  # input tick -> the server's snapshot after it

	func run(tree: SceneTree, ticks: int) -> void:
		for k in ticks:
			await tree.physics_frame
			# (taken as the server takes it: after the last tick and the frame's world, before the next)
			if own.input_tick > 0:
				_words[own.input_tick] = WizardState.snapshot(server)
			server.casting = own.casting  # (both hands are idle)
			WizardStep.tick(server, InputRecord.new(), DELTA)
			WizardPredict.step(own, DELTA)
			var ack := own.input_tick - LAG
			if ack % NetSnapshot.SEND_EVERY == 0 and own.predicted.has(ack) and _words.has(ack):
				var word: Dictionary = _words[ack].duplicate()
				for key: String in ignored:
					word[key] = own.predicted[ack][key]
				if not WizardPredict.agrees(own.predicted[ack], word):
					corrections += 1
				own.correction = {"own": word, "ack": ack}


func _pair() -> Pair:
	var world := await _first_world()
	for node: Node in get_tree().get_nodes_in_group("mobs"):
		node.free()
	for rival: Wizard in world.rivals:
		rival.free()
	_join_the_server()
	var at := world.player.global_position
	var pair := Pair.new()
	pair.own = ArenaSpawns.add_person(world, multiplayer.get_unique_id(), at)
	# (a second person's wizard, driven here: one of add_wizard would be given a brain's thoughts)
	pair.server = ArenaSpawns.add_person(world, PERSON, at)
	pair.server.set_multiplayer_authority(multiplayer.get_unique_id())
	for wizard: Wizard in [pair.own, pair.server]:
		wizard.set_physics_process(false)
		wizard.max_stamina = 100.0
		wizard.stamina = 100.0
	await pair.run(get_tree(), 60)
	pair.corrections = 0
	return pair


func _heals(kind: String, seconds: float) -> void:
	var pair := await _pair()
	pair.server.mending.begin(kind)
	await pair.run(get_tree(), int(seconds * 60.0))
	assert_between(pair.corrections, 0, 1, "%s: corrections while it goes on" % kind)
	assert_gt(pair.own.max_stamina, 105.0, "%s does not mend on their machine" % kind)
	assert_almost_eq(pair.own.max_stamina, pair.server.max_stamina, 1.01)
	assert_eq(pair.own.mending.kind, kind)
	assert_eq(pair.own.asleep, pair.server.asleep)
	pair.corrections = 0
	pair.server.mending.end()
	await pair.run(get_tree(), 60)
	assert_between(pair.corrections, 0, 1, "%s: corrections when it ends" % kind)
	assert_eq(pair.own.mending.kind, "", "%s goes on there" % kind)
	assert_false(pair.own.asleep or pair.own.fainted, "still down")


func test_a_rest_begun_on_the_server_mends_on_the_persons_machine() -> void:
	await _heals("rest", 5.0)


func test_a_breath_begun_on_the_server_mends_on_the_persons_machine() -> void:
	await _heals("breathe", 4.0)


func test_a_mud_mask_begun_on_the_server_mends_on_the_persons_machine() -> void:
	await _heals("mud_mask", 4.0)


func test_a_long_rest_begun_on_the_server_mends_on_the_persons_machine() -> void:
	await _heals("long_rest", 2.0)


func test_a_healing_spring_mends_on_the_persons_machine() -> void:
	var pair := await _pair()
	var spring := HealingSpring.new()
	# (the copy is not wetted: here it is this machine that would say so, and it decides nothing)
	pair.ignored = ["wet_time"]
	spring.caster = pair.server
	spring.position = pair.own.global_position
	pair.own.get_parent().add_child(spring)
	await pair.run(get_tree(), 300)
	assert_between(pair.corrections, 0, 1, "corrections in a spring")
	assert_gt(pair.own.max_stamina, 105.0, "it does not mend on their machine")
	assert_almost_eq(pair.own.max_stamina, pair.server.max_stamina, 1.01)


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
	await wait_physics_frames(5)
	return person


## Whether a blow lands now on the person, from nothing and from a source that has struck before,
## through a veil, and after a second chance.
func _safeties(person: Wizard, source: Node) -> Dictionary:
	return {"grace": person.grace > 0, "source": person.source_grace.has(source.get_instance_id()),
		"second chance": person.untouchable > 0.0, "veil": person.veil_cool > 0.0}


func _strike_all(person: Wizard, source: Node) -> void:
	person.veil = 1
	person.veil_cool = 0.0
	person.take_damage(5)  # (the veil takes it, and the pause begins)
	person.take_damage(5, true, false, source)
	WizardBody.give_grace(person, 0.5)


func test_the_safety_after_a_hit_runs_out_while_their_records_are_late() -> void:
	var person: Wizard = await _served()
	var source := Node.new()
	add_child_autofree(source)
	_strike_all(person, source)
	await wait_physics_frames(40)  # no record comes
	assert_eq(_safeties(person, source),
		{"grace": false, "source": false, "second chance": false, "veil": false})


## With records coming as they should, it is counted once a tick and not once more for each.
func test_the_safety_after_a_hit_lasts_half_a_second_while_records_come() -> void:
	var person: Wizard = await _served()
	var source := Node.new()
	add_child_autofree(source)
	var queue := NetInput.queue_in(Net.queues, PERSON)
	_strike_all(person, source)
	var sent := queue.applied
	for frame in 36:
		sent += 1
		var record := InputRecord.new()
		record.tick = sent
		queue.add([record])
		await get_tree().physics_frame
		if frame == 24:
			assert_eq(_safeties(person, source),
				{"grace": true, "source": true, "second chance": true, "veil": true})
	assert_gt(person.input_tick, 20, "the records are not run")
	assert_eq(_safeties(person, source),
		{"grace": false, "source": false, "second chance": false, "veil": false})


## #440: a server that stalls gets a whole Stone Wall stroke at once, with the ticks after it. There
## is time to walk only a few of those records, and the stroke must be read from them all.
func test_a_stroke_whose_records_all_come_at_once_is_still_cast() -> void:
	var person: Wizard = await _served()
	person.ledger.learn("Stone Wall")
	var spell: Spell = SpellData.spells["Stone Wall"]
	var foot := person.global_position + Vector2(80.0, 4.0)
	var queue := NetInput.queue_in(Net.queues, PERSON)
	var records: Array = []
	for k in 60:
		var record := InputRecord.new()
		record.tick = queue.applied + 1 + k
		if k < 20:
			record.buttons = spell.buttons
			record.cursor = PackedVector2Array([foot + Vector2(20.0, -94.0) * (k / 19.0)])
		records.append(record)
	var release: int = records[20].tick
	var told := [-1]
	WizardHand.ensure_caster(person).cast_resolved.connect(func(_spell: String, _targeting: String,
		_origin: Vector2, _aim: float, _info: Dictionary) -> void:
		told[0] = CastSpawn.record_tick(PERSON))
	queue.add(records)
	await wait_physics_frames(10)
	assert_eq(get_tree().get_nodes_in_group("walls").size(), 1, "the wall was never raised")
	assert_eq(told[0], release, "the cast is told as made on another record than the release")


## What another has put on a body and holds it by.
func _hold(person: Wizard) -> void:
	person.faint(0.5)
	person.rage_time = 0.5
	person.fear_time = 0.5
	WizardMotion.stick_in_ground(person, 0.5)


func _holds(person: Wizard) -> Dictionary:
	return {"faint": person.fainted, "rage": person.rage_time > 0.0,
		"fright": person.fear_time > 0.0, "stuck": person.stuck_time > 0.0}


## #419: they end when whoever put them there has them end, not when the records catch up.
func test_what_holds_a_body_runs_out_while_their_records_are_late() -> void:
	var person: Wizard = await _served()
	_hold(person)
	await wait_physics_frames(40)  # no record comes
	assert_eq(_holds(person), {"faint": false, "rage": false, "fright": false, "stuck": false})


func test_what_holds_a_body_lasts_its_time_while_records_come() -> void:
	var person: Wizard = await _served()
	var queue := NetInput.queue_in(Net.queues, PERSON)
	_hold(person)
	var sent := queue.applied
	for frame in 36:
		sent += 1
		var record := InputRecord.new()
		record.tick = sent
		queue.add([record])
		await get_tree().physics_frame
		if frame == 24:
			assert_eq(_holds(person), {"faint": true, "rage": true, "fright": true, "stuck": true})
	assert_gt(person.input_tick, 20, "the records are not run")
	assert_eq(_holds(person), {"faint": false, "rage": false, "fright": false, "stuck": false})


## A person's shadow takes its own ticks, on the server too.
func test_a_persons_shadow_counts_its_own_clocks_on_the_server() -> void:
	var person: Wizard = await _served()
	var shade := ShadowSelf.stand(person.get_parent() as Arena, person, person.center(), 1)
	assert_false(WizardNet.runs_on_records(shade))
	assert_true(WizardNet.runs_on_records(person))


func test_a_persons_machine_shows_the_servers_safety_without_a_correction() -> void:
	var pair := await _pair()
	pair.server.grace = 30
	pair.server.untouchable = 1.0
	await pair.run(get_tree(), LAG + 4)
	assert_gt(pair.own.grace, 0, "no blink")
	assert_gt(pair.own.untouchable, 0.0)
	assert_eq(pair.corrections, 0, "a safety alone takes nothing back")


func test_a_joined_machine_logs_only_people_as_people() -> void:
	var world := await _first_world()
	_join_the_server()
	var at := world.player.global_position
	var seat_index := 8
	for peer: int in [PERSON, multiplayer.get_unique_id()]:
		ArenaSpawns.add_person(world, peer, at + Vector2(peer % 7 * 30, 0), seat_index)
		seat_index += 1
	var catcher := Catcher.new()
	catcher.arena = world
	world.add_child(catcher)
	catcher._wizards()
	var kinds := {}
	for row: Array in catcher.rows:
		if row[0] == "wizard":
			kinds[row[1]["name"]] = row[1]["kind"]
	assert_eq(kinds.get("Seat8"), "person")
	assert_eq(kinds.get("Seat9"), "person")
