extends "res://tests/support/brain_test.gd"

## What a throw is worth to the AI wherever it asks: of a rival's threat, a place, a cast and a page
## (#414). The lab's pit of lava runs along the floor, level with it.

# rows over the floor to stand something on nothing, above the pit
const HIGH := 5


## The first column of floor past the pit's right lip.
func _lip() -> int:
	return Lab.LAVA.y + Lab.SHIFT + 1


func _middle_of_pit() -> float:
	return ArenaGen.column_x((Lab.LAVA.x + Lab.LAVA.y) / 2 + Lab.SHIFT)


## The lab's floor and its pit of lava, as a match's map of the ground has them, with rock in any
## other tiles named.
func _map(rock: Array[Vector2i] = []) -> WorldNav:
	var floor_row := int(ArenaGen.GROUND_Y / ArenaGen.TILE)
	var nav := WorldNav.new()
	nav.origin = Vector2i(-40, floor_row - 20)
	var cells := TileGrid.new(Vector2i(80, 30))
	cells.fill_rect(Rect2i(0, 20, 80, 10), 0)
	# the pit, three rows deep
	for col in range(Lab.LAVA.x + Lab.SHIFT, Lab.LAVA.y + Lab.SHIFT + 1):
		for row in 3:
			cells.erase(Vector2i(col, floor_row + row) - nav.origin)
	for tile in rock:
		cells.put(tile - nav.origin, 0)
	nav.build(cells, 29)
	return nav


## It stands `tiles` from the pit's lip, having looked about it; a rival, if asked, stands `off`
## pixels beside it.
func _stands(tiles: int, off := 0.0) -> void:
	_me.global_position = TestStage.floor_spot(_lab, _lip() + tiles)
	_me.nav = _map()  # a wizard in a match has the map of the ground
	if off != 0.0:
		_rival = _wizard_at(_me.global_position + Vector2(off, 0.0))
	await wait_physics_frames(3)
	_me.eyes.snap()
	for k in 3:
		_brain._sense(0.5)
	_brain.picture.refresh()
	for k in 200:  # (a place a look, as it goes over them)
		_brain.throws.look_over_places()


## The rival is one that may cast nothing but this.
func _casts_only(spell: String) -> void:
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var id := _rival.get_instance_id()
	_brain.threat._tables[id] = (_brain.threat._tables[id] as Array).filter(
		func(row: Dictionary) -> bool: return row["spell"].spell_name == spell)


func _row() -> Dictionary:
	return _brain.picture.foes[0]


## The harm a second expected from the rival at so many pixels to a side of where they stand.
func _rate(off: float) -> float:
	var at: Vector2 = _row()["feet"]
	return _brain.threat.rate_from(_row(), at + Vector2(off, 0.0))


func test_it_sees_lava_that_a_throw_would_carry_a_body_into() -> void:
	await _stands(2)
	var feet := _me.global_position
	assert_lt(_brain.throws.reach(feet, -1.0, 400.0), INF, "over the pit to the left")
	assert_eq(_brain.throws.reach(feet, 1.0, 200.0), INF, "floor to the right")
	assert_lt(_brain.throws.reach(Vector2(feet.x, feet.y - HIGH * ArenaGen.TILE), -1.0, 400.0), INF,
		"and from well over it")


func test_a_rival_with_a_push_makes_a_ledge_over_lava_worse_to_stand_on() -> void:
	await _stands(2, 160.0)
	_casts_only("Push")
	var level := _rate(160.0)
	var ledge := _rate(-160.0)
	assert_gt(ledge, level, "as far off, with the pit behind")
	_brain.threat.my_rate = 0.0
	_casts_only("Push")
	assert_almost_eq(_rate(160.0), 0.0, 0.001,
		"level ground is no worse to one with nothing to walk back for")
	assert_gt(_rate(-160.0), 0.0)


func test_a_push_at_a_rival_by_the_pit_is_worth_the_lava() -> void:
	await _stands(3, -96.0)
	_me.ledger = Ledger.of(["Push"])
	_brain.threat.my_rate = 0.0
	_casts_only("Push")
	var foe := _row()
	assert_gt(float(_brain.attack.value("Push", foe, 0.3, [])["value"]), 0.0)


