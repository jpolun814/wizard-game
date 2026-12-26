extends NetworkStage

## The casts a person's machine makes ahead of the dedicated server, and what the server's answer
## does to each: it stands, gives way to the server's own, or is taken back.


## Two casts are on their way to the dedicated server, which refuses one of them.
func test_a_refused_cast_takes_back_that_cast_and_no_other() -> void:
	var world := await _first_world()
	var caster := world.player
	for refused in 2:
		caster.casts_made = 0
		_cast_ahead(world, "Berry Bush", 10)
		_cast_ahead(world, "Decoy", 20)
		var tick: int = [11, 20][refused]
		# (the server's count does not rise for the one it refuses)
		world.casting.told("said", "Not enough stamina", Color.WHITE, false, 0.9, tick, refused + 1)
		world.casting.told("alarm", "", Color.WHITE, false, 0.9, tick, refused + 1)
		assert_eq(_live("food"), refused, "the bush, with cast %d refused" % refused)
		assert_eq(_live("decoys"), 0, "the decoy, with cast %d refused" % refused)
		assert_eq(caster.casts_made, refused)
		if refused == 0:
			# the server made the second: its first
			var luck := world.state.dice.luck_of(String(caster.name), 0)
			var cast: Node = world.casts.call(&"_make", ["Decoy", "positional",
				caster.global_position, 0.0, {"number": 1}, String(caster.name), luck, [], {1: 20}])
			assert_eq(_live("decoys"), 1)
			assert_eq(caster.casts_made, 1)
			cast.free()
		_clear(["food", "decoys"])


## A cast made ahead of the dedicated server is counted when the server's answer comes, once,
## whether the server's cast is the one made here or takes its place; one it refuses, or never
## answers, is not counted at all.
func test_a_cast_made_ahead_is_counted_once_and_only_if_the_server_makes_it() -> void:
	var world := await _first_world()
	_own_library()
	world.player.ledger = Ledger.of(["Decoy", "Glowcap", "Berry Bush"])
	for answer: String in ["the same", "on another tick", "as another spell", "refused", "never"]:
		_forget_casts(world)
		_cast_ahead(world, "Decoy", Net.input_ticks + 20)
		assert_eq(_counted(world, "Decoy"), [0, 0, false], "before the answer")
		var spell := "Glowcap" if answer == "as another spell" else "Decoy"
		var cast: CastNode = null
		if answer == "refused":
			_told(world, "said", Net.input_ticks + 20, 1)
		elif answer == "never":
			Net.input_ticks += CastSpawn.PREDICTION_TICKS + 30
			await wait_physics_frames(2)
		else:
			var later := 6 if answer == "on another tick" else 0
			cast = _servers_cast(world, spell, 1, Net.input_ticks + 20 + later)
		var made := 0 if answer in ["refused", "never"] else 1
		assert_eq(_counted(world, spell), [made, made, made == 1], answer)
		if spell != "Decoy":
			assert_eq(_counted(world, "Decoy"), [0, 0, false], answer)
		_clear(["decoys", "glowcaps"])
		if cast != null:
			cast.free()
		world.casts.reject_after(0)
	Net.input_ticks = 0
	_give_back_library()


## Records lost round the release make the server end a stroke many ticks after this machine did,
## and its refusal must still find the cast it refuses.
func test_a_cast_refused_many_ticks_late_goes() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	_told(world, "said", 26, 1)
	assert_eq(_live("decoys"), 0)
	assert_eq(world.player.casts_made, 0)


## A stroke the server drops without a word to the person (they were frozen or out cold there)
## takes back the cast made ahead of it too.
func test_a_stroke_the_server_drops_in_silence_takes_back_its_cast() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	_told(world, "refused", 20, 1)
	assert_eq(_live("decoys"), 0)


## A refusal of an earlier stroke, which was never cast here, leaves the cast that is waiting.
func test_an_earlier_refusal_with_the_same_number_leaves_the_later_cast() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	_told(world, "misfire", 10, 1)
	assert_eq(_live("decoys"), 1)


func _forget_casts(world: World) -> void:
	_own_library()
	world.player.ledger.cast = {}
	world.state.stats.cast_by_spell = {}
	world.player.casts_made = 0


