extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _rival: Wizard


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_rival = WIZARD_SCENE.instantiate()
	_rival.name = "BehaviorRival"
	_rival.human = false
	_lab.add_child(_rival)
	_rival.global_position = TestStage.floor_spot(_lab, -6)


func after_all() -> void:
	TestStage.close(_lab)


func _reset_both() -> Vector2:
	var spot := TestStage.floor_spot(_lab, -10)
	TestStage.reset_wizard(_lab.player, spot)
	TestStage.reset_wizard(_rival, spot + Vector2(110.0, 0.0))
	_rival.facing = -1.0
	TestStage.clear_transient(_lab)
	return spot


func test_stamina_deduction_refusal_and_blood_cost() -> void:
	var spot := _reset_both()
	var w := _lab.player
	w.infinite_time = 0.0
	w.stamina = 80.0
	var info := SpellSweep.info_for("Ignite", w, spot)
	_lab.casting.by("Ignite", "directional", w.center(), 0.0, info, w)
	var expected_cost: float = SpellData.spells["Ignite"].cost_at(info, 1)
	assert_almost_eq(w.stamina, 80.0 - expected_cost, 1.0)

	# Insufficient stamina refuses the cast.
	w.last_spell = ""
	w.stamina = 1.0
	_lab.casting.by("Ignite", "directional", w.center(), 0.0, info, w)
	assert_eq(w.last_spell, "")

	# Blood spell deducts max_stamina.
	_reset_both()
	w.infinite_time = 0.0
	var b_info := SpellSweep.info_for("Adrenaline", w, spot)
	_lab.casting.by("Adrenaline", "self", w.center(), 0.0, b_info, w)
	assert_lt(w.max_stamina, Wizard.MAX_STAMINA)


func test_ignite_damages_and_barrier_blocks_shot() -> void:
	var spot := _reset_both()
	var w := _lab.player
	var info := SpellSweep.info_for("Ignite", w, spot)
	_lab.casting.by("Ignite", "directional", w.center(), 0.0, info, w)
	await wait_physics_frames(18)
	assert_lt(_rival.max_stamina, Wizard.MAX_STAMINA)
	assert_gt(_rival.burning_time, 0.0)

	# Barrier blocks incoming Ignite shot.
	spot = _reset_both()
	_rival.shield_time = 5.0
	info = SpellSweep.info_for("Ignite", w, spot)
	_lab.casting.by("Ignite", "directional", w.center(), 0.0, info, w)
	await wait_physics_frames(18)
	assert_almost_eq(_rival.max_stamina, Wizard.MAX_STAMINA, 0.01)


func test_frostbolt_shadow_step_and_push_effects() -> void:
	var spot := _reset_both()
	var w := _lab.player
	var f_info := SpellSweep.info_for("Frostbolt", w, spot)
	_lab.casting.by("Frostbolt", "directional", w.center(), 0.0, f_info, w)
	await wait_physics_frames(18)
	assert_true(_rival.slow_time > 0.0 or _rival.max_stamina < Wizard.MAX_STAMINA)

	spot = _reset_both()
	var start_x := w.global_position.x
	var s_info := SpellSweep.info_for("Shadow Step", w, spot)
	_lab.casting.by("Shadow Step", "directional", w.center(), 0.0, s_info, w)
	await wait_physics_frames(4)
	assert_gt(w.global_position.x, start_x + 40.0)

	spot = _reset_both()
	var rival_start := _rival.global_position
	var p_info := SpellSweep.info_for("Push", w, spot)
	var p_origin := _rival.center() - Vector2(20.0, 0.0)
	_lab.casting.by("Push", "positional", p_origin, 0.0, p_info, w)
	await wait_physics_frames(6)
	assert_true(
		_rival.global_position.distance_to(rival_start) > 5.0
		or _rival.velocity.length() > 10.0
	)


func test_leech_splits_stamina_cost_to_tethered_rival() -> void:
	var spot := _reset_both()
	var w := _lab.player
	w.infinite_time = 0.0
	_rival.infinite_time = 0.0
	w.stamina = Wizard.MAX_STAMINA
	_rival.stamina = Wizard.MAX_STAMINA
	var l_info := SpellSweep.info_for("Leech", w, spot)
	_lab.casting.by("Leech", "directional", w.center(), 0.0, l_info, w)
	await wait_physics_frames(2)
	var i_info := SpellSweep.info_for("Ignite", w, spot)
	_lab.casting.by("Ignite", "directional", w.center(), 0.0, i_info, w)
	await wait_physics_frames(2)
	assert_lt(_rival.stamina, Wizard.MAX_STAMINA)