func test_a_place_with_the_pit_beyond_the_rival_offers_more_with_a_push() -> void:
	await _stands(2, 160.0)
	_me.ledger = Ledger.of(["Push"])
	_casts_only("Push")
	_brain.places._note_blows()
	var at: Vector2 = _row()["feet"]
	# (from their left a push sends them over floor; from their right, into the pit)
	assert_gt(_brain.places.offense_from(at + Vector2(160.0, 0.0), true),
		_brain.places.offense_from(at - Vector2(160.0, 0.0), true))


func test_a_page_of_a_spell_that_only_throws_is_worth_something_where_there_is_lava() -> void:
	await _stands(2)
	for name: String in ["Push", "Gust", "Tornado"]:
		assert_gt(_brain.goals.worth.spell_worth(name, 1), 0.0, name)


func test_a_rival_who_only_throws_is_a_row_of_the_table() -> void:
	await _stands(2, 160.0)
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var names: Array = (_brain.threat._tables[_rival.get_instance_id()] as Array).map(
		func(row: Dictionary) -> String: return row["spell"].spell_name)
	assert_has(names, "Push")
	assert_has(names, "Gust")
	assert_has(names, "Tornado")


func test_in_a_world_with_no_lava_to_hand_a_page_of_a_throw_is_worth_less() -> void:
	await _stands(2)
	var there: float = _brain.goals.worth.spell_worth("Push", 1)
	assert_gt(float(_brain.throws.page_odds(SpellData.spells["Push"].strikes)[0]), 0.0)
	_brain.explore.seen.clear()
	var other := ThrowPrice.new(_brain, _me)
	_brain.throws = other
	_brain.clock += 100.0
	assert_lt(float(_brain.goals.worth.spell_worth("Push", 1)), there)


## A threat's sum is made of parts kept by distance; it says what the one price says, wherever the
## rival is taken to stand.
func test_a_threat_prices_a_throw_as_the_one_price_does() -> void:
	await _stands(2, 160.0)
	_brain.threat.my_rate = 5.0
	_casts_only("Push")
	var row: Dictionary = _brain.threat._tables[_rival.get_instance_id()][0]
	var does: Dictionary = row["does"]
	for them: Vector2 in [_row()["feet"], (_row()["feet"] as Vector2) + Vector2(96.0, 0.0)]:
		var here := _me.global_position
		var apart := int(them.distance_to(here) / ThreatModel.GRAIN)
		# (the sum is kept at the middle of each step of distance)
		var feet := them - Vector2((apart + 0.5) * ThreatModel.GRAIN, 0.0)
		var mine: float = 5.0 * _brain.threat.worth_of(_row())
		var back := func(at: Vector2) -> float:
			return mine * _brain.threat.in_reach(at.distance_to(them))
		var stakes := ThrowPrice.Stakes.new(BrainPriors.num("harm_rate"), back.call(feet), back)
		var whole := _brain.throws.worth(does, row["spell"].made_of, _brain.picture.me, feet, them,
			stakes)
		var parts := _brain.threat._thrown_sum(ThreatModel._gather([[row, 1.0]]), _row(), them, feet)
		assert_almost_eq(parts, whole, 0.001)
		assert_gt(whole, 0.0)


func test_a_throw_aside_is_feared_more_at_the_ledge_and_a_page_of_it_more_with_lava() -> void:
	await _stands(2, 160.0)
	_casts_only("Tornado")
	assert_gt(_rate(-160.0), _rate(160.0), "as far off, the nearer the pit the worse")
	var there: float = _brain.goals.worth.spell_worth("Tornado", 1)
	_brain.explore.seen.clear()
	_brain.throws = ThrowPrice.new(_brain, _me)
	_brain.clock += 100.0
	assert_lt(float(_brain.goals.worth.spell_worth("Tornado", 1)), there)


## To either side by chance, and no farther than the air lets its speed take it.
func test_the_chance_of_a_throw_aside_falls_off_with_how_far() -> void:
	var does := ThrowPrice.does_of(SpellData.spells["Tornado"], 1)
	var far := ThrowPrice.aside_far(does)
	assert_almost_eq(ThrowPrice.aside_odds(does, 0.0), 0.5, 0.1)
	assert_gt(ThrowPrice.aside_odds(does, far * 0.25), ThrowPrice.aside_odds(does, far * 0.75))
	assert_almost_eq(ThrowPrice.aside_odds(does, far), 0.0, 0.05)


