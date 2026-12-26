extends "res://tests/support/brain_test.gd"

## What hides a wizard hides nobody whom the screen of the one looking shows plainly (#308): on
## a dedicated server whoever is hidden is not drawn at all.

const FAR := 370.0  # past what an eclipse leaves in sight, and on the screen
const NEAR := 150.0  # close by

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	super()


func test_an_eclipse_hides_nobody_before_its_dark_has_fallen() -> void:
	var eclipse := _eclipse_aged(0.5)
	assert_false(_hidden(_me.center() + Vector2(FAR, 0.0)), "the screen is still light")
	eclipse._age = Eclipse.DEEPEN
	await wait_physics_frames(1)
	assert_true(_hidden(_me.center() + Vector2(FAR, 0.0)), "it is dark")


func test_an_eclipse_hides_nobody_who_stands_in_a_light() -> void:
	_eclipse_aged(Eclipse.DEEPEN)
	var there := _me.center() + Vector2(Flare.LIGHT_RADIUS + 150.0, 0.0)
	assert_true(_hidden(there), "it is dark there")
	_flare_at(there)
	await wait_physics_frames(1)
	assert_false(_hidden(there), "the light shows whoever is in it")


func test_a_light_at_your_own_feet_shows_nobody_past_its_reach() -> void:
	_eclipse_aged(Eclipse.DEEPEN)
	_flare_at(_me.center())
	await wait_physics_frames(1)
	assert_true(_hidden(_me.center() + Vector2(Flare.LIGHT_RADIUS + 50.0, 0.0)))


func test_whoever_is_wholly_in_a_cloud_is_hidden_from_close_by_and_from_afar() -> void:
	for storm: bool in [false, true]:
		var cloud := _cloud_over(_me.global_position + Vector2(NEAR, -37.0), storm)
		var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
		for away: float in [NEAR, FAR]:
			there.global_position.x = _me.global_position.x + away
			cloud.home = there.center()
			await wait_process_frames(2)
			_assert_hidden(there, "%.0f px off, storm %s" % [away, storm])
		there.free()
		cloud.free()


func test_a_thundercloud_hides_while_it_flashes() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var cloud := _cloud_over(there.center(), true)
	cloud._flash = 1.0
	await wait_process_frames(1)
	_assert_hidden(there, "in the flash")


func test_whoever_sticks_out_of_a_cloud_is_seen() -> void:
	var there := _other_at(_me.global_position + Vector2(FAR, 0.0))
	# (the left edge of the picture runs down the middle of the wizard)
	var cloud := _cloud_over(there.center(), false)
	cloud.home.x += cloud._sprite.texture.get_width() * 0.5
	await wait_process_frames(2)
	_assert_shown(there, "half out")


func test_whoever_looks_out_of_a_cloud_sees_the_open_sky() -> void:
	_cloud_over(_me.center(), false)
	await wait_process_frames(2)
	var there := _other_at(_me.global_position + Vector2(FAR, 0.0))
	_assert_shown(there, "seen from inside")


func test_whoever_is_wholly_in_a_cloud_of_the_peaks_is_hidden() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var cloud := SnowCloud.new()
	cloud.position = there.center()
	cloud.left = there.center().x - 2000.0
	cloud.right = there.center().x + 2000.0
	_lab.add_child(cloud)
	_made.append(cloud)
	cloud._sprite.texture = SnowCloud.PICTURES[0]  # the big one (the others are barely a wizard tall)
	await wait_process_frames(2)
	_assert_hidden(there, "in the snow cloud")


func test_whoever_is_wholly_in_a_geyser_is_hidden() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var geyser := Geyser.new()
	geyser.position = there.global_position
	_lab.add_child(geyser)
	_made.append(geyser)
	geyser.set_physics_process(false)
	there.global_position.y = geyser.global_position.y - 30.0  # thrown up into the column
	_assert_shown(there, "before it bursts")
	geyser._burst = true
	geyser._age = geyser.warning + Geyser.RISE
	_assert_hidden(there, "in the column")
	there.global_position.x += 24.0
	_assert_shown(there, "half out of it")


