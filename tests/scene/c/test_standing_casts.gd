extends GutTest

## #350: one who comes into the waiting room late is shown what spells have left standing there.
## Every spell is cast, what it leaves is told of as it would be to a newcomer (through the bytes a
## message is), taken away, and made again as the newcomer's machine makes it.

# frames after a cast before the room is looked at: past every wall's and plant's growing
const SETTLE := 45

var _lab: Lab
var _rival: Wizard
var _room: Array[Node] = []  # what was in the room before any spell


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(20)
	_rival = ArenaSpawns.add_person(_lab, 5, TestStage.floor_spot(_lab, -7))
	_rival.set_multiplayer_authority(multiplayer.get_unique_id())
	_rival.set_physics_process(false)
	_room = _lab.get_children()


func after_each() -> void:
	Net.scene = ""
	Net._scenes = {}
	Net._later = {}
	TestStage.close(_lab)


func test_what_every_spell_leaves_standing_is_made_again() -> void:
	var table: Array[String] = []
	var problems: Array[String] = []
	for spell: String in SpellSweep.sorted_spells():
		await _clear()
		_cast(spell)
		await wait_physics_frames(2)
		if _lab.standing._casts.any(func(cast: Dictionary) -> bool: return cast["data"][0] == spell):
			# (a hound is at its page and gone within a second)
			await wait_physics_frames(1 if spell == "Bloodhound" else SETTLE - 2)
		var kept: Array = _lab.standing._casts.filter(func(cast: Dictionary) -> bool:
			return cast["data"][0] == spell)
		if kept.is_empty():
			table.append("%s: nothing standing" % spell)
			continue
		table.append("%s: %s" % [spell, _again(spell, kept.back(), problems)])
	print("\n".join(table))
	assert_eq(problems, [] as Array[String], "\n".join(problems))


func test_a_worn_wall_and_a_burning_plant_are_shown_as_they_are() -> void:
	await _clear()
	var wall := (await _remade("Stone Wall", func(thing: Node) -> void:
		thing.struck(thing._health * 0.6, thing.global_position))) as StoneWall
	assert_lt(wall._health, wall._max_health * 0.5, "the wall is whole again")
	await _clear()
	var thorns := (await _remade("Bramble", func(thing: Node) -> void:
		thing.heard([thing._box]))) as Bramble
	assert_true(thorns.is_burning(), "the thorns are not on fire")


func test_what_stands_of_one_who_has_left_is_made_again() -> void:
	await _clear()
	_cast("Stone Wall")
	await wait_physics_frames(SETTLE)
	var cast: Dictionary = _lab.standing._casts.back()
	var states := [StandingCasts.state_of(cast["things"][0], cast["born"][0])]
	var data: Array = cast["data"].duplicate()
	data[5] = "Wizard99"
	_take_away()
	assert_eq(_lab.standing.make(data, states).size(), 1)


func test_ice_on_water_thaws_when_it_would_have() -> void:
	await _clear()
	_cast_on_water("Frost Bridge")
	await wait_physics_frames(SETTLE)
	var cast: Dictionary = _lab.standing._casts.back()
	var states := [StandingCasts.state_of(cast["things"][0], cast["born"][0])]
	var pond := get_tree().get_first_node_in_group("ponds") as Pond
	var whole := float(pond._slabs[0]["thaws"])
	for slab: Dictionary in pond._slabs:
		slab["body"].queue_free()
	pond._slabs.clear()  # (the newcomer's pond has no ice on it yet)
	cast["things"][0].queue_free()
	_lab.standing.make(cast["data"], states)
	assert_eq(pond._slabs.size(), 1, "no ice on the pond")
	var slab: Dictionary = pond._slabs[0]
	assert_lt(float(slab["thaws"]), whole - SETTLE / 120.0, "it has its whole time again")


## #419: what is on its way out goes for a newcomer too, when it goes for everyone else.
func test_what_is_on_its_way_out_goes_for_a_newcomer_too() -> void:
	var ways := {
		"Blizzard": func(thing: Node) -> void: thing.dissipate(),
		"Hailstorm": func(thing: Node) -> void: thing.dissipate(),
		"Insect Plague": func(thing: Node) -> void: thing.disperse(),
		"Immortal Snail": func(thing: Node) -> void: thing.heard([]),
		"Flaming Sphere": func(thing: Node) -> void: thing._go_out(true),
	}
	for spell: String in ways:
		await _clear()
		var made: Node = await _remade(spell, ways[spell])
		var fires := made.is_in_group("fires")
		# (the longest of these takes 1.2 s)
		await wait_physics_frames(ceili(1.3 * Engine.physics_ticks_per_second))
		assert_false(is_instance_valid(made), "%s is still there" % spell)
		assert_false(fires, "%s is still a fire" % spell)


