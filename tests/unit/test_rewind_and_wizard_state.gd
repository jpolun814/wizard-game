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


class Vine:
	extends Node2D

	func can_grab(_hitbox: Touching, _hands: Vector2) -> bool:
		return true

	func climbs_at(_hands: Vector2) -> bool:
		return true

	func vine_x() -> float:
		return 0.0


class Toucher:
	extends Node2D

	var touched := 0

	func touch(_wizard: Wizard) -> void:
		touched += 1


## A vine takes the place of the walk, not of what is round the body: a spring mends whoever hangs
## in it, and spores choke them, in a tick as it is played and in one played over.
func test_what_is_round_a_wizard_reaches_them_on_a_vine() -> void:
	var w: Wizard = WIZARD_SCENE.instantiate()
	add_child(w)
	w.set_physics_process(false)
	var vine := Vine.new()
	vine.add_to_group(&"climbables")
	add_child(vine)
	var round_them := Toucher.new()
	round_them.add_to_group(&"touchers")
	add_child(round_them)
	var up := InputRecord.new()
	up.climb = true
	for replayed: bool in [false, true]:
		round_them.touched = 0
		w.replaying = replayed
		WizardStep.tick(w, up, WizardPredict.DELTA)
		assert_true(w.vine.hanging())
		assert_eq(round_them.touched, 1, "played over: %s" % replayed)
	for node: Node in [round_them, vine, w]:
		node.free()


## What a person's machine is told of its own wizard must be all its own step reads: a wizard the
## Blessing of the Deep Breath holds does not run out of air there.
func test_a_told_wizard_has_their_deep_breath_and_their_rockets_drive() -> void:
	var server: Wizard = WIZARD_SCENE.instantiate()
	var mine: Wizard = WIZARD_SCENE.instantiate()
	add_child(server)
	add_child(mine)
	server.lungs.grant_deep(Lungs.DEEP_BREATH)
	RocketJump.cast(server, 3)
	server.rocket_time -= 0.3  # (a moment into the climb)

	WizardState.restore(mine, WizardState.snapshot(server))

	assert_almost_eq(mine.deep_breath_time, Lungs.DEEP_BREATH, 0.05)
	WizardMotion.fall(mine, WizardPredict.DELTA)
	WizardMotion.fall(server, WizardPredict.DELTA)
	assert_eq(mine.velocity.y, server.velocity.y, "lifted as the server lifts them")
	assert_lt(mine.velocity.y, 0.0)
	for w: Wizard in [server, mine]:
		remove_child(w)
		w.free()


func test_a_record_keeps_the_hold_on_a_vine() -> void:
	var w: Wizard = WIZARD_SCENE.instantiate()
	add_child(w)
	var vine := Vine.new()
	vine.add_to_group(&"climbables")
	add_child(vine)
	var up := InputRecord.new()
	up.climb = true
	w.pad.take(up)
	assert_true(w.vine.climb())
	var held := WizardState.kept(w)

	var off := InputRecord.new()
	off.let_go = true
	w.pad.take(off)
	assert_false(w.vine.climb())
	assert_false(w.vine.hanging())

	WizardState.restore_parts(w, held)
	assert_true(w.vine.hanging(), "on it again, as at that tick")
	w.pad.take(up)
	assert_true(w.vine.climb(), "with no wait before it can be held")

	vine.free()
	WizardState.restore_parts(w, held)
	assert_false(w.vine.hanging(), "a vine that is gone is not held")
	remove_child(w)
	w.free()