func test_whoever_is_wholly_in_a_thick_spore_puff_is_hidden() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var spores := SporePuff.new()
	spores.caster = _me
	spores.dice = RandomNumberGenerator.new()
	_lab.add_child(spores)
	_made.append(spores)
	spores.set_physics_process(false)
	_assert_shown(there, "before any spores are on them")
	for y in range(0, 90, 15):
		for k in 4:  # (puff on puff, as they hang where they stop)
			var at := there.global_position + Vector2(0.0, -y)
			spores._puffs.append({"pos": at, "vel": Vector2.ZERO, "born": at, "age": SporePuff.LIFE * 0.4,
				"size": 1.0, "stopped": true})
	_assert_hidden(there, "under the spores")


func test_kelp_hides_what_is_behind_a_strand_and_shows_what_is_in_a_gap() -> void:
	var foot := _me.global_position + Vector2(NEAR, 10.0)
	_kelp_at(foot)
	for away: float in [NEAR - 40.0, FAR]:
		var from := Vector2(foot.x - away, _me.center().y)
		var covered := 0
		var open := 0
		for x in range(-20, 21):
			for y in range(20, 200, 7):
				if Sight.blocked(_lab.get_tree(), from, foot + Vector2(x, -y), null):
					covered += 1
				else:
					open += 1
		assert_gt(covered, 50, "behind the leaves, %.0f px off" % away)
		assert_gt(open, 50, "between the leaves, %.0f px off" % away)
		assert_false(Sight.blocked(_lab.get_tree(), from, foot + Vector2(40.0, -60.0),
			null), "beside the strand")


## The head, feet, middle and sides can each be behind a leaf while the screen shows plenty of the
## wizard between them: then they are seen.
func test_a_wizard_seen_only_through_a_gap_in_the_kelp_is_seen() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var bases := there.global_position.x - 96.0
	for i in 7:
		_kelp_at(Vector2(bases + i * 32.0, there.global_position.y))
	var at := _behind_leaves_at_five_points(there)
	assert_ne(at, Vector2.INF, "a place where all five are behind leaves")
	there.global_position = at
	_assert_shown(there, "between the leaves")


## Feet for a wizard near where they stand, whose middle, head, feet and sides are all covered.
func _behind_leaves_at_five_points(there: Wizard) -> Vector2:
	var start := there.global_position
	for step in 32 * 64:  # (along the floor, and up, as a swimmer is)
		var feet := start + Vector2(step % 32, -(step / 32))
		# (as they would be standing there)
		var middle := feet + (there.center() - there.global_position)
		var covered := [middle, feet + Vector2(0, -73), feet + Vector2(0, -1), middle + Vector2(-11, 0),
			middle + Vector2(11, 0)].all(func(point: Vector2) -> bool:
				return Sight.blocked(_lab.get_tree(), _me.center(), point, _me))
		if covered:
			return feet
	return Vector2.INF


## The rest of a body is looked over for gaps in a picture: with none near it, the dark or the smoke
## hides it at the five points, and no more are asked.
func test_a_body_with_no_picture_near_it_is_asked_at_five_points() -> void:
	var there := _other_at(_me.global_position + Vector2(FAR, 0.0))
	var asked := []
	Sight.any_of_body(there, func(point: Vector2, _covers: Array) -> bool:
		asked.append(point)
		return false)
	assert_eq(asked.size(), 5)


func test_what_is_drawn_over_kelp_or_is_the_cloud_itself_is_not_covered_by_it() -> void:
	var cloud := _cloud_over(_me.center() + Vector2(NEAR, 0.0), true)
	await wait_process_frames(2)
	assert_true(_me.eyes.sees_node(cloud), "a thundercloud does not hide itself")
	cloud.free()
	var foot := _me.global_position + Vector2(NEAR, 10.0)
	_kelp_at(foot)
	var page := Node2D.new()
	page.z_index = 3  # as a page: over the kelp
	_lab.add_child(page)
	_made.append(page)
	for y in range(20, 200, 7):
		page.global_position = foot + Vector2(0.0, -y)
		assert_true(_me.eyes.sees_node(page), "drawn over the kelp at %d" % y)


