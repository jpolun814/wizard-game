extends TouchRows

## The walls, the snow, the clouds, the plant, the beasts and the ground take hold where what is
## drawn of them meets the body's hitbox (#409): 2 px into it counts, and 2 px clear does not.

var _high: Vector2  # a place in the open air over the lab's floor


func before_all() -> void:
	await super()
	_high = _spot + Vector2(0.0, -400.0)


func _who(feet: Vector2) -> Wizard:
	var wizard := _wizard(Vector2.ZERO)
	wizard.global_position = feet
	return wizard


func _lost(who: Wizard) -> float:
	return Wizard.MAX_STAMINA * 2.0 - who.max_stamina - who.stamina


## Asks `hurt` of a fresh wizard 2 px into the thing and of one 2 px clear of it; `place` gives the
## feet for a gap.
func _both(what: String, place: Callable, hurt: Callable) -> void:
	for gap: float in [-INTO, INTO]:
		var who := _who(place.call(gap))
		assert_eq(hurt.call(who), gap < 0.0,
			"%s: 2 px %s" % [what, "into it" if gap < 0.0 else "clear"])
		who.free()


func test_the_closing_walls_burn_any_part_of_a_body_past_them() -> void:
	var walls := ClosingWalls.new()
	walls.state = MatchState.new()
	_lab.add_child(walls)
	walls.set_physics_process(false)
	walls._age = 100000.0
	assert_gt(walls.closed(), 0.0, "they have moved")
	var burn := func(who: Wizard) -> bool:
		walls._physics_process(0.0)
		return _lost(who) > 0.0
	_both("the west wall", func(gap: float) -> Vector2:
		return Vector2(walls.safe_left() + HALF_WIDE + gap, _high.y), burn)
	_both("the east wall", func(gap: float) -> Vector2:
		return Vector2(walls.safe_right() - HALF_WIDE - gap, _high.y), burn)
	walls.free()


func test_the_snow_takes_whoever_it_reaches() -> void:
	var snow := Avalanche.new()
	var caught := func(who: Wizard) -> bool: return snow._caught(who, _high)
	_both("its front", func(gap: float) -> Vector2:
		return _high + Vector2(Avalanche.REACH + HALF_WIDE + gap, 0.0), caught)
	_both("its top", func(gap: float) -> Vector2:
		return _high + Vector2(0.0, -Avalanche.HEIGHT - gap), caught)
	snow.free()


func test_a_thundercloud_stings_who_touches_its_picture_and_strikes_who_touches_its_bolt() -> void:
	var cloud := SkyCloud.new()
	cloud.storm = true
	cloud.home = _high + Vector2(0.0, -600.0)
	cloud.span = Rect2(_high - Vector2(4000.0, 4000.0), Vector2(8000.0, 8000.0))
	cloud.rise = 0.0
	_lab.add_child(cloud)
	cloud.set_process(false)
	var picture: Texture2D = SkyCloud.STORMY[cloud.kind]
	var image := picture.get_image()
	var pixels := PackedVector2Array()
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.1:
				pixels.append(Vector2(x, y) - picture.get_size() * 0.5)
	for side: String in ["head", "feet", "right side", "left side"]:
		_both("the cloud at the %s" % side, func(gap: float) -> Vector2:
			return cloud.global_position + (_by_pixels(pixels, gap)[side] as Vector2),
			func(who: Wizard) -> bool:
				if cloud.has_meta(HarmClock.COUNTS):
					cloud.remove_meta(HarmClock.COUNTS)
				cloud._crackle()
				var stung := _lost(who) > 0.0
				if stung:
					assert_true(cloud.danger_at(who.global_position + Vector2(0.0, -10.0)),
						"danger where it stings, %s" % (who.global_position - cloud.global_position))
				return stung)
	var bolt := cloud._strip_for(0, cloud.global_position)
	_both("its bolt", func(gap: float) -> Vector2:
		return Vector2(bolt.position.x - HALF_WIDE - gap, bolt.end.y - 10.0),
		func(who: Wizard) -> bool:
			cloud._strike(0)
			return _lost(who) > 0.0)
	cloud.free()


