extends "res://tests/support/brain_test.gd"

## Worth and threat checks added for #418: Earthquake knock, pool shock, and worth cache clearing.


func _lip() -> int:
	return Lab.LAVA.y + Lab.SHIFT + 1


func _map() -> WorldNav:
	var floor_row := int(ArenaGen.GROUND_Y / ArenaGen.TILE)
	var nav := WorldNav.new()
	nav.origin = Vector2i(-40, floor_row - 20)
	var cells := TileGrid.new(Vector2i(80, 30))
	cells.fill_rect(Rect2i(0, 20, 80, 10), 0)
	for col in range(Lab.LAVA.x + Lab.SHIFT, Lab.LAVA.y + Lab.SHIFT + 1):
		for row in 3:
			cells.erase(Vector2i(col, floor_row + row) - nav.origin)
	nav.build(cells, 29)
	return nav


func _stands(tiles: int, off := 0.0) -> void:
	_me.global_position = TestStage.floor_spot(_lab, _lip() + tiles)
	_me.nav = _map()
	if off != 0.0:
		_rival = _wizard_at(_me.global_position + Vector2(off, 0.0))
	await wait_physics_frames(3)
	_me.eyes.snap()
	for k in 3:
		_brain._sense(0.5)
	_brain.picture.refresh()
	for k in 200:
		_brain.throws.look_over_places()


func _casts_only(spell: String) -> void:
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var id := _rival.get_instance_id()
	_brain.threat._tables[id] = (_brain.threat._tables[id] as Array).filter(
		func(row: Dictionary) -> bool: return row["spell"].spell_name == spell)


func _row() -> Dictionary:
	return _brain.picture.foes[0]


func _rate(off: float) -> float:
	var at: Vector2 = _row()["feet"]
	return _brain.threat.rate_from(_row(), at + Vector2(off, 0.0))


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