## How often a cast of this spell is in the Library and in the match's figures, and whether the
## book has it as cast.
func _counted(world: World, spell: String) -> Array:
	return [int(Library.stats()["casts"].get(spell, 0)),
		int(world.state.stats.cast_by_spell.get(spell, 0)), world.player.ledger.has_cast(spell)]


## What the dedicated server says of the stroke it took on this tick, whose cast would have had
## this number.
func _told(world: World, kind: String, tick: int, number: int) -> void:
	world.casting.told(kind, "", Color.WHITE, false, 0.9, tick, number)


## Records are lost round the release of a stroke, so the server ends it on a later tick than the
## player's machine did: its cast takes the place of the one made ahead, under the one name both
## machines know it by.
func test_a_cast_the_server_made_on_another_tick_leaves_no_twin() -> void:
	var world := await _first_world()
	for spell: String in ["Decoy", "Stone Wall", "Glowcap"]:
		world.player.casts_made = 0
		_cast_ahead(world, spell, 20)
		_cast_ahead(world, "Berry Bush", 60)  # (its answer is still to come)
		var cast := _servers_cast(world, spell, 1, 26)
		var group: String = {"Decoy": "decoys", "Stone Wall": "walls", "Glowcap": "glowcaps"}[spell]
		assert_eq(_live(group), 1, spell)
		assert_eq(String(_named(cast.made).name),
			"%s_%s_1" % [spell.replace(" ", ""), world.player.name])
		assert_eq(_live("food"), 1, "the bush made ahead after it")
		assert_eq(world.player.casts_made, 2)
		_clear(["decoys", "walls", "glowcaps", "food"])
		cast.free()
		world.casts.reject_after(0)


## The server read another spell in what it had of the stroke.
func test_a_cast_the_server_read_as_another_spell_takes_the_place_of_the_one_made_ahead() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	var cast := _servers_cast(world, "Glowcap", 1, 26)
	assert_eq(_live("decoys"), 0)
	assert_eq(_live("glowcaps"), 1)
	assert_eq(world.player.casts_made, 1)
	cast.free()


## A whole stroke was lost, so the server's first cast is the one this machine counted second.
func test_a_cast_the_server_never_heard_of_goes_when_a_later_one_is_answered() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Berry Bush", 20)
	_cast_ahead(world, "Decoy", 60)
	var cast := _servers_cast(world, "Decoy", 1, 60)
	assert_eq(_live("food"), 0)
	assert_eq(_live("decoys"), 1)
	assert_eq(String(_named(cast.made).name), "Decoy_%s_1" % world.player.name)
	assert_eq(world.player.casts_made, 1)
	cast.free()


## The server's own cast of this number as it reaches the player's machine: made on this tick of
## the player's records.
func _servers_cast(world: World, spell: String, number: int, tick: int) -> CastNode:
	var caster := world.player
	return world.casts.call(&"_make", [spell, "positional", caster.global_position, 0.0,
		{"number": number}, String(caster.name),
		world.state.dice.luck_of(String(caster.name), number - 1), [], {1: tick}])


func _clear(groups: Array[String]) -> void:
	for group in groups:
		for node: Node in get_tree().get_nodes_in_group(group):
			node.free()


## A stroke that means nothing, or one this machine refused as well, was never cast here.
func test_a_misfire_takes_back_no_cast() -> void:
	var world := await _first_world()
	_cast_ahead(world, "Decoy", 20)
	world.casting.told("misfire", "", Color.WHITE, false, 0.9, 40, 2)
	assert_eq(_live("decoys"), 1)


## The player's own cast, made on their machine as it goes to the server, on this tick.
func _cast_ahead(world: World, spell: String, tick: int) -> void:
	var caster := world.player
	caster.input_tick = tick
	world.casts.predict(spell, "positional", caster.global_position, 0.0,
		{"number": caster.casts_made + 1}, caster,
		world.state.dice.luck_of(String(caster.name), caster.casts_made))


func _live(group: String) -> int:
	return get_tree().get_nodes_in_group(group).filter(
		func(node: Node) -> bool: return not node.is_queued_for_deletion()).size()
