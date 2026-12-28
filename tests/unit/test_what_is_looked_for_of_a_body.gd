extends "res://tests/support/cover_test.gd"

## No more of a body is looked for than the answer needs (#436), and the answer is the one that
## looking for all of it gives.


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