func test_a_sphere_has_no_more_way_before_it_for_a_newcomer() -> void:
	await _clear()
	var had := {}
	var sphere := (await _remade("Flaming Sphere", func(thing: Node) -> void:
		had["rolled"] = thing._rolled)) as FlamingSphere
	assert_gt(had["rolled"], 0.0)
	assert_gt(sphere._rolled, had["rolled"], "it has its whole way before it again")


func test_sunk_lily_pads_carry_no_newcomer() -> void:
	await _clear()
	var made := await _remade("Lily Pads", func(thing: Node) -> void: thing.sink())
	var platforms := made.find_children("*", "StaticBody2D", true, false)
	assert_eq(platforms.size(), 0, "there are still platforms under the sunk pads")


func test_a_hound_is_told_with_the_page_in_its_mouth() -> void:
	await _clear()
	_cast("Bloodhound")
	await wait_physics_frames(2)
	var sent := _lab.get_children().filter(func(node: Node) -> bool:
		return node is PagePickup and not _room.has(node))
	var page := sent[0] as PagePickup
	page.name = "PageSent"
	var cast: Dictionary = _lab.standing._casts.back()
	var hound: Node = cast["things"][0]
	hound.page = page
	hound.carrying = true
	var states := [StandingCasts.state_of(hound, cast["born"][0])]
	var data: Array = cast["data"]
	_take_away()
	var made: Node = _lab.standing.make(data, states)[0]
	assert_true(made.carrying, "it has nothing in its mouth")
	assert_eq(made.page, page)
	made._leave()
	states = [StandingCasts.state_of(made, cast["born"][0])]
	_take_away()
	made = _lab.standing.make(data, states)[0]
	assert_false(made.is_in_group("mobs"), "one that is leaving can still be hit")
	await wait_physics_frames(ceili(1.3 * Engine.physics_ticks_per_second))
	assert_false(is_instance_valid(made), "one that is leaving is still there")


## #419: the oil is gone once it is lit, and the fire it has become is no cast's.
func test_the_ground_lit_oil_leaves_burning_is_told() -> void:
	await _clear()
	_cast_from("Oil Slick", TestStage.floor_spot(_lab, -20))
	await wait_physics_frames(SETTLE)
	var cast: Dictionary = _lab.standing._casts.back()
	cast["things"][0]._go_up()
	await wait_physics_frames(SETTLE)
	var had := _patches()
	assert_gt(had.size(), 0, "nothing burns where the oil was")
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.patches()))
	_take_away()
	for patch: Hazard in had:
		patch.free()
	_lab.standing._left_burning(told)
	_lab.standing._left_burning(told)  # (told again by another machine)
	await wait_physics_frames(2)
	var made := _patches()
	assert_eq(made.size(), had.size(), "not the patches there were")
	assert_almost_eq(made[0].global_position.x, float(told[0]["at"].x), 1.0)
	assert_eq(made[0].width, told[0]["values"]["width"])
	assert_gt(made[0]._age, float(told[0]["values"]["_age"]) - 0.01, "it has its whole time again")


func _patches() -> Array:
	return get_tree().get_nodes_in_group("fires").filter(func(node: Node) -> bool:
		return node is Hazard and not node.is_queued_for_deletion())


## #419: the copy of its caster's familiar is the decoy's, as its look is, and stays with it.
func test_the_familiar_of_a_decoy_whose_caster_has_left_is_there() -> void:
	await _clear()
	var spot := TestStage.floor_spot(_lab, -10)
	TestStage.reset_wizard(_lab.player, spot)
	_lab.player.ledger.set_familiar("Fire")
	_lab.casting.by("Decoy", SpellData.spells["Decoy"].targeting, spot, 0.0,
		SpellSweep.info_for("Decoy", _lab.player, spot), _lab.player)
	await wait_physics_frames(SETTLE)
	var cast: Dictionary = _lab.standing._casts.back()
	var states := [StandingCasts.state_of(cast["things"][0], cast["born"][0])]
	var data: Array = cast["data"].duplicate()
	data[5] = "Wizard99"
	_take_away()
	await wait_physics_frames(10)  # (the old copy goes with the old decoy)
	var decoy: Node = _lab.standing.make(data, states)[0]
	await wait_physics_frames(2)
	var copies := _lab.get_children().filter(func(node: Node) -> bool:
		return node is Familiar and node.wizard == decoy)
	assert_eq(copies.size(), 1, "the decoy has lost its familiar")
	_lab.player.ledger.set_familiar("")