## Piranhas are as deadly to be thrown into as lava: the boxes asked first leave them in.
func test_the_boxes_asked_first_hold_a_shoal() -> void:
	await _stands(2, 160.0)
	var spot := TestStage.floor_spot(_lab, TestStage.pond_col())
	var shoal := Piranhas.new()
	shoal.water = Rect2(spot + Vector2(-96.0, -32.0), Vector2(192.0, 64.0))
	_lab.add_child(shoal)
	await wait_physics_frames(10)
	var point := shoal.water.get_center()
	_me.global_position = point + Vector2(-200.0, 0.0)
	_me.eyes.snap()
	await wait_physics_frames(10)
	_brain.clock += 100.0
	assert_true(_brain.danger.lethal_at(point), "the shoal is known")
	var boxes := _brain.danger.burning_in(Rect2(point - Vector2(200.0, 50.0), Vector2(400.0, 100.0)))
	assert_true(boxes.any(func(box: Rect2) -> bool: return box.has_point(point)))
	shoal.free()


## What is asked for before the ground is gone over is only what could be lava to a throw.
func test_thorns_and_their_like_are_not_among_the_boxes_asked_first() -> void:
	await _stands(2)
	var box := Rect2(_me.global_position + Vector2(40.0, -40.0), Vector2(64.0, 48.0))
	var thorns := Thorny.new()
	thorns.box = box
	thorns.add_to_group("perils")
	_lab.add_child(thorns)
	await wait_physics_frames(40)  # (the list of what harms is gathered again now and then)
	_brain.notice.look()
	assert_false(_brain.notice.perils_at(box.get_center()).is_empty(), "it is known")
	var around := box.grow(16.0)
	assert_false(_brain.danger.burning_in(around).any(func(found: Rect2) -> bool:
		return found == box), "not lava")
	var all := _brain.danger.burning_in(Rect2(_me.global_position - Vector2(600.0, 100.0),
		Vector2(700.0, 300.0)))
	assert_false(all.is_empty(), "the pit is")
	thorns.free()


class Thorny extends Node2D:
	var box := Rect2()

	func peril_at(point: Vector2) -> Dictionary:
		return {"harm": 5.0, "pace": 1.0} if box.has_point(point) else {}

	func peril_box() -> Rect2:
		return box

	func undone_by() -> Array:
		return []


## The landing that is found is the one a plain look at every tile of every column finds: at the
## edges of the lava's box, from well over it, under a ledge, and behind rock.
func test_a_landing_is_where_a_look_at_every_tile_finds_one() -> void:
	await _stands(2)
	var floor_row := int(ArenaGen.GROUND_Y / ArenaGen.TILE)
	assert_gt(_compare_landings(), 50, "lava was found from many places")
	# a ledge over part of the pit and the floor beside it, and a wall standing on the floor
	var rock: Array[Vector2i] = []
	for col in range(Lab.LAVA.y + Lab.SHIFT - 2, Lab.LAVA.y + Lab.SHIFT + 3):
		rock.append(Vector2i(col, floor_row - 3))
	for row in range(floor_row - 14, floor_row):
		rock.append(Vector2i(_lip() + 5, row))
	_me.nav = _map(rock)
	assert_gt(_compare_landings(), 20, "and with the ledge and the wall")
	var past_the_wall := Vector2(ArenaGen.column_x(_lip() + 7), _me.global_position.y)
	_brain.throws.forget()
	assert_eq(_brain.throws.reach(past_the_wall, -1.0, 400.0), INF, "rock in the way stops it")


## Every place about the pit, to either side, near and far: how many of them found lava.
func _compare_landings() -> int:
	var found := 0
	var wrong := []
	for column in range(Lab.LAVA.x + Lab.SHIFT - 4, _lip() + 9):
		for up: float in [0.0, 1.0, 40.0, 100.0, 180.0]:
			var feet := Vector2(ArenaGen.column_x(column) + 3.0, _me.global_position.y - up)
			for side: float in [-1.0, 1.0]:
				for far: float in [48.0, 200.0, 420.0]:
					_brain.throws.forget()
					var got := _brain.throws.reach(feet, side, far)
					var plain := _plain_landing(feet, side, far)
					found += int(got < INF)
					if got != plain:
						wrong.append([feet, side, far, got, plain])
	assert_eq(wrong, [], "[feet, side, far, found, a plain look]")
	return found


