extends "res://tests/support/cover_test.gd"

## A blow of the body lands on whoever it meets, seen or not (#348).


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