## Casts, lets `after` do something to what stands, and gives it as a newcomer has it made.
func _remade(spell: String, after: Callable) -> Node:
	_cast(spell)
	await wait_physics_frames(SETTLE)
	var cast: Dictionary = _lab.standing._casts.back()
	after.call(cast["things"][0])
	await wait_physics_frames(3)
	var states := [StandingCasts.state_of(cast["things"][0], cast["born"][0])]
	var data: Array = cast["data"]
	_take_away()
	var made := _lab.standing.make(data, states)
	await wait_physics_frames(2)
	return made[0]


func test_an_eagle_and_a_raised_skeleton_are_told_with_what_they_were_at() -> void:
	await _clear()
	_cast("Eagle")
	await wait_physics_frames(2)
	var eagle: Node = _lab.standing._casts.back()["things"][0]
	assert_true(StandingCasts.state_of(eagle, Vector2.ZERO)["values"].has_all(["_phase", "hp"]))
	await _clear()
	_cast("Raise Dead")
	await wait_physics_frames(2)
	var risen: Node = _lab.standing._casts.back()["things"][0]
	assert_true(StandingCasts.state_of(risen, Vector2.ZERO)["values"].has("hp"))


func _cast(spell: String) -> void:
	var sweep: Array[String] = []
	if spell == "Lily Pads":  # (its line is drawn across the pond's surface)
		_cast_on_water(spell)
	elif spell in ["Frost Bridge", "Oil Slick", "Insect Plague"]:  # (clear of the room's fire)
		_cast_from(spell, TestStage.floor_spot(_lab, -20))
	elif spell == "Bloodhound":  # (the page it is sent for stays in the room)
		_cast_for_a_page(spell)
	else:
		SpellSweep.cast_and_check(_lab, spell, _rival, sweep)
	_rival.set_multiplayer_authority(multiplayer.get_unique_id())


func _cast_on_water(spell: String) -> void:
	var spot := TestStage.floor_spot(_lab, TestStage.pond_col())
	TestStage.reset_wizard(_lab.player, spot + Vector2(-200.0, -40.0))
	var level := PondQueries.surface_below(get_tree(), spot.x, spot.y - 200.0, 600.0)
	var line := PackedVector2Array([Vector2(spot.x - 60.0, level), Vector2(spot.x, level - 4.0),
		Vector2(spot.x + 60.0, level)])
	var info := SpellSweep.info_for(spell, _lab.player, spot)
	info["line"] = line
	_lab.casting.by(spell, SpellData.spells[spell].targeting, line[1], 0.0, info, _lab.player)


func _cast_from(spell: String, spot: Vector2) -> void:
	TestStage.reset_wizard(_lab.player, spot)
	var data: Spell = SpellData.spells[spell]
	_lab.casting.by(spell, data.targeting, SpellSweep.origin_for(data, spot), 0.0,
		SpellSweep.info_for(spell, _lab.player, spot), _lab.player)


func _cast_for_a_page(spell: String) -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var page := PagePickup.new()
	page.page = "Ignite"
	page.position = spot + Vector2(-600.0, 0.0)
	_lab.add_child(page)
	TestStage.reset_wizard(_lab.player, spot)
	_lab.player.ledger = Ledger.of([spell])
	_lab.casting.by(spell, SpellData.spells[spell].targeting, spot, 0.0,
		SpellSweep.info_for(spell, _lab.player, spot), _lab.player)


