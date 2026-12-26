extends GutTest

## #350: a wizard casts and leaves the waiting room. Whatever of theirs still stands there for those
## who stayed is made again for one who comes in after.

const NOTHING_STANDS: Array[String] = ["Adrenaline", "Barbs", "Barrier", "Bathe", "Breathe",
	"Cauterize", "Crimson Veil", "Eldritch Blast", "Faint", "Featherfall", "Fire Breath", "Fireworks",
	"Frostbolt", "Golem", "Gust", "Hunter's Mark", "Ignite", "Jolt", "Lodestone", "Mud Mask",
	"Obsidian Armor", "Pebble", "Push", "Rocket Jump", "Scythe", "Shadow Step", "Sinkhole", "Slam",
	"Sneak", "Spark", "Thorn Whip", "Thunderclap", "Water Jet", "Wild Shape"]
# (a hound is at its page and gone within a second, whoever stays; the rest are held up by their
# caster, and a wave by its rider: the water it leaves is told with the pools, see PondTelling)
const GOES_WITH_ITS_CASTER: Array[String] = ["Bloodhound", "Hex", "Leech", "Octopus", "Raise Dead",
	"Shadow Cast", "Tide Surf", "Vacuum", "Voodoo Doll"]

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
	var nothing: Array[String] = []  # nothing of it stands for anyone, caster or no
	var went: Array[String] = []     # what stood went with its caster, for those who stayed too
	for spell: String in SpellSweep.sorted_spells():
		await _clear()
		var gone := _caster_casts(spell)
		await wait_physics_frames(2)
		var kept: Array = _lab.standing._casts.filter(func(cast: Dictionary) -> bool:
			return cast["data"][0] == spell)
		if kept.is_empty():
			nothing.append(spell)
			continue
		gone.queue_free()
		await wait_physics_frames(150)
		if not _again(spell, kept.back(), problems):
			went.append(spell)
	assert_eq(problems, [] as Array[String], "\n".join(problems))
	# (a spell that moves from either list is one to look at: nothing was tried of it here)
	assert_eq(nothing, NOTHING_STANDS)
	assert_eq(went, GOES_WITH_ITS_CASTER)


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


## A shadow that is broken keeps its node, for the next cast to move: it is not to be told.
func test_a_shadow_broken_early_is_told_to_no_one() -> void:
	var caster := _caster_casts("Shadow Cast")
	await wait_physics_frames(2)
	var shade: ShadowSelf = _lab.standing._casts.back()["things"][0]
	shade.end()
	assert_true(is_instance_valid(shade) and shade.dead, "vanished, and its node kept")
	assert_gt(shade.left, 0.0, "with time it would still have had")
	assert_true(is_instance_valid(caster))
	assert_eq(StandingCasts.states_of(_lab.standing._casts.back()), [],
		"nothing of it is told")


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
	var col := -20
	if spell in ["Stalagmite", "Bloodhound"]:
		col = -10
	elif spell == "Icicles":
		col = TestStage.ceiling_center_col()
	elif spell == "Lily Pads":
		col = TestStage.pond_col()
	var spot := TestStage.floor_spot(_lab, col)
	var caster := ArenaSpawns.add_person(_lab, seat, spot)
	caster.set_multiplayer_authority(multiplayer.get_unique_id())
	caster.set_physics_process(false)
	TestStage.reset_wizard(caster, spot)
	# (someone under the stroke, for a spell that takes hold of them; away from a cap or a thicket,
	# which would be spent on them before the caster has left)
	var away := -200.0 if spell in ["Bramble", "Glowcap"] else 120.0
	TestStage.reset_wizard(_lab.player, spot + Vector2(away, 0.0))
	var data: Spell = SpellData.spells[spell]
	var origin := SpellSweep.origin_for(data, spot)
	var info := SpellSweep.info_for(spell, caster, spot)
	if spell == "Lily Pads":  # (its line is drawn across the pond's surface)
		var level := PondQueries.surface_below(get_tree(), spot.x, spot.y - 200.0, 600.0)
		info["line"] = PackedVector2Array([Vector2(spot.x - 60.0, level), Vector2(spot.x, level - 4.0),
			Vector2(spot.x + 60.0, level)])
		origin = info["line"][1]
	elif spell == "Bloodhound":  # (refused without a page to be sent for)
		var page := PagePickup.new()
		page.page = "Ignite"
		page.position = spot + Vector2(-600.0, 0.0)
		_lab.add_child(page)
		caster.ledger = Ledger.of([spell])
		origin = spot
	_lab.casting.by(spell, data.targeting, origin, 0.0, info, caster)
	return caster


## False where nothing of it was left to make again.
func _again(spell: String, cast: Dictionary, problems: Array[String]) -> bool:
	var states := StandingCasts.states_of(cast)
	if states.is_empty():
		return false
	var told: Array = bytes_to_var(var_to_bytes([cast["data"], states]))
	_take_away()
	var made := _lab.standing.make(told[0], told[1])
	if made.size() != states.size():
		problems.append("%s: %d of %d things made again" % [spell, made.size(), states.size()])
	return true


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
