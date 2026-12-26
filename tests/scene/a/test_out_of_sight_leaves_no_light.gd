extends CreatureStage

## A wizard this screen is told nothing of (Wizard.out_of_sight) leaves no light, fire or drips
## where it was last seen.


func _child_of(wizard: Wizard, kind: Script) -> Node:
	for child: Node in wizard.get_children():
		if is_instance_of(child, kind):
			return child
	return null


func test_the_light_of_a_stroke_goes_with_them() -> void:
	var wizard := _wizard(Vector2.ZERO)
	# (the body turns to the stroke, so it needs a caster: without one of its own it had one only when
	# a match recorder was about, which an earlier test that built a world had switched off)
	WizardHand.ensure_caster(wizard)
	wizard.casting = true
	await wait_seconds(0.2)
	var glow := _child_of(wizard, CastingGlow)
	assert_true(glow.is_in_group("lights"))
	wizard.out_of_sight = true
	await wait_seconds(0.3)
	assert_false(glow.is_in_group("lights"))
	wizard.free()


func test_the_flames_of_a_copy_are_no_fire_while_it_is_out_of_sight() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.burning_time = 30.0
	wizard.coat.tick(0.0)
	await wait_process_frames(2)
	var flames := _child_of(wizard, BodyFlames)
	assert_true(flames.is_in_group("fires"))
	wizard.out_of_sight = true
	await wait_process_frames(2)
	assert_false(flames.is_in_group("fires"))
	wizard.out_of_sight = false
	await wait_process_frames(2)
	assert_true(flames.is_in_group("fires"))
	wizard.free()


func test_no_drips_fall_where_one_out_of_sight_stood() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.wet_time = 30.0
	wizard.out_of_sight = true
	wizard.coat.tick(0.0)  # (the first also makes what is made once)
	wizard.coat.set_timers({"burn_in": 0.0, "show_in": 0.0, "rain": 1.0})
	var before := get_tree().get_node_count()
	wizard.coat.tick(0.0)
	assert_eq(get_tree().get_node_count(), before)
	wizard.free()
