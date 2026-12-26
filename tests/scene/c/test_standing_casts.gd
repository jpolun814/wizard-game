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


func test_a_sphere_a_hole_has_pulled_rolls_on_at_the_speed_it_has() -> void:
	await _clear()
	var had := {}
	var sphere := (await _remade("Flaming Sphere", func(thing: Node) -> void:
		thing.pull(Vector2(thing.direction * 6000.0, 0.0), 1.0 / 60.0)
		had["speed"] = thing.rolling_speed()
		had["rolled"] = thing._rolled)) as FlamingSphere
	# (the ground takes a little of it in the frames between)
	assert_almost_eq(sphere.rolling_speed(), had["speed"], 10.0, "the pull is forgotten")
	assert_gt(sphere._rolled, had["rolled"], "it has its whole way before it again")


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
