extends "res://tests/support/brain_test.gd"

## What strikes from overhead works in a cave where the game lets it, and the brain knows where that
## is (#272).


## Something solid over the rival, its underside so far over their middle: rock, or a platform.
func _cover(over: float, layer: int, leaves := false) -> StaticBody2D:
	var body := StaticBody2D.new()
	if leaves:
		body.add_to_group("canopy")
	body.collision_layer = layer
	var form := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(600.0, 20.0)
	form.shape = shape
	body.add_child(form)
	_lab.add_child(body)
	body.global_position = _rival.center() - Vector2(0.0, over + 10.0)
	return body


func test_a_spell_from_overhead_is_ruled_out_only_by_what_stops_it() -> void:
	_lab.player.set_physics_process(false)
	_me.ledger = Ledger.complete()
	_rival = _wizard_at(_me.global_position + Vector2(-200.0, 0.0))
	_rival.set_physics_process(true)
	await wait_physics_frames(20)
	# spell, rock (1) or platform (16), how far over their middle, whether it finds them there
	# (each as it was seen to fall, drawn as the hand draws it)
	for row: Array in [
		["Spark", 1, 200.0, true], ["Spark", 1, 100.0, true], ["Spark", 1, 70.0, false],
		["Spark", 16, 200.0, false], ["Spark", 16, 100.0, false],
		["Stonefall", 1, 200.0, true], ["Stonefall", 16, 200.0, true], ["Stonefall", 1, 160.0, false],
		["Hailstorm", 1, 200.0, true], ["Hailstorm", 1, 130.0, false],
		["Blizzard", 1, 200.0, true], ["Blizzard", 1, 110.0, false],
		["Blizzard", 16, 110.0, true], ["Hailstorm", 16, 130.0, false],
	]:
		var cover := _cover(row[2], row[1])
		await wait_physics_frames(2)
		_brain._sense(0.1)
		_brain._sense(0.1)
		var said := "%s, layer %d, %d over them" % [row[0], row[1], row[2]]
		assert_eq(_brain.attack.possible(row[0], _brain.picture.foes[0]), row[3], said)
		# and so for the feet, and for what a rival is thought to do to it
		_me.ledger = Ledger.of([row[0]])
		_brain.places._note_blows()
		assert_eq(_brain.places.offense_from(_me.global_position) > 0.0, row[3], said)
		_me.ledger = Ledger.complete()
		cover.free()


func test_leaves_stop_only_what_does_not_fall_through_them() -> void:
	_lab.player.set_physics_process(false)
	_me.ledger = Ledger.complete()
	_rival = _wizard_at(_me.global_position + Vector2(-200.0, 0.0))
	await wait_physics_frames(3)
	var cover := _cover(110.0, 16, true)
	await wait_physics_frames(2)
	_brain._sense(0.1)
	_brain._sense(0.1)
	# (each as it was seen to fall through the leaves of a great tree, or not)
	var through := {"Spark": true, "Stonefall": true, "Blizzard": true, "Hailstorm": false}
	for name: String in through:
		assert_eq(_brain.attack.possible(name, _brain.picture.foes[0]), through[name], name)
	cover.free()


func test_a_spark_finds_a_rival_under_rock() -> void:
	_lab.player.set_physics_process(false)
	_brain.skill = 1.0
	_me.ledger = Ledger.of(["Spark"])
	_rival = _wizard_at(_me.global_position + Vector2(-200.0, 0.0))
	_rival.set_physics_process(true)
	await wait_physics_frames(20)
	var cover := _cover(130.0, 1)
	await wait_physics_frames(2)
	_brain._sense(0.1)
	_brain._sense(0.1)
	var full := _rival.max_stamina
	_me.caster.cast_stroke(SpellData.spells["Spark"].buttons, _brain.hand.attack_stroke("Spark"))
	await wait_physics_frames(10)
	assert_lt(_rival.max_stamina, full, "the game strikes them")
	assert_true(_brain.attack.possible("Spark", _brain.picture.foes[0]), "and the brain knows it")
	cover.free()
	TestStage.clear_transient(_lab)


func test_a_spark_from_a_rival_is_feared_under_rock_and_not_under_a_platform() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(-200.0, 0.0))
	await wait_physics_frames(3)
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.belief.record(_rival)["casts"] = {"Spark": 1000}
	_brain.belief.record(_rival)["total"] = 1000
	var harm := {}
	for layer: int in [1, 16]:
		var cover := _cover(200.0, layer)
		cover.global_position.x = _me.global_position.x
		await wait_physics_frames(2)
		_brain.threat._tables = {}
		_brain.threat.refresh()
		harm[layer] = _brain.threat.rate_at(_me.global_position)
		cover.free()
	assert_gt(harm[1], harm[16] * 10.0, "rock %.3f, platform %.3f" % [harm[1], harm[16]])