func _plain_landing(feet: Vector2, side: float, far: float) -> float:
	for k in range(1, int(far / ArenaGen.TILE) + 1):
		var there := Vector2(feet.x + side * k * ArenaGen.TILE, feet.y - 6.0)
		if not _plain_open(there):
			break
		for down in ThrowPrice.DEEP:
			var point := there + Vector2(0.0, down * ArenaGen.TILE)
			if down > 0 and not _plain_open(point):
				break
			if _brain.danger.lethal_at(point) or _brain.notice.perils_at(point).any(
					func(does: Dictionary) -> bool:
						return (does.get("kind", "") == Damage.HEAT
							and float(does.get("harm", 0.0)) > 0.0)):
				return k * ArenaGen.TILE
	return INF


func _plain_open(point: Vector2) -> bool:
	var tile := Vector2i((point / float(ArenaGen.TILE)).floor())
	if _me.eyes.on_screen(point):
		return not _me.nav.ground().solid(tile)
	return not _brain.explore.rock.get(tile, true)


## The sum over a rival's rows of what goes into the lava is kept with the rows: one gathering asked
## about many places says at each what a fresh one says.
func test_rows_gathered_once_are_priced_at_every_place_as_fresh_ones_are() -> void:
	await _stands(2, 160.0)
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var pairs := []
	for row: Dictionary in _brain.threat._tables[_rival.get_instance_id()]:
		if row["thrown"]:
			pairs.append([row, 0.5])
	var kept := ThreatModel._gather(pairs)
	var differing := 0
	var seen := {}
	for them: float in [-200.0, 160.0]:
		for x in range(-64, 200, 9):
			var feet := Vector2(ArenaGen.column_x(_lip()) + x, _me.global_position.y)
			var from := Vector2(feet.x + them, feet.y)
			var fresh := _brain.threat._thrown_sum(ThreatModel._gather(pairs), _row(), from, feet)
			var again := _brain.threat._thrown_sum(kept, _row(), from, feet)
			differing += int(fresh != again)
			seen[snappedf(again, 0.001)] = true
	assert_eq(differing, 0)
	assert_gt(seen.size(), 2, "the places are not all alike")


## Fire under a body takes something only where there are thorns or it is held up.
func test_where_fire_would_take_something_the_stakes_are_asked_for() -> void:
	await _stands(2, 160.0)
	var me: Dictionary = _brain.picture.me
	var stakes := ThrowPrice.Stakes.new(10.0, 10.0, func(_at: Vector2) -> float: return 0.0)
	var feet: Vector2 = me["feet"]
	assert_false(_brain.throws.catches(me, feet), "bare floor")
	assert_eq(_brain.throws.burned(["fire"], me, feet, stakes), 0.0)
	var bramble := Bramble.new()
	bramble.line = PackedVector2Array([feet + Vector2(-48.0, -8.0), feet + Vector2(48.0, -8.0)])
	bramble.add_to_group("danger")
	_lab.add_child(bramble)
	bramble.set_physics_process(false)
	await wait_physics_frames(1)
	_brain.clock += 100.0
	_brain.notice.look()
	assert_true(_brain.throws.catches(me, feet), "in the thorns")
	assert_gt(_brain.throws.burned(["fire"], me, feet, stakes), 0.0)
	bramble.free()


## Lily pads that carry whoever they are told to, with no water to float on.
class Held extends LilyPads:
	var holds := false

	func _ready() -> void:
		add_to_group("lily_pads")
		set_physics_process(false)

	func carries(_body: Node2D) -> bool:
		return holds


## What a body stands on is asked once a frame and no longer.
func test_a_bridge_that_comes_is_found_the_next_frame() -> void:
	await _stands(2, 160.0)
	var pads := Held.new()
	_lab.add_child(pads)
	assert_false(_brain.ground.on_a_bridge(_me), "on the floor")
	pads.holds = true
	await wait_physics_frames(1)
	assert_true(_brain.ground.on_a_bridge(_me), "on the leaves")
	pads.free()


