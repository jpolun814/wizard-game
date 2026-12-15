extends GdUnitTestSuite
## Layer: scene (a real wizard on the test stage; every creature kind in data/mobs/ is put into it and handed the world's laws and blows).
## Here: each kind is made the way the game makes one (a Mob, `kind` set before it enters the tree), soaked, set alight, and struck with each
## kind of blow the laws name. The rule: nothing throws a script error, and every creature falls when it is harmed enough, except one whose
## data says it never falls. Rules, not numbers: the test harms a creature until it falls; it never reads or writes a figure of the game's.
## Limit: it proves a creature can be hurt and killed, not how it looks or sounds when it is.

const SETTLE_FRAMES := 60
const MAX_BLOWS := 400  # the most blows it takes to kill one creature: a bar this high is about the game's largest creature, so a creature that is still alive after this many is a finding
const SCHOOL_BLOWS := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood"]


func _kinds() -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/mobs"):
		if file.ends_with(".tres"):
			found.append(file.get_basename())
	found.sort()
	return found


func test_every_creature_kind_can_be_hurt_by_every_school_and_dies() -> void:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var problems := PackedStringArray()
	var judged := 0
	for kind in _kinds():
		print("PROGRESS creature %s" % kind)  # (the runner kills a job whose log is silent for five minutes)
		var mob: Mob = load("res://scenes/mob.tscn").instantiate()
		mob.kind = kind
		arena.add_child(mob)
		mob.global_position = arena.player.global_position + Vector2(200.0, 0.0)
		await SuiteRoom.frames(self, 5)
		Substances.soak(mob)
		Substances.ignite(mob)
		for school in SCHOOL_BLOWS:
			mob.take_damage(1, school)
		var blows := 0
		while not mob.is_dead() and blows < MAX_BLOWS:
			mob.take_damage(10, "Fire")
			blows += 1
			await SuiteRoom.frames(self, 1)
		# A creature whose data says it never falls (effect "dummy": the dummy and the turret, "Never falls." in their description) is judged the
		# other way: it must still stand after the blows. Every other creature must be dead.
		var data: MobKind = load("res://data/mobs/%s.tres" % kind)
		var never_falls := data.effect == "dummy"
		if never_falls and mob.is_dead():
			problems.append("%s: its data says it never falls, but it died" % kind)
		elif not never_falls and not mob.is_dead():
			problems.append("%s: still alive after %d blows (health %d)" % [kind, MAX_BLOWS, mob.hp])
		judged += 1  # counted only once the kind's verdict is in: a kind skipped by an early exit is not judged
		mob.queue_free()
		await SuiteRoom.frames(self, 2)
	# A loop over nothing passes: the kinds must be found, and every one of the data files judged.
	assert_int(judged).override_failure_message("no creature kinds were judged (data/mobs has %d)" % _kinds().size()).is_equal(_kinds().size())
	assert_int(judged).override_failure_message("the data has no creature kinds to judge").is_greater(0)
	assert_array(problems) \
		.override_failure_message("%d creature kinds cannot be killed:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()