## Tells of a cast, takes its things away and makes it again elsewhere in time; says how it went.
func _again(spell: String, cast: Dictionary, problems: Array[String]) -> String:
	var states: Array = []
	var kinds: Array[String] = []
	for i: int in cast["things"].size():
		var thing: Variant = cast["things"][i]
		if is_instance_valid(thing) and not thing.is_queued_for_deletion():
			states.append(StandingCasts.state_of(thing, cast["born"][i]))
			kinds.append(String(thing.get_script().resource_path.get_file().get_basename()))
	if states.is_empty():
		return "gone within %d frames" % SETTLE
	var told: Array = bytes_to_var(var_to_bytes([cast["data"], states]))
	_take_away()
	# (the newcomer's room: whoever was under the stroke has walked on)
	var caster := _lab.player
	_rival.global_position += Vector2(-200.0, 0.0)
	var casts := caster.casts_made
	var stamina := [caster.stamina, caster.max_stamina, _rival.stamina, _rival.max_stamina]


	var muted: bool = Sfx.muted
	var made := _lab.standing.make(told[0], told[1])
	if made.size() != states.size():
		problems.append("%s: %d of %d things made again" % [spell, made.size(), states.size()])
	for i: int in mini(made.size(), states.size()):
		var now := StandingCasts.state_of(made[i], states[i]["born"])
		for field: String in states[i]["values"]:
			if not _same(now["values"].get(field), states[i]["values"][field]):
				problems.append("%s: %s is %s, told %s" % [spell, field, now["values"].get(field),
					states[i]["values"][field]])
		if now.has("at") and now["at"].distance_to(states[i]["at"]) > 1.0:
			problems.append("%s: at %s, told %s" % [spell, now["at"], states[i]["at"]])
	if caster.casts_made != casts:
		problems.append("%s: counted as a cast again" % spell)
	if stamina != [caster.stamina, caster.max_stamina, _rival.stamina, _rival.max_stamina]:
		problems.append("%s: someone paid or was hurt as it was made again" % spell)
	if Sfx.muted != muted:
		problems.append("%s: the sound was left off" % spell)
	return "%s made again" % ", ".join(kinds)


static func _same(a: Variant, b: Variant) -> bool:
	if a is float and b is float:
		return is_equal_approx(a, b)
	if a is Vector2 and b is Vector2:
		return a.is_equal_approx(b)
	return a == b


func _take_away() -> void:
	for cast: Dictionary in _lab.standing._casts:
		for thing: Variant in cast["things"]:
			if is_instance_valid(thing):
				thing.get_parent().remove_child(thing)
				thing.queue_free()
	_lab.standing._casts.clear()


## Nothing is left of the last spell's work, its fires and pits' puffs included.
func _clear() -> void:
	_take_away()
	for node: Node in _lab.get_children():
		if not _room.has(node):
			_lab.remove_child(node)
			node.queue_free()
	TestStage.reset_wizard(_rival, TestStage.floor_spot(_lab, -7))
	await wait_physics_frames(2)


## #419: the water a spell has spilled or taken up lies the same for a newcomer.
func test_the_water_a_wave_spills_is_told() -> void:
	await _clear()
	_cast_from("Tide Surf", TestStage.floor_spot(_lab, -20))
	await wait_seconds(3.5)
	var puddle: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.loose:
			puddle = pond
	assert_not_null(puddle, "the wave spilled nothing")
	if puddle == null:
		return
	await wait_seconds(1.0)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	var had := puddle.grid.total()
	var place := puddle.global_position
	var wet := PondQueries.wet_box(puddle)
	_as_built()
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	var made: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.loose and pond.global_position.distance_to(place) < 1.0:
			made = pond
	assert_not_null(made, "the ground is dry there")
	if made != null:
		assert_almost_eq(made.grid.total(), had, had * 0.02 + 0.02)
		assert_almost_eq(PondQueries.wet_box(made).get_center().x, wet.get_center().x, 48.0)


func test_a_pool_water_was_taken_from_is_told_and_a_still_one_is_not() -> void:
	await _clear()
	var pool := get_tree().get_first_node_in_group("ponds") as Pond
	pool.ensure_grid()
	assert_eq(_lab.standing.water(), [], "a pool nobody touched is sent")
	var full := pool.grid.total()
	assert_gt(PondQueries.draw_off(pool, pool.grid.world_rect(), 5.0), 4.9)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	_as_built()  # (the newcomer's pool)
	pool.ensure_grid()
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_almost_eq(pool.grid.total(), full - 5.0, 0.5)


func test_a_wave_still_riding_is_there_for_a_newcomer_and_takes_no_more_water() -> void:
	await _clear()
	_cast_from("Tide Surf", TestStage.floor_spot(_lab, -20))
	await wait_physics_frames(30)
	var cast: Dictionary = _lab.standing._casts.back()
	assert_eq(cast["data"][0], "Tide Surf", "nothing of the wave stands")
	if cast["data"][0] != "Tide Surf":
		return
	var states := [StandingCasts.state_of(cast["things"][0], cast["born"][0])]
	var data: Array = cast["data"]
	_take_away()
	var made: Array = _lab.standing.make(data, states)
	assert_eq(made.size(), 1)
	if made.size() == 1:
		assert_eq((made[0] as TideSurf).carried, states[0]["values"]["carried"])


