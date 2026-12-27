extends "res://tests/support/cover_test.gd"

## What hides a wizard hides nobody whom the screen of the one looking shows plainly (#308): on
## a dedicated server whoever is hidden is not drawn at all.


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
	await wait_physics_frames(1)  # what a picture lets through is read once a tick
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
	await wait_physics_frames(1)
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
	Sight.any_of_body(there, func(point: Vector2, _through: float) -> bool:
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


## Every looker goes through the one list of what shows of a body, which is true for one tick
## and one place of the body.
func test_what_shows_of_a_body_is_worked_out_again_when_it_moves_or_the_tick_ends() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	var cloud := _cloud_over(there.center(), false)
	await wait_physics_frames(2)
	var first := BodyShares.of(there)
	assert_same(BodyShares.of(there), first, "the same tick and place")
	_assert_hidden(there, "in the cloud")
	there.global_position.y -= 150.0  # (moved within the tick, as a replay moves it)
	_assert_shown(there, "moved out of it")
	there.global_position.y += 150.0
	_assert_hidden(there, "and back")
	var again := BodyShares.of(there)
	cloud.free()
	await wait_physics_frames(1)
	assert_not_same(BodyShares.of(there), again, "another tick")
	_assert_shown(there, "the cloud is gone")


func test_a_body_off_the_screen_is_not_seen_and_nothing_of_it_is_worked_out() -> void:
	var there := _other_at(_me.global_position + Vector2(Eyes.HALF.x * 3.0, 0.0))
	await wait_physics_frames(2)
	assert_false(_me.eyes.sees_body(there))
	assert_false(there.has_meta(BodyShares.KEPT), "no point of it was looked for")
	# (its middle just past the edge: the near side of it is still on the screen)
	there.global_position.x += _me.eyes.rect().end.x + 5.0 - there.center().x
	assert_true(_me.eyes.sees_body(there), "a side of it is on the screen")


## The other points of a body are found only as far as somebody has needed them: whoever asks
## first, and however soon they were answered, the next is asked about every point there is.
func test_points_found_as_they_are_needed_are_those_of_a_full_look() -> void:
	var there := _other_at(_me.global_position + Vector2(NEAR, 0.0))
	for i in 7:
		_kelp_at(Vector2(there.global_position.x - 96.0 + i * 32.0, there.global_position.y))
	await wait_physics_frames(2)
	var full := _every_point(there)
	assert_eq(full, _asked(there, 100000), "all of them, in order")
	assert_gt(full.size(), 20, "a body's worth of points")
	for stops: Array in [[1, 7], [30, 2], [6, 100000], [12, 12], [100000, 1]]:
		there.remove_meta(BodyShares.KEPT)
		for stop: int in stops:
			assert_eq(_asked(there, stop), full.slice(0, stop), "asked in turn %s" % [stops])
		assert_eq(_asked(there, 100000), full, "and then to the end %s" % [stops])


## The points a body is asked about when the `stop`th of them is the first to show.
func _asked(there: Wizard, stop: int) -> Array:
	var asked := []
	Sight.any_of_body(there, func(point: Vector2, through: float) -> bool:
		asked.append([point, through])
		return asked.size() >= stop)
	return asked


## The same points as one plain look over all of it finds: the five, then every square of 4 px.
func _every_point(there: Wizard) -> Array:
	var covers := _lab.get_tree().get_nodes_in_group("covers")
	var hitbox: CollisionShape2D = there.find_children("*", "CollisionShape2D", false, false)[0]
	var shape := hitbox.shape
	var rect := shape.get_rect()
	var inner := rect.grow(-1.0)
	var mid := inner.get_center()
	var points: Array[Vector2] = [there.center()]
	for end: Vector2 in [Vector2(mid.x, inner.position.y), Vector2(mid.x, inner.end.y),
		Vector2(inner.position.x, mid.y), Vector2(inner.end.x, mid.y)]:
		points.append(hitbox.global_transform * end)
	var capsule := shape as CapsuleShape2D
	var spine := capsule.height * 0.5 - capsule.radius
	for y in range(2, int(rect.size.y), 4):
		for x in range(2, int(rect.size.x), 4):
			var local := rect.position + Vector2(x, y)
			if local.distance_to(Vector2(0.0, clampf(local.y, -spine, spine))) <= capsule.radius:
				points.append(hitbox.global_transform * local)
	var out := []
	for point: Vector2 in points:
		var through := Sight.shown_through(covers, point, there.z_index)
		if through >= Eyes.SEEN_UNLIT:
			out.append([point, through])
	return out


## Puffs too far from a point are passed over, which changes nothing: at every point about turned
## puffs of every age, the whole cloud lets through what all its puffs one on another do.
func test_spores_let_through_what_every_puff_over_a_point_does() -> void:
	var spores := SporePuff.new()
	spores.caster = _me
	spores.dice = RandomNumberGenerator.new()
	_lab.add_child(spores)
	_made.append(spores)
	spores.set_physics_process(false)
	for k in 12:
		var at := _me.global_position + Vector2(k * 23.0, -20.0 - (k % 3) * 31.0)
		spores._puffs.append({"pos": at, "vel": Vector2.ZERO, "born": at, "stopped": true,
			"age": 0.2 + k * 0.7, "size": 0.8 + (k % 5) * 0.11})
	var wrong := 0
	var covered := 0
	for x in range(-80, 360, 3):
		for y in range(-160, 60, 3):
			var point := _me.global_position + Vector2(x, y)
			var through := 1.0
			for puff: Dictionary in spores._puffs:
				var from: Vector2 = spores.to_local(point) - (puff["pos"] as Vector2)
				through *= PictureCover.square_lets_through(spores._texture, spores._square(puff),
					from.rotated(-spores._turn(puff)), spores._opacity(puff) * spores.modulate.a)
			covered += int(through < 1.0)
			wrong += int(spores.lets_through(point) != through)
	assert_gt(covered, 500, "the puffs cover plenty of it")
	assert_eq(wrong, 0)


func _kelp_at(foot: Vector2) -> void:
	var kelp := KelpPatch.new()
	kelp.bases.append(foot)
	_lab.add_child(kelp)
	_made.append(kelp)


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