func test_a_flytrap_springs_at_a_body_that_touches_what_shows_of_it() -> void:
	var plant := Flytrap.new()
	plant.position = _spot
	_lab.add_child(plant)
	plant.set_physics_process(false)
	plant.global_position = _high
	plant._state = "waiting"
	# what shows: the frames' rows over the soil, the plant sunk as it lurks
	var sunk := Flytrap.FRAME * 0.5 - Flytrap.SOIL + Flytrap.SOIL * (1.0 - Flytrap.LURKING)
	var corner := Vector2(-Flytrap.FRAME * 0.5, -Flytrap.FRAME * 0.5 + sunk)
	var image := Flytrap.PLANT.get_image()
	var pixels := PackedVector2Array()
	var half := 0.0
	for k in 3:
		for y in Flytrap.FRAME:
			for x in Flytrap.FRAME:
				var at := corner + Vector2(x, y)
				if at.y + 1.0 > 0.0 or image.get_pixel(k * Flytrap.FRAME + x, y).a <= 0.1:
					continue
				half = maxf(half, maxf(absf(at.x), absf(at.x + 1.0)))
				if plant._picture.flip_h:
					at.x = -at.x - 1.0
				pixels.append(at)
	for side: String in ["head", "right side", "left side"]:
		_both("the trap at the %s" % side, func(gap: float) -> Vector2:
			return _high + (_by_pixels(pixels, gap)[side] as Vector2),
			func(who: Wizard) -> bool:
				var prey: bool = plant._prey() == who
				if prey:
					assert_true(plant.danger_at(who.global_position + Vector2(0.0, -10.0)))
				return prey)
	assert_almost_eq(float(SpellData.spells["Flytrap"].strikes["half"]), half, 2.0,
		"the spell's data says how wide it is")
	plant.free()


func test_an_eagle_takes_whoever_the_stroke_reaches() -> void:
	var line := PackedVector2Array([_high + Vector2(-50.0, -80.0), _high + Vector2(0.0, 0.0),
		_high + Vector2(50.0, -80.0)])
	_both("under the U", func(gap: float) -> Vector2: return _high + Vector2(0.0, TALL + gap),
		func(who: Wizard) -> bool: return Eagle.pick(get_tree(), line) == String(who.name))


func test_a_piranha_bites_whatever_of_a_body_it_touches() -> void:
	var shoal := Piranhas.new()
	shoal.water = Rect2(_high.x - 150.0, _high.y, 300.0, 120.0)
	shoal.count = 1
	_lab.add_child(shoal)
	shoal.set_physics_process(false)
	var fish := Vector2(_high.x, _high.y + 16.0)
	_both("a fish from below", func(gap: float) -> Vector2:
		return fish + Vector2(0.0, -Piranhas.FISH_THICK * 0.5 - gap),
		func(who: Wizard) -> bool:
			shoal._fish[0]["pos"] = fish
			shoal._fish[0]["bite"] = 0.0
			shoal._physics_process(0.0)
			return _lost(who) > 0.0)
	shoal.free()


## A fire that is one round flame, for the gas.
class Ember extends Node2D:
	func flame_shape() -> Pieces:
		var out := Pieces.new()
		out.add_circle(global_position, 10.0)
		return out

	func fire_profile() -> Array:
		return [{"at": global_position, "heat": 1.0, "size": 10.0, "shot": false}]


func test_gas_catches_from_a_flame_that_reaches_it() -> void:
	var gas := GasBank.new()
	var tile := float(ArenaGen.TILE)
	gas.column = int(_high.x / tile)
	gas.floors = PackedInt32Array([int(_high.y / tile)])
	gas.tops = PackedInt32Array([int(_high.y / tile) - 4])
	_lab.add_child(gas)
	gas.set_physics_process(false)
	var flame := Ember.new()
	flame.add_to_group("fires")
	_lab.add_child(flame)
	for gap: float in [-INTO, INTO]:
		flame.global_position = Vector2(gas.box.end.x + 10.0 + gap, gas.box.get_center().y)
		assert_eq(gas._burning(), gap < 0.0, "2 px %s" % ("into it" if gap < 0.0 else "clear"))
	flame.free()
	gas.free()