func test_a_head_out_of_the_smoke_is_seen() -> void:
	var there := _other_at(_me.global_position + Vector2(FAR, 0.0))
	var plume := SmokePlume.new()
	_lab.add_child(plume)
	_made.append(plume)
	plume.set_physics_process(false)
	plume.global_position = there.global_position
	plume._age = SmokePlume.RISE_SECONDS * 50.0 / SmokePlume.HEIGHT  # climbed to their chest
	assert_true(Sight.blocked(_lab.get_tree(), _me.center(), there.center(), _me),
		"the middle is in the smoke")
	_assert_shown(there, "the head is over it")


func test_a_smoke_screen_hides_exactly_where_its_veil_is_drawn() -> void:
	var smoke := _smoke_screen(_me.center() + Vector2(NEAR, 0.0))
	var from := _me.center()
	var wrong := 0
	var hidden := 0
	for x in range(0, 420, 12):
		for y in range(-120, 80, 12):
			var point := from + Vector2(x, y)
			var veiled := smoke.smoke_along(from, point) > SmokePlume.DEPTH
			hidden += int(veiled)
			wrong += int(veiled != Sight.blocked(_lab.get_tree(), from, point, _me))
	assert_gt(hidden, 0, "it hides something")
	assert_eq(wrong, 0, "points where the question and the veil differ")


func test_the_smoke_of_two_banks_on_a_line_is_summed_as_the_veil_sums_it() -> void:
	var first := _smoke_screen(_me.center() + Vector2(100.0, 0.0))
	var second := _smoke_screen(_me.center() + Vector2(220.0, 0.0))
	for smoke: SmokeScreen in [first, second]:
		smoke._age = 1.0  # thin: neither hides anything by itself
	var from := _me.center()
	var point := from + Vector2(FAR, 0.0)
	assert_lt(first.smoke_along(from, point), SmokePlume.DEPTH, "one alone")
	assert_lt(second.smoke_along(from, point), SmokePlume.DEPTH, "the other alone")
	assert_gt(first.smoke_along(from, point) + second.smoke_along(from, point), SmokePlume.DEPTH)
	assert_true(Sight.blocked(_lab.get_tree(), from, point, _me), "both together")


## A fist, claws and a golem's fist need no sight: whoever they meet, they have hit.
func test_a_blow_lands_on_whoever_cannot_be_seen_in_a_cloud_or_a_smoke_screen() -> void:
	var middle := _me.center() + Vector2(20.0, 0.0)
	for where: String in ["cloud", "smoke"]:
		var cover: Node2D = (_cloud_over(middle, false) if where == "cloud"
			else _smoke_screen(middle))
		for blow: String in ["punch", "claws", "golem"]:
			_me.facing = 1.0
			var there := _other_at(_me.global_position + Vector2(40.0, 0.0))
			await wait_process_frames(2)
			_assert_hidden(there, "%s, %s" % [where, blow])
			var before := there.stamina
			_strike_with(blow)
			assert_lt(there.stamina, before, "the %s lands in the %s" % [blow, where])
			there.free()
		cover.free()


## One blow of a kind, swung and landed.
func _strike_with(blow: String) -> void:
	match blow:
		"punch":
			_me.punch.tick(Punch.COOLDOWN)  # rested from the last
			_me.punch.swing()
			_me.punch.tick(Punch.DELAY + 0.01)
		"claws":
			_me.bear.begin()
			_me.bear.claw()
			_me.bear.tick(WildShape.CLAW_DELAY + 0.01)
			_me.bear.end()
		"golem":
			_me.golem.begin()
			_me.golem.tick(2.0)  # the stone rises
			_me.golem.tick(2.0)  # and stands up
			_me.golem.slam()
			_me.golem.tick(GolemForm.SLAM_DELAY + 0.01)
			_me.golem.end()