func test_a_wave_that_is_over_leaves_nobody_surfing_and_a_dry_one_rides_on() -> void:
	for over: bool in [true, false]:
		await _clear()
		_cast_from("Tide Surf", TestStage.floor_spot(_lab, -20))
		await wait_physics_frames(20)
		var cast: Dictionary = _lab.standing._casts.back()
		var wave := cast["things"][0] as TideSurf
		wave.carried = 0.0  # (as on dry ground: nothing taken up, and still riding)
		if over:
			wave._end()
		var states := [StandingCasts.state_of(wave, cast["born"][0])]
		var data: Array = cast["data"]
		_take_away()
		_lab.player.surf_time = 0.0
		var made: Array = _lab.standing.make(data, states)
		await wait_physics_frames(2)
		var riding := made.size() == 1 and is_instance_valid(made[0])
		assert_eq(riding, not over, "over: %s" % over)
		assert_eq(_lab.player.surf_time > 0.0, not over, "surfing, over: %s" % over)


## One cast of water in the instant before the word came does not lose a newcomer the whole of it.
func test_a_newcomer_that_has_moved_water_of_its_own_still_takes_the_word() -> void:
	await _clear()
	PondQueries.spill(_lab, _lab.terrain(), TestStage.floor_spot(_lab, -20), 4.0)
	await wait_physics_frames(2)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	_as_built()
	var theirs := _puddles().size()
	PondQueries.spill(_lab, _lab.terrain(), TestStage.floor_spot(_lab, -7), 4.0)
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), theirs + 2, "its own puddle, and the one it is told of")


## (who came after whom is what each said as it came: see Net.came_later)
func test_the_water_of_one_who_came_after_is_not_taken() -> void:
	await _clear()
	PondQueries.spill(_lab, _lab.terrain(), TestStage.floor_spot(_lab, -20), 4.0)
	await wait_physics_frames(2)
	var told: Array = bytes_to_var(var_to_bytes(_lab.standing.water()))
	_as_built()
	var before := _puddles().size()
	Net.scene = "lab"
	Net._said_scene("lab", true)  # (they come in: this machine was here)
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), before, "a newcomer's water is taken")
	Net._said_scene("lab", false)  # (they say where they are to one who has just connected)
	_lab.standing._poured(told)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), before + 1, "and the word of one who was here first is not")


func test_a_newcomer_takes_the_first_tellers_water_alone() -> void:
	await _clear()
	var at := TestStage.floor_spot(_lab, -20)
	PondQueries.spill(_lab, _lab.terrain(), at, 4.0)
	await wait_seconds(1.0)
	var told: Array = _lab.standing.water()
	var shifted: Array = told.duplicate(true)
	for word: Array in shifted:
		word[0] += Vector2(6.0, 0.0)
		word[2] = Rect2((word[2] as Rect2).position + Vector2(6.0, 0.0), (word[2] as Rect2).size)
	# one who comes in is told by every friend there, each a little differently
	_as_built()
	_lab.standing._poured(told)
	_lab.standing._poured(shifted)
	await wait_physics_frames(2)
	assert_eq(_puddles().size(), told.filter(func(w: Array) -> bool: return w[1]).size())


func _puddles() -> Array:
	return get_tree().get_nodes_in_group("ponds").filter(func(p: Pond) -> bool: return p.loose)


## The water as a machine that has just built the world has it.
func _as_built() -> void:
	_lab.standing._water_heard = false
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.loose:
			pond.free()
		else:
			pond.stirred = false
			pond.grid = null


## #419: a copy made from the cast's seed would throw its dice from the start again.
func test_a_hailstorm_made_again_drops_its_stones_where_the_old_one_does() -> void:
	await _clear()
	_cast_from("Hailstorm", TestStage.floor_spot(_lab, -20))
	await wait_physics_frames(60)
	var cast: Dictionary = _lab.standing._casts.back()
	var old := cast["things"][0] as Hailstorm
	var states := [StandingCasts.state_of(old, cast["born"][0])]
	var next := old.dice.randf()
	var data: Array = cast["data"]
	_take_away()
	var made: Array = _lab.standing.make(data, states)
	assert_eq((made[0] as Hailstorm).dice.randf(), next)