## What a spell does as a blow is kept for each level: the same figures as its parts say, closed.
func test_what_a_spell_does_as_a_blow_is_kept_by_its_level() -> void:
	var asides := 0
	for spell: Spell in SpellData.spells.values():
		if spell.strikes.is_empty() or not Spell.among(spell.parts, "throw").has("aside"):
			continue
		asides += 1
		for level: int in [1, 3]:
			var does := ThrowPrice.does_of(spell, level)
			assert_true(is_same(does, ThrowPrice.does_of(spell, level)), spell.spell_name)
			assert_true(does.is_read_only(), spell.spell_name)
			assert_eq(does["aside"], Spell.among(spell.parts_at(level), "throw")["aside"], spell.spell_name)
	assert_gt(asides, 0, "some spell throws aside")


## A spell worked out again from what is kept of it comes to what it does worked out afresh.
func test_a_spells_worth_from_what_is_kept_is_its_worth() -> void:
	await _stands(2, 160.0)
	var kept := BrainWorth.new(_brain, _me)
	var named := 0
	for name: String in SpellData.that_strike():
		for level: int in [1, 3]:
			kept.spell_worth(name, level)
	_brain.clock += 100.0  # (its worths are dropped, what is kept of each spell is not)
	for name: String in SpellData.that_strike():
		for level: int in [1, 3]:
			var fresh := BrainWorth.new(_brain, _me).spell_worth(name, level)
			assert_eq(kept.spell_worth(name, level), fresh, "%s %d" % [name, level])
			named += int(fresh > 0.0)
	assert_gt(named, 0, "some are worth something")


## Held to what a thrown wizard does: a throw aside at one known speed, with no keys pressed.
func test_a_throw_aside_goes_as_far_as_the_body_flies() -> void:
	var body := _wizard_at(TestStage.floor_spot(_lab, 6))
	body.set_physics_process(true)
	await wait_physics_frames(30)
	var from := body.global_position
	var does := {"throw": 800.0, "least": 1.0, "aside": 200.0}
	body.push(Vector2(does["aside"], -float(does["throw"])))
	await wait_physics_frames(20)
	await wait_until(func() -> bool: return body.is_on_floor(), 5.0)
	assert_almost_eq(body.global_position.x - from.x, ThrowPrice.aside_far(does), 8.0)
	body.free()


## Earthquake's horizontal knock ("way": "aside") is priced by the same sum as Tornado (#418).
func test_an_earthquake_near_lava_is_feared() -> void:
	await _stands(0, 160.0)
	var does := ThrowPrice.does_of(SpellData.spells["Earthquake"], 1)
	assert_true(ThrowPrice.matters(does, SpellData.spells["Earthquake"].made_of, _brain.picture.me))
	assert_gt(ThrowPrice.aside_far(does), 0.0)
	_casts_only("Earthquake")
	var at_ledge := _rate(-160.0)
	var on_floor := _rate(1100.0)
	assert_gt(at_ledge, on_floor, "Earthquake near lava is feared more than far from lava")


## A pool's shock makes water beside a rival who may hold lightning worse than dry ground (#418).
func test_water_beside_lightning_rival_is_worse_than_dry_ground() -> void:
	var spot := TestStage.floor_spot(_lab, TestStage.pond_col())
	_me.global_position = spot
	_rival = _wizard_at(spot + Vector2(180.0, 0.0))
	await wait_physics_frames(3)
	_me.eyes.snap()
	for k in 3:
		_brain._sense(0.5)
	_brain.picture.refresh()
	_casts_only("Spark")
	var in_water := _brain.threat.rate_from(_row(), spot)
	var dry := _brain.threat.rate_from(_row(), TestStage.floor_spot(_lab, _lip() + 4))
	assert_gt(in_water, dry, "water beside a lightning rival is worse than dry ground")
	_casts_only("Push")
	var no_shock_water := _brain.threat.rate_from(_row(), spot)
	assert_gte(no_shock_water, 0.0)


## _sealed_cache and _future_cache clear with the worth clock, not only on another book (#418).
func test_future_and_sealed_worth_clear_on_clock() -> void:
	await _stands(2)
	var before := _brain.goals.worth.future_worth("")
	assert_gt(before, 0.0)
	assert_false(_brain.goals.worth._future_cache.is_empty())
	_brain.clock += BrainGoals.BANDS_EVERY + 1.0
	_brain.goals.worth.future_worth("")
	assert_eq(_brain.goals.worth._future_cache.size(), 1)
	assert_eq(_brain.goals.worth._sealed_cache.size(), 0)