func test_burning_ground_burns_what_its_flames_reach() -> void:
	var patch := Hazard.lay(_high, 48.0, 30.0)
	_lab.add_child(patch)
	await wait_physics_frames(1)
	var drawn := patch.flame_shape().bounds
	assert_lt(drawn.position.y, _high.y - 22.0, "the flames stand well over the old 14 px")
	# the feet 20 px up: among the flames, and then over their tips
	for row: Array in [[_high.y - 20.0, true], [drawn.position.y - INTO, false]]:
		var who := _who(Vector2(_high.x, row[0]))
		await wait_physics_frames(3)
		assert_eq(_lost(who) > 0.0, row[1], "feet %d px up" % int(_high.y - float(row[0])))
		if row[1]:
			assert_true(patch.danger_at(who.global_position + Vector2(0.0, -10.0)))
		who.free()
	patch.free()


func test_kelp_slows_who_touches_a_strand_and_not_who_stands_between_two() -> void:
	var patch := KelpPatch.new()
	patch.bases = [_high, _high + Vector2(200.0, 0.0)] as Array[Vector2]
	_lab.add_child(patch)
	patch._phases.fill(0.0)  # (upright)
	var solid := Drawn.solid_box(KelpPatch.VINE)
	var slowed := func(who: Wizard) -> bool:
		patch.touch(who)
		return who.slow_time > 0.0
	_both("beside a strand", func(gap: float) -> Vector2:
		return _high + Vector2(solid.end.x + HALF_WIDE + gap, 0.0), slowed)
	var between := _who(_high + Vector2(100.0, 0.0))
	assert_false(slowed.call(between), "in the gap")
	between.free()
	patch.free()


func test_lava_burns_whatever_of_a_body_it_touches() -> void:
	var pool := Rect2(_high.x, _high.y - 16.0, 96.0, 16.0)
	for flowing: bool in [false, true]:
		var lava := Pond.new()
		lava.lava = true
		lava.position = pool.position
		lava.width = pool.size.x
		lava.depth = pool.size.y
		_lab.add_child(lava)
		lava.set_physics_process(false)
		if flowing:
			lava.grid = LiquidGrid.new()
			lava.grid.setup(pool.grow(32.0))
			lava.grid.fill(pool)
		var beside := func(gap: float) -> Vector2:
			return Vector2(pool.position.x - HALF_WIDE - gap, pool.end.y)
		_both("its side, flowing %s" % flowing, beside, func(who: Wizard) -> bool:
			var burns := PondQueries.touches(lava, Touching.of(who))
			if burns:
				assert_true(lava.danger_at(who.global_position + Vector2(0.0, -10.0)))
			return burns)
		var who := _who(beside.call(-INTO))
		await wait_physics_frames(3)
		lava._physics_process(1.0 / 60.0)
		assert_gt(_lost(who), 0.0, "it burns one it only touches")
		who.free()
		lava.free()


## The solid pixels, ahead of the middle, of the frame a creature's blow lands in, from its feet.
func _blow_pixels(mob: Mob, frame: int) -> PackedVector2Array:
	var picture := mob._visual.sprite_frames.get_frame_texture("attack", frame)
	var image := picture.get_image()
	var corner := Vector2(-picture.get_width() * 0.5, -picture.get_height())
	if picture is AtlasTexture:
		corner += (picture as AtlasTexture).margin.position
	var out := PackedVector2Array()
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.1 and corner.x + x >= 0.0:
				out.append(corner + Vector2(x, y))
	return out


func test_a_creature_strikes_what_its_blow_as_drawn_meets() -> void:
	for row: Array in [["giant", 3], ["knight", 4], ["basic", 4]]:
		var mob := _mob(row[0])
		mob.set_physics_process(false)
		mob.spawn_left = 0.0
		mob.global_position = _high
		mob.facing = 1.0
		var frames := mob._visual.sprite_frames.get_frame_count("attack")
		var pixels := _blow_pixels(mob, mini(row[1], frames - 1))
		var far := 0.0
		for pixel in pixels:
			far = maxf(far, pixel.x + 1.0)
		print("%s: its blow reaches %d px ahead" % [row[0], far])
		assert_almost_eq(mob.reaching.reach(), far, 2.0, "the reach the AI is told")
		_both("%s's blow" % row[0], func(gap: float) -> Vector2:
			return _high + (_by_pixels(pixels, gap)["right side"] as Vector2),
			func(who: Wizard) -> bool:
				if row[0] == "giant":
					mob.stomp.land()
				else:
					mob._swing_at = who
					mob._windup = 0.001
					mob._cooldown = 0.0
					mob._update_melee(0.01, who)
				return _lost(who) > 0.0)
		mob.free()
