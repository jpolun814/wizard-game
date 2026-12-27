extends TouchRows

## Scythe cuts whoever its blade meets, as it comes to them, each once (#366): the picture that is
## swung is the shape, turned on the tick. What it meets is worked out here from the picture's own
## pixels, not from the shape the game traces.

const TICKS := 26  # more than the swing and its fade
const BETWEEN := 8  # places looked at between two ticks

var _pixels_of_it: PackedVector2Array


func before_all() -> void:
	await super()
	_pixels_of_it = _pixels([Scythe.BLADE], Scythe.HANDLE)


## For each tick of the swing, how far the nearest of the picture's pixels comes to the body of a
## wizard whose feet are at `feet` from the hand (0 and below: inside it).
func _nearest(feet: Vector2, facing: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var top := feet + Vector2(0.0, -TALL + HALF_WIDE)
	var bottom := feet + Vector2(0.0, -HALF_WIDE)
	for tick in 14:
		var nearest := INF
		for k in BETWEEN + 1:
			var at := Scythe.lie(Vector2.ZERO, facing,
				Scythe.angle((tick + float(k) / BETWEEN) / 60.0))
			for pixel in _pixels_of_it:
				var middle := pixel + Vector2(0.5, 0.5)
				if facing < 0.0:
					middle.x = -middle.x
				var point := at * middle
				var near := Geometry2D.get_closest_point_to_segment(point, top, bottom)
				nearest = minf(nearest, point.distance_to(near) - HALF_WIDE)
		out.append(nearest)
	return out


## The tick a scythe swung by one who stands at `by` first cuts `who`, or -1; and how often.
func _swung(by: Wizard, who: Wizard) -> Array:
	var swing := Scythe.new()
	swing.caster = by
	_still(swing)
	assert_eq(who.stamina, float(who.max_stamina), "nothing is cut before the blade moves")
	var first := -1
	var times := 0
	var had := who.stamina
	for tick in TICKS:
		if swing.is_queued_for_deletion():
			break
		swing._physics_process(1.0 / 60.0)
		if who.stamina < had:
			first = tick if first < 0 else first
			times += 1
			had = who.stamina
			who.grace = 0  # (nothing but the scythe's own count keeps a second cut off)
	swing.free()
	return [first, times]


func test_cut_as_the_blade_comes_and_once() -> void:
	var places: Array[Vector2] = []
	# round the swing and clear of it: ahead, behind, over and under the hand
	for x: float in [-70.0, -20.0, 10.0, 60.0, 110.0, 150.0, 172.0, 190.0, 215.0]:
		for y: float in [-150.0, -60.0, 10.0, 70.0, 150.0, 240.0]:
			places.append(Vector2(x, y))
	var cut := 0
	for facing: float in [1.0, -1.0]:
		for place in places:
			var by := _wizard(Vector2.ZERO)
			by.global_position = _spot + Vector2(0.0, -900.0)
			by.facing = facing
			var hand := WizardStance.launch_tip(by)
			var feet := Vector2(place.x * facing, place.y)
			var near := _nearest(feet, facing)
			var who := _wizard(Vector2.ZERO)
			who.global_position = hand + feet
			var got := _swung(by, who)
			var sure := -1  # the first tick it is 2 px into the body
			var may := -1   # and the first it comes within 2 px of it
			for tick in near.size():
				may = tick if may < 0 and near[tick] < INTO else may
				sure = tick if sure < 0 and near[tick] <= -INTO else sure
			var where := "facing %d, feet %s from the hand" % [int(facing), feet]
			if may < 0:
				assert_eq(got[0], -1, where + ": the blade never comes near")
			elif sure >= 0:
				cut += 1
				assert_between(int(got[0]), may, sure, where + ": cut as it comes")
			assert_lte(int(got[1]), 1, where + ": once")
			who.free()
			by.free()
		await wait_physics_frames(1)
	assert_gt(cut, 20, "the places take in plenty of the swing")


## Stone between the caster and a body shelters it, as before.
func test_stone_shelters() -> void:
	for walled: bool in [true, false]:
		var by := _wizard(Vector2.ZERO)
		by.facing = 1.0
		var who := _wizard(Vector2(190.0, 0.0))
		var wall: StoneWall = _wall(Vector2(100.0, 10.0)) if walled else null
		await wait_physics_frames(60)  # (the wall rises)
		assert_eq(int(_swung(by, who)[1]), 0 if walled else 1, "walled %s" % walled)
		if walled:
			wall.free()
		who.free()
		by.free()


## With someone at arm's length, nearer than the staff reaches, it is taken up at the body (as
## whatever leaves the gem is), and so does not swing from beyond them.
func test_cut_at_arms_length() -> void:
	var by := _wizard(Vector2.ZERO)
	by.facing = 1.0
	var who := _wizard(Vector2(30.0, 0.0))
	await wait_physics_frames(2)
	var swing := Scythe.new()
	swing.caster = by
	swing.hand = SpellCast.start_of(SpellData.spells["Scythe"], by, 0.0, WizardStance.launch_tip(by))
	_still(swing)
	for tick in TICKS:
		if not swing.is_queued_for_deletion():
			swing._physics_process(1.0 / 60.0)
	assert_lt(who.stamina, float(Wizard.MAX_STAMINA), "cut")
	swing.free()
	who.free()
	by.free()


## The AI keeps out of the way of all the blade will come to.
func test_danger_wherever_it_would_cut() -> void:
	var by := _wizard(Vector2.ZERO)
	by.global_position = _spot + Vector2(0.0, -900.0)
	var hand := WizardStance.launch_tip(by)
	var swing := Scythe.new()
	swing.caster = by
	_still(swing)
	for x: float in [-20.0, 60.0, 110.0, 172.0, 215.0]:
		for y: float in [-60.0, 10.0, 70.0, 150.0]:
			var near := _nearest(Vector2(x, y), 1.0)
			if Array(near).min() > -INTO:
				continue
			for up: float in ASKED:
				assert_true(swing.danger_at(hand + Vector2(x, y - up)), "feet %s" % Vector2(x, y))
	assert_false(swing.danger_at(hand + Vector2(400.0, 0.0)), "well clear")
	swing.free()
	by.free()


## The figures the AI reads are the picture's, measured from the gem, which is where the spell is
## said to leave (so the same for whatever is carried): how far a level wizard is met (to their
## middle), how far from the hand the picture goes, and how long until the blade comes to one in
## front.
func test_the_data_says_the_pictures_figures() -> void:
	var by := _wizard(Vector2.ZERO)
	by.facing = 1.0
	var up := WizardStance.launch_tip(by).y - by.center().y  # how far the hand is over their middle
	var far := 0.0
	var radius := 0.0
	for pixel in _pixels_of_it:
		radius = maxf(radius, (pixel + Vector2(0.5, 0.5)).length())
	for x in range(100, 300, 2):
		# (a level wizard's feet, from the hand)
		if Array(_nearest(Vector2(x, TALL * 0.5 - up), 1.0)).min() <= 0.0:
			far = x
	var met := -1
	var near := _nearest(Vector2(100.0, TALL * 0.5 - up), 1.0)
	for tick in near.size():
		met = tick if met < 0 and near[tick] <= 0.0 else met
	var spell: Spell = SpellData.spells["Scythe"]
	assert_eq(spell.leaves, "gem")
	assert_almost_eq(float(spell.strikes["reach"]), Vector2(far, up).length(), 3.0)
	assert_almost_eq(float(spell.strikes["half"]), radius, 2.0)
	assert_almost_eq(float(spell.strikes["after"]), (met + 1) / 60.0, 1.5 / 60.0)
	by.free()
