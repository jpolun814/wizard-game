extends CreatureStage

## What a wizard's body can do and what a blow does to it, in each state it can be in: frozen, a
## bear, a golem, dead, just brought back.

const TICK := 1.0 / 60.0


func _step(wizard: Wizard, seconds: float, record := InputRecord.new()) -> void:
	for k in roundi(seconds / TICK):
		WizardStep.tick(wizard, record.duplicate(), TICK)
		wizard.status.advance(TICK)


func test_wizard_shattered_out_of_the_ice_can_walk() -> void:
	var wizard := _wizard(Vector2.ZERO)
	var walk := InputRecord.new()
	walk.walk = 1.0
	_step(wizard, 0.2)
	wizard.freeze(4.0)
	var stood_at := wizard.global_position.x
	_step(wizard, 0.2, walk)
	assert_almost_eq(wizard.global_position.x, stood_at, 0.1, "held in the ice")
	SpellTargets.hurt(wizard, 5, "Earth")
	assert_false(wizard.is_frozen())
	_step(wizard, 0.2, walk)
	assert_gt(wizard.global_position.x, stood_at + 10.0, "free at once")
	# what else holds it still does
	wizard.apply_debuff("root", 4.0)
	wizard.freeze(1.0)
	SpellTargets.hurt(wizard, 5, "Earth")
	assert_gt(wizard.root_time, 3.0, "a longer hold outlasts the ice")
	wizard.free()


func test_stomp_throws_a_frozen_wizard() -> void:
	var wizard := _wizard(Vector2(80.0, 0.0))
	var giant := _mob("giant")
	wizard.freeze(3.0)
	Blows.land(wizard, 1, giant, "", Vector2(600.0, -100.0), 2.0)
	assert_eq(wizard.stuck_time, 0.0, "one held fast is thrown")
	assert_gt(wizard.shove.x, 500.0)
	wizard.free()


func test_frozen_bear_and_golem_do_not_swing() -> void:
	var rival := _wizard(Vector2(50.0, 0.0))
	var click := InputRecord.new()
	click.buttons = SpellData.LEFT
	var bear := _wizard(Vector2.ZERO)
	bear.bear.begin()
	bear.freeze(3.0)
	_step(bear, 0.5, click)
	assert_eq(rival.max_stamina, Wizard.MAX_STAMINA, "a bear in the ice")
	bear.free()
	rival.max_stamina = Wizard.MAX_STAMINA
	rival.grace = 0.0
	var golem := _wizard(Vector2.ZERO)
	golem.golem.begin()
	_step(golem, GolemForm.RISE_TIME + GolemForm.STAND_TIME + 0.1)
	golem.freeze(3.0)
	for button: int in [SpellData.LEFT, SpellData.RIGHT]:
		click.buttons = button
		_step(golem, 0.8, click)
	assert_eq(rival.max_stamina, Wizard.MAX_STAMINA, "a golem in the ice")
	golem.free()
	rival.free()


func test_wizard_that_cannot_act_reads_no_page() -> void:
	var reader := _lab.player
	_put_player(Vector2.ZERO)
	reader.ledger = Ledger.of(["Ignite"])
	var page := PagePickup.new()
	page.page = "Frostbolt"
	page.position = _spot
	_lab.add_child(page)
	await wait_physics_frames(1)
	assert_not_null(PagePickup.under(get_tree(), reader))
	reader.freeze(3.0)
	WizardHand.read_underfoot(reader)
	assert_false(reader.ledger.knows_spell("Frostbolt"), "frozen")
	reader.thaw()
	reader.faint()
	WizardHand.read_underfoot(reader)
	assert_false(reader.ledger.knows_spell("Frostbolt"), "unconscious")
	reader.fainted = false
	WizardHand.read_underfoot(reader)
	assert_true(reader.ledger.knows_spell("Frostbolt"), "up again")


func test_swing_of_a_wizard_who_dies_does_not_land() -> void:
	var rival := _wizard(Vector2(50.0, 0.0))
	for swing: StringName in [&"slam", &"smash"]:
		var golem := _wizard(Vector2.ZERO)
		golem.golem.begin()
		_step(golem, GolemForm.RISE_TIME + GolemForm.STAND_TIME + 0.1)
		golem.golem.call(swing)
		golem.take_damage(9999)
		assert_true(golem.dead)
		# (past the end of the stone too: it stays on the fallen)
		_step(golem, golem.golem.duration + 1.0)
		assert_eq(rival.max_stamina, Wizard.MAX_STAMINA, swing)
		assert_true(golem.golem.shown, "the stone lies as it fell")
		golem.free()
	var puncher := _wizard(Vector2(20.0, 0.0))
	assert_true(puncher.punch.swing())
	puncher.take_damage(9999)
	_step(puncher, 0.2)
	assert_eq(rival.max_stamina, Wizard.MAX_STAMINA, "a punch")
	puncher.free()
	rival.free()


func test_golem_strikes_and_throws_a_wizard_and_a_creature() -> void:
	var golem := _wizard(Vector2.ZERO)
	var rival := _wizard(Vector2(50.0, 0.0))
	var mob := _mob("basic", Vector2(60.0, 0.0))
	mob.apply_root(100.0)
	_step(rival, 0.2)
	await wait_physics_frames(50)
	golem.golem.begin()
	_step(golem, GolemForm.RISE_TIME + GolemForm.STAND_TIME + 0.1)
	var had := mob.hp
	golem.golem.slam()
	_step(golem, GolemForm.SLAM_DELAY + 0.05)
	assert_eq(rival.max_stamina, Wizard.MAX_STAMINA - GolemForm.SLAM_DAMAGE)
	assert_eq(rival.shove.x, GolemForm.SLAM_PUSH)
	assert_lt(mob.hp, had)
	assert_gt(absf(mob.velocity.y), 100.0, "a creature is thrown up too")
	golem.free()
	rival.free()


func test_quake_reaches_a_creature_another_machine_drives_if_it_stands() -> void:
	var golem := _wizard(Vector2.ZERO)
	var shown := _mob("basic", Vector2(60.0, 0.0), {"puppet": true})
	await wait_physics_frames(3)
	assert_false(shown.is_on_floor(), "no physics moves it here")
	assert_true(golem.golem.call(&"_stands", shown))
	shown.global_position.y -= 40.0
	assert_false(golem.golem.call(&"_stands", shown), "in the air")
	golem.free()