## A shadow of a wizard is made out as the wizard is: by any part of the same body. Were it asked by
## its middle alone, standing half out of a cloud would give it away.
func test_a_decoy_round_the_edge_of_a_cloud_is_seen_where_a_wizard_is() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var owner_of_it := _other_at(_me.global_position + Vector2(-3000.0, 0.0))
	var decoy := Decoy.new()
	decoy.caster = owner_of_it
	decoy.state = _lab.state
	decoy.position = there.global_position
	_lab.add_child(decoy)
	decoy.set_physics_process(false)
	var sentinel := Sentinel.new()
	sentinel.position = _me.center()
	_lab.add_child(sentinel)
	_made.append(sentinel)
	sentinel.set_physics_process(false)
	var cloud := _cloud_over(there.center(), false)
	await wait_process_frames(2)
	var half := cloud._sprite.texture.get_size() * 0.5
	var start := there.global_position
	var seen := 0
	var hidden := 0
	var by_eyes := 0
	var by_sentinel := 0
	for dx in range(-int(half.x) - 20, 4, 4):
		for dy: float in [0.0, -20.0, 20.0, 40.0]:
			there.global_position = start + Vector2(dx, dy)
			decoy.global_position = there.global_position
			var wizard_seen := _me.eyes.sees_wizard(there)
			_brain.sight.notice_decoys(0.016)
			by_eyes += int(wizard_seen != (_brain.sight.unseen[decoy.get_instance_id()] == 0.0))
			by_sentinel += int(sentinel.sees(there.center(), there)
				!= sentinel.sees(decoy.center(), decoy))
			seen += int(wizard_seen)
			hidden += int(not wizard_seen)
	assert_gt(seen, 0, "places where they show")
	assert_gt(hidden, 0, "places where they do not")
	assert_eq(by_eyes, 0, "places where a brain sees one and not the other")
	assert_eq(by_sentinel, 0, "places where a sentinel does")


## The shape a decoy is asked over is nothing that a shot or a body runs into.
func test_a_decoy_has_no_body_to_run_into() -> void:
	var decoy := Decoy.new()
	decoy.position = _me.global_position + Vector2(NEAR, 0.0)
	_lab.add_child(decoy)
	decoy.set_physics_process(false)
	await wait_physics_frames(2)
	var query := PhysicsPointQueryParameters2D.new()
	query.position = decoy.center()
	query.collision_mask = 0xffffffff
	query.collide_with_areas = true
	assert_eq(_lab.get_world_2d().direct_space_state.intersect_point(query).size(), 0)


## Another wizard, gone with the test.
func _other_at(feet: Vector2) -> Wizard:
	var there := _wizard_at(feet)
	_made.append(there)
	return there


func _assert_hidden(there: Wizard, why: String) -> void:
	assert_false(_me.eyes.sees_wizard(there), "eyes: " + why)
	assert_false(_told(there), "server: " + why)


func _assert_shown(there: Wizard, why: String) -> void:
	assert_true(_me.eyes.sees_wizard(there), "eyes: " + why)
	assert_true(_told(there), "server: " + why)


func _told(there: Wizard) -> bool:
	var everywhere := Rect2(_me.center(), Vector2.ZERO).grow(4000.0)
	return Interest.new().shows(_me, _me.eyes, everywhere, there)


func _cloud_over(point: Vector2, storm: bool) -> SkyCloud:
	var cloud := SkyCloud.new()
	cloud.storm = storm
	cloud.span = Rect2(point, Vector2.ZERO).grow(2000.0)
	cloud.home = point
	_lab.add_child(cloud)
	_made.append(cloud)
	return cloud


func _kelp_at(foot: Vector2) -> void:
	var kelp := KelpPatch.new()
	kelp.bases.append(foot)
	_lab.add_child(kelp)
	_made.append(kelp)


## A bank of smoke drawn upward through a point, fully grown.
func _smoke_screen(middle: Vector2) -> SmokeScreen:
	var smoke := SmokeScreen.new()
	for k in 25:
		smoke.line.append(middle + Vector2(sin(k * 0.5) * 8.0, 120.0 - k * 10.0))
	_lab.add_child(smoke)
	_made.append(smoke)
	smoke.set_physics_process(false)
	smoke._age = SmokeScreen.THICKEN
	return smoke


func _hidden(point: Vector2) -> bool:
	return Sight.blocked(_lab.get_tree(), _me.center(), point, _me)


func _eclipse_aged(age: float) -> Eclipse:
	var eclipse := Eclipse.new()
	_lab.add_child(eclipse)
	eclipse._age = age
	_made.append(eclipse)
	return eclipse


func _flare_at(point: Vector2) -> void:
	var flare := Flare.new()
	flare.caster = _me
	_lab.add_child(flare)
	flare.global_position = point
	_made.append(flare)
