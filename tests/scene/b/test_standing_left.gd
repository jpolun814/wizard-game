extends GutTest

## #350: a wizard casts and leaves the waiting room. Whatever of theirs still stands there for those
## who stayed is made again for one who comes in after.

var _lab: Lab
var _room: Array[Node] = []


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(20)
	_room = _lab.get_children()


func after_each() -> void:
	TestStage.close(_lab)


func test_what_stands_of_one_who_left_is_made_again_whatever_the_spell() -> void:
	var problems: Array[String] = []
	for spell: String in SpellSweep.sorted_spells():
		await _clear()
		var gone := _caster_casts(spell)
		await wait_physics_frames(2)
		var kept: Array = _lab.standing._casts.filter(func(cast: Dictionary) -> bool:
			return cast["data"][0] == spell)
		if not kept.is_empty():
			gone.queue_free()
			await wait_physics_frames(150)
			_again(spell, kept.back(), problems)
	assert_eq(problems, [] as Array[String], "\n".join(problems))


## Flares, lights and winds are one to a caster. Two who have left have no caster to tell them by.
func test_those_of_two_who_left_do_not_replace_each_other() -> void:
	for spell: String in ["Flare", "Dancing Lights", "Headwind"]:
		await _clear()
		var casts: Array = []
		for seat: int in [5, 6]:
			var gone := _caster_casts(spell, seat)
			await wait_physics_frames(2)
			var cast: Dictionary = _lab.standing._casts.back()
			casts.append([cast["data"], [StandingCasts.state_of(cast["things"][0], cast["born"][0])]])
			gone.queue_free()
			await wait_physics_frames(2)
		_take_away()
		var made: Array = []
		for cast: Array in casts:
			made.append_array(_lab.standing.make(cast[0], cast[1]))
		await wait_physics_frames(2)
		var standing := made.filter(func(node: Variant) -> bool:
			return is_instance_valid(node) and not node.is_queued_for_deletion())
		assert_eq(standing.size(), 2, "both of the %s stand" % spell)


## Poured again, the spores would leave the mouth of a caster who has since walked off.
func test_spores_hang_where_they_were_and_not_where_their_caster_has_got_to() -> void:
	var gone := _caster_casts("Spore Puff")
	await wait_physics_frames(60)
	var there: SporePuff = _lab.standing._casts.back()["things"][0]
	var hung: Array = there._puffs.map(func(puff: Dictionary) -> Vector2: return puff["pos"])
	gone.global_position.x += 400.0
	var made := _remake()
	var now: Array = (made[0] as SporePuff)._puffs.map(
		func(puff: Dictionary) -> Vector2: return puff["pos"])
	assert_eq(now, hung, "the late one's spores hang where these do")


func test_a_flytrap_that_holds_someone_holds_them_still() -> void:
	_caster_casts("Flytrap")
	await wait_physics_frames(45)
	var there: Flytrap = _lab.standing._casts.back()["things"][0]
	_lab.player.global_position = there.global_position
	await wait_physics_frames(20)
	assert_true(_lab.player.swallowed, "swallowed here")
	var bitten := there._bites
	var made: Flytrap = _remake()[0]
	assert_eq(made.held(), _lab.player, "the late one's plant holds the same wizard")
	assert_true(_lab.player.swallowed, "who is inside it")
	assert_eq(made._bites, bitten, "and has bitten as often as this one")


## Takes the last cast's things away, as a machine that was not there has none, and makes them again
## from what would be said of them.
func _remake() -> Array:
	var cast: Dictionary = _lab.standing._casts.back()
	var states: Array = [StandingCasts.state_of(cast["things"][0], cast["born"][0])]
	var told: Array = bytes_to_var(var_to_bytes([cast["data"], states]))
	_take_away()
	return _lab.standing.make(told[0], told[1])


## A second wizard casts the spell with this machine's own standing under the stroke.
func _caster_casts(spell: String, seat := 5) -> Wizard:
	var spot := TestStage.floor_spot(_lab, -20 if spell != "Stalagmite" else -10)
	var caster := ArenaSpawns.add_person(_lab, seat, spot)
	caster.set_multiplayer_authority(multiplayer.get_unique_id())
	caster.set_physics_process(false)
	TestStage.reset_wizard(caster, spot)
	TestStage.reset_wizard(_lab.player, spot + Vector2(120.0, 0.0))
	var data: Spell = SpellData.spells[spell]
	_lab.casting.by(spell, data.targeting, SpellSweep.origin_for(data, spot), 0.0,
		SpellSweep.info_for(spell, caster, spot), caster)
	return caster


func _again(spell: String, cast: Dictionary, problems: Array[String]) -> void:
	var states: Array = []
	for i: int in cast["things"].size():
		var thing: Variant = cast["things"][i]
		# (a shadow vanishes with its caster, though its node is kept)
		if (is_instance_valid(thing) and not thing.is_queued_for_deletion()
				and not (thing is ShadowSelf and thing.dead)):
			states.append(StandingCasts.state_of(thing, cast["born"][i]))
	if states.is_empty():
		return  # (it went with its caster, for those who stayed too)
	var told: Array = bytes_to_var(var_to_bytes([cast["data"], states]))
	_take_away()
	var made := _lab.standing.make(told[0], told[1])
	if made.size() != states.size():
		problems.append("%s: %d of %d things made again" % [spell, made.size(), states.size()])


func _take_away() -> void:
	for cast: Dictionary in _lab.standing._casts:
		for thing: Variant in cast["things"]:
			if is_instance_valid(thing):
				thing.get_parent().remove_child(thing)
				thing.queue_free()
	_lab.standing._casts.clear()


func _clear() -> void:
	_take_away()
	for node: Node in _lab.get_children():
		if not _room.has(node):
			node.queue_free()
	await wait_physics_frames(2)
