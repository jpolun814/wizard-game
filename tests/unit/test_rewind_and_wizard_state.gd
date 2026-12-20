extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")


class RewindDummy:
	extends Node

	var val := 0

	func rewind_state() -> Dictionary:
		return {"val": val}

	func rewind_to(state: Dictionary) -> void:
		val = int(state["val"])


func test_rewind_keep_at_and_back() -> void:
	var node := RewindDummy.new()
	node.add_to_group(&"touchers")
	add_child(node)
	node.val = 10
	Rewind.keep(get_tree(), 1)
	node.val = 20
	Rewind.keep(get_tree(), 2)
	node.val = 30
	assert_true(Rewind.at(node, 1))
	assert_eq(node.val, 10)
	Rewind.back(node)
	assert_eq(node.val, 30)

	var newer := Node.new()
	newer.set_meta(&"made_at", 10)
	assert_false(Rewind.at(newer, 5))
	newer.free()
	remove_child(node)
	node.free()


func test_wizard_state_snapshot_and_restore_preserves_timers() -> void:
	var w: Wizard = WIZARD_SCENE.instantiate()
	add_child(w)
	w.global_position = Vector2(120.0, 45.0)
	w.velocity = Vector2(80.0, -30.0)
	w.max_stamina = 165.0
	w.stamina = 92.0
	w.wet_time = 3.0
	w.burning_time = 2.0
	w.oiled_time = 4.0
	w.frozen_time = 1.5
	w.lungs.air = 3.5

	var snap := WizardState.snapshot(w)
	var kept := WizardState.kept(w)

	w.global_position = Vector2(900.0, 500.0)
	w.velocity = Vector2.ZERO
	w.max_stamina = 50.0
	w.stamina = 10.0
	w.wet_time = 0.0
	w.burning_time = 0.0
	w.oiled_time = 0.0
	w.frozen_time = 0.0
	w.lungs.air = 8.0

	WizardState.restore_parts(w, kept)
	WizardState.restore(w, snap)

	assert_almost_eq(w.global_position.x, 120.0, 0.01)
	assert_almost_eq(w.global_position.y, 45.0, 0.01)
	assert_almost_eq(w.stamina, 92.0, 0.01)
	assert_almost_eq(w.max_stamina, 165.0, 0.01)
	assert_almost_eq(w.wet_time, 3.0, 0.05)
	assert_almost_eq(w.burning_time, 2.0, 0.05)
	assert_almost_eq(w.oiled_time, 4.0, 0.05)
	assert_almost_eq(w.frozen_time, 1.5, 0.05)
	assert_almost_eq(w.lungs.air, 3.5, 0.05)

	remove_child(w)
	w.free()


func test_casting_may_cast_for_checks_authority() -> void:
	var w: Wizard = WIZARD_SCENE.instantiate()
	add_child(w)
	var auth := w.get_multiplayer_authority()
	assert_true(Casting.may_cast_for(w, auth))
	assert_false(Casting.may_cast_for(w, auth + 999))
	remove_child(w)
	w.free()
