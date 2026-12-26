extends "res://tests/support/cover_test.gd"

## A shadow of a wizard is not given away by what covers it (#348).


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