## The two ends of a tether pay a spell's price between them, at every level of Leech: no more and
## no less.
func test_leech_ends_pay_one_price_at_every_level() -> void:
	var w := _lab.player
	for copies: int in [1, 2, 4, 9]:
		var spot := _reset_both()
		w.ledger = Ledger.of(["Ignite"])
		for k in copies:
			w.ledger.learn("Leech")
		w.infinite_time = 0.0
		_rival.infinite_time = 0.0
		assert_eq(w.ledger.level("Leech"), copies)
		_lab.casting.by("Leech", "directional", w.center(), 0.0, SpellSweep.info_for("Leech", w, spot),
			w)
		assert_not_null(Leech.held_by(get_tree(), w))
		w.stamina = 100.0
		_rival.stamina = 100.0
		var info := SpellSweep.info_for("Ignite", w, spot)
		_lab.casting.by("Ignite", "directional", w.center(), 0.0, info, w)
		var price: float = SpellData.spells["Ignite"].cost_at(info, 1)
		var share := minf(1.0, Leech.SHARE + 0.1 * (copies - 1))
		assert_almost_eq(100.0 - w.stamina, price * (1.0 - share), 0.01, "the caster, %d" % copies)
		assert_almost_eq(100.0 - _rival.stamina, price * share, 0.01, "the other, %d" % copies)


func test_mending_second_chance_forms_and_chant_box() -> void:
	var spot := _reset_both()
	var w := _lab.player
	w.max_stamina = 100.0
	w.stamina = 100.0
	w.mending.say("mending", 1.0)
	assert_gt(w.max_stamina, 100.0)

	SecondChance.arm(w)
	w.take_damage(300)
	assert_false(w.dead)
	assert_gt(w.max_stamina, 0.0)

	# Wild Shape & Golem forms + intentional stone breath lock.
	w.bear.begin()
	assert_true(w.bear.on)
	w.bear.end()
	assert_false(w.bear.on)
	w.golem.begin()
	assert_true(w.golem.on)
	assert_true(w.lungs.holding())
	w.golem.end()
	assert_false(w.golem.on)

	# ChantBox typing via InputRecord (including backspace).
	TestStage.reset_wizard(w, spot)
	var r_open := InputRecord.new()
	r_open.enter = true
	w.chant_box.apply(r_open)
	assert_true(w.chant_box.open)
	var r_type := InputRecord.new()
	r_type.typed = "sana mex" + InputRecord.BACKSPACE
	w.chant_box.apply(r_type)
	assert_eq(w.chant_box.text, "sana me")
	var before_spoken := w.chant_box.spoken
	var r_send := InputRecord.new()
	r_send.enter = true
	w.chant_box.apply(r_send)
	assert_false(w.chant_box.open)
	assert_eq(w.chant_box.spoken, before_spoken + 1)
	assert_true(w.chant_box.took)


## The count on a Crimson Veil's bubble is kept by the machine that takes the blows, and the others
## are told of it (#197). `seen` stands for the same wizard on another machine: it is given what the
## synchronizer sends, and casts the veil when told to, which may be after the first blow.
func test_a_veils_count_goes_down_on_another_machine_too() -> void:
	_reset_both()
	var driven := _rival
	driven.grace = 0
	driven.veil = 0
	driven.veil_cool = 0.0
	WizardNet.share(driven)
	var sync: MultiplayerSynchronizer = driven.get_node("Sync")
	var seen: Wizard = WIZARD_SCENE.instantiate()
	seen.human = false
	_lab.add_child(seen)
	seen.set_multiplayer_authority(2)  # (driven elsewhere: a likeness)
	assert_true(seen.is_likeness())
	var tell := func() -> void:
		for property: NodePath in sync.replication_config.get_properties():
			var synced := property.get_concatenated_subnames()
			if synced == "veil":
				seen.veil = driven.veil
	_lab.spawn_spell("Crimson Veil", "self", driven.center(), 0.0, {}, driven)
	var blows := driven.veil
	assert_gt(blows, 1)
	driven.take_damage(10, false)
	tell.call()
	_lab.spawn_spell("Crimson Veil", "self", seen.center(), 0.0, {}, seen)
	assert_eq(seen.veil, blows - 1, "the cast, told late, does not count afresh")
	for left in range(blows - 2, -1, -1):
		driven.veil_cool = 0.0
		driven.take_damage(10, false)
		tell.call()
		assert_eq(seen.veil, left)
	seen.free()
	driven.veil_cool = 0.0
	sync.free()
