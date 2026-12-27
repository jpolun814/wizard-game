extends CreatureStage

## What a wizard's body can do and what a blow does to it, in each state it can be in: frozen, a
## bear, a golem, dead, just brought back.

const FormPictures := preload("res://tests/form_pictures.gd")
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
	rival.grace = 0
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


## A bear and a golem are lower than a wizard, whose depth hid a bear whole.
func test_every_shape_stuck_in_the_ground_shows_over_it() -> void:
	for shape in ["bear", "golem"]:
		for change_first in [true, false]:
			var wizard := _wizard(Vector2.ZERO)
			if not change_first:
				WizardMotion.stick_in_ground(wizard, 5.0)
			var body: RefCounted = wizard.get(shape)
			body.call("follow", true)
			if change_first:
				WizardMotion.stick_in_ground(wizard, 5.0)
			var drawn := FormPictures.drawn(shape, "idle")
			var cut: float = wizard.body_material.get_shader_parameter("cut")
			var down := wizard.sprite.position.y
			assert_almost_eq(cut + down, 0.0, 0.1, "the %s is cut off at the ground" % shape)
			assert_lt(drawn.position.y + down, -20.0, "the %s shows over it" % shape)
			wizard.free()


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


func test_recovery_gives_back_only_what_the_wizard_lost() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.max_stamina = 100.0
	wizard.bear.begin()
	wizard.take_damage(40)
	assert_false(wizard.bear.on)
	assert_eq(wizard.max_stamina, 100.0)
	assert_eq(wizard.mending.recent_loss(), 0.0, "the bear took the blow")
	wizard.bear.begin()
	WizardBody.lose_max(wizard, 5.0)
	assert_false(wizard.bear.on)
	assert_eq(wizard.mending.recent_loss(), 0.0, "the bear drowned")
	wizard.take_damage(30, false)
	WizardBody.lose_max(wizard, 5.0)
	assert_eq(wizard.mending.recent_loss(), 35.0)
	assert_eq(wizard.mending.recent_blows(), 30.0, "a breath run out is no blow")
	SecondChance.arm(wizard)
	wizard.take_damage(9999, false)
	assert_eq(wizard.mending.recent_loss(), minf(100.0, Mending.RECOVERY_MOST), "all it had")
	wizard.free()


func test_nothing_lands_just_after_a_second_chance() -> void:
	var wizard := _wizard(Vector2.ZERO)
	SecondChance.arm(wizard)
	wizard.take_damage(9999)
	assert_false(wizard.dead)
	var back := wizard.max_stamina
	var source := RefCounted.new()
	wizard.take_damage(20, true, false, source)
	assert_eq(wizard.max_stamina, back, "a blow that names its source")
	wizard.take_damage(20, false)
	assert_eq(wizard.max_stamina, back, "one that waits for no pause (a burn, a punch)")
	wizard.veil = 1
	wizard.take_damage(20, true, false, source)
	assert_eq(wizard.veil, 1, "a veil is not spent on it")
	wizard.veil = 0
	_step(wizard, SecondChance.GRACE + 0.05)
	wizard.take_damage(20, true, false, source)
	assert_eq(wizard.max_stamina, back - 20.0, "and then they do")
	wizard.free()


func test_burn_is_its_lighters_doing() -> void:
	var lighter := _wizard(Vector2(-300.0, 0.0))
	var rival := _wizard(Vector2.ZERO)
	var stats := MatchStats.of(rival)
	stats.begin(lighter, _lab.state)
	var mob := _mob("basic", Vector2(200.0, 0.0))
	await wait_physics_frames(60)
	# (the shot that lights them is gone before the first bite)
	var shot := Fireball.new()
	shot.caster = lighter
	lighter.mending.begin("stitch")
	lighter.max_stamina = 100.0
	Substances.ignite(rival, 5.0, shot)
	Substances.ignite(mob, 5.0, shot)
	shot.free()
	_step(rival, 0.05)
	assert_eq(stats.dealt, float(Substances.BURN_DAMAGE), "a bite of a wizard")
	assert_true(stats.last_striker_is_cleared())
	assert_gt(lighter.max_stamina, 100.0, "a Stitch pays for it, as for any other harm over time")
	await wait_physics_frames(35)
	assert_gt(stats.dealt, float(Substances.BURN_DAMAGE), "and of a creature")
	# a curse on the burning one, by the one who lit them
	var hex := Hex.new()
	hex.target = rival
	hex.caster = lighter
	_lab.add_child(hex)
	var before := rival.max_stamina
	_step(rival, Substances.BURN_GAP)
	assert_eq(before - rival.max_stamina, float(roundi(Substances.BURN_DAMAGE * Hex.BONUS)))
	rival.max_stamina = 1.0
	_step(rival, Substances.BURN_GAP + 0.05)
	assert_true(rival.dead)
	assert_eq(stats.kills, 1)
	# one nobody lit is nobody's
	var other := _wizard(Vector2(100.0, 0.0))
	var dealt := stats.dealt
	mob.burning_time = 0.0
	Substances.ignite(other, 5.0)
	_step(other, 0.6)
	assert_lt(other.max_stamina, Wizard.MAX_STAMINA)
	assert_eq(stats.dealt, dealt)
	hex.free()
	for wizard: Wizard in [lighter, rival, other]:
		wizard.free()
	stats.begin(_lab.player, _lab.state)


func test_wizard_another_machine_drives_keeps_its_lift_on_a_wave() -> void:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.peer = 2
	wizard.position = _spot
	_lab.add_child(wizard)
	WizardMotion.ride_lift(wizard, 19.0)
	# two frames drawn with no physics tick between them, as above 60 a second
	for k in 2:
		wizard.call(&"_process", 0.004)
		assert_eq(wizard.sprite.position.y, -19.0)
	# a wave taken away sets its rider down
	var wave := TideSurf.new()
	wave.caster = wizard
	_lab.add_child(wave)
	wave.free()
	assert_eq(wizard.sprite.position.y, 0.0)
	for stuck: bool in [true, false]:
		wizard.marks = Wizard.STUCK if stuck else 0
		wizard.call(&"_process", 0.004)
		assert_eq(wizard.sprite.position.y, 57.0 if stuck else 0.0, "sunk by a stomp: %s" % stuck)
	wizard.free()


func test_golem_the_server_drives_ends_when_the_server_says() -> void:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.peer = 2
	wizard.position = _spot
	_lab.add_child(wizard)
	wizard.set_physics_process(false)
	wizard.golem.follow(true)
	_step(wizard, 1.0)
	assert_true(wizard.golem.on)
	wizard.golem.follow(false)
	assert_false(wizard.golem.on)
	wizard.free()


func test_death_is_decided_by_the_machine_that_drives_the_wizard() -> void:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.peer = 2
	wizard.position = _spot
	_lab.add_child(wizard)
	WizardBody.drown(wizard, Wizard.MAX_STAMINA + 1.0)
	assert_false(wizard.dead)
	assert_true(wizard.movement_enabled)
	wizard.free()


func test_wizard_is_drawn_only_when_nothing_hides_it() -> void:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.peer = 2
	wizard.position = _spot
	_lab.add_child(wizard)
	WizardNet.share(wizard)
	var told := PackedStringArray([String(wizard.name)])
	var nobody := PackedStringArray()
	# a faded rival that is told of again (this person's Hex star is on it) is still not drawn
	Interest.apply(_lab, nobody, nobody)
	assert_false(wizard.visible)
	wizard.marks = Wizard.FADED
	WizardShow.animate(wizard, 0.016)
	Interest.apply(_lab, told, nobody)
	assert_false(wizard.visible, "faded")
	wizard.marks = 0
	WizardShow.animate(wizard, 0.016)
	assert_true(wizard.visible)
	# one beaten in an earlier world stays unseen, whatever else changes
	WizardBody.stay_fallen(wizard)
	wizard.marks = Wizard.FADED
	WizardShow.animate(wizard, 0.016)
	wizard.marks = 0
	WizardShow.animate(wizard, 0.016)
	assert_false(wizard.visible, "beaten")
	wizard.free()


## The word of the machine that drives it may be about a shape it no longer has, or not yet.
func test_a_likeness_draws_whatever_animation_it_is_told_in_every_shape() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.set_multiplayer_authority(2)
	var names: Array = (PartFrames.manifest()["animations"] as Dictionary).keys()
	names.append_array(GolemForm.ANIMATIONS.keys())
	for shape: String in ["bear", "golem", "parts"]:
		wizard.bear.follow(shape == "bear")
		wizard.golem.follow(shape == "golem")
		for name: String in names:
			wizard.shown_anim = name
			WizardShow.animate(wizard, 0.016)
			var had: bool = wizard.sprite.sprite_frames.has_animation(name)
			assert_eq(String(wizard.sprite.animation), name if had else "idle",
				"a %s told of %s" % [shape, name])
			assert_eq(String(wizard.shown_anim), name)
	wizard.free()


func test_fallen_person_stays_on_the_dedicated_server() -> void:
	Net.server_drives = true
	var person: Wizard = WIZARD_SCENE.instantiate()
	person.peer = 2
	person.position = _spot
	_lab.add_child(person)
	Net.server_drives = false
	assert_false(person.is_likeness())
	person.take_damage(100000)
	assert_true(person.dead)
	await wait_physics_frames(1)
	assert_eq(person.collision_layer, 0, "shots pass through the fallen")
	person.sprite.animation = &"death"
	person.sprite.animation_finished.emit()
	await wait_seconds(1.0)
	assert_true(is_instance_valid(person), "their view of the match is sent through it")
	if is_instance_valid(person):
		assert_almost_eq(person.modulate.a, 0.0, 0.01)
		person.free()


func test_thorns_count_the_steps_of_a_wizard_another_machine_drives() -> void:
	var walker: Wizard = WIZARD_SCENE.instantiate()
	walker.peer = 2
	walker.position = _spot
	_lab.add_child(walker)
	walker.net_velocity = Vector2(100.0, 0.0)
	var thorns := Bramble.new()
	thorns.set_meta("caster", _lab.player)
	thorns.planted_ground = PackedVector2Array([_spot + Vector2(-60.0, 0.0), _spot,
		_spot + Vector2(60.0, 0.0)])
	_lab.add_child(thorns)
	walker.marks = 0
	await wait_physics_frames(30)
	assert_false(walker.has_meta(&"thorn_step"), "one in the air over them is not pricked")
	walker.marks = Wizard.GROUNDED
	await wait_physics_frames(30)
	assert_true(walker.has_meta(&"thorn_step"))
	thorns.free()
	walker.free()


## A lost wager is not a blow: no veil, shield, obsidian or second chance's grace takes it.
func test_nothing_swallows_a_lost_gamble() -> void:
	var protections := {
		"veil": func(w: Wizard) -> void: w.veil = 1,
		"shield": func(w: Wizard) -> void: w.shield_time = 30.0,
		"obsidian": func(w: Wizard) -> void: w.obsidian_time = 30.0,
		"adrenaline": func(w: Wizard) -> void: w.adrenaline_time = 30.0,
		"just saved": func(w: Wizard) -> void: WizardBody.give_grace(w, 30.0),
	}
	for name: String in protections:
		var wizard := _wizard(Vector2.ZERO)
		protections[name].call(wizard)
		_lose_a_gamble(wizard)
		assert_eq(wizard.max_stamina, Wizard.MAX_STAMINA - Mending.GAMBLE_STAKE, name)
		assert_eq(wizard.mending.recent_loss(), Mending.GAMBLE_STAKE, name)
		assert_gt(wizard.flash, 0.0, "%s: it shows" % name)
		if name == "veil":
			assert_eq(wizard.veil, 1, "the veil is kept for a blow")
		wizard.free()
	var doomed := _wizard(Vector2.ZERO)
	doomed.max_stamina = 20.0
	SecondChance.arm(doomed)
	_lose_a_gamble(doomed)
	assert_false(doomed.dead, "a second chance answers it")
	assert_false(doomed.mending.is_armed())
	doomed.max_stamina = 20.0
	_lose_a_gamble(doomed)
	assert_true(doomed.dead, "and it can kill, just after one too")
	doomed.free()


## Gambles until one is lost (or sixty are won or swallowed), each from the same most stamina.
func _lose_a_gamble(wizard: Wizard) -> void:
	var most := wizard.max_stamina
	var losses: Array = wizard.mending.get("_losses")
	var before := losses.size()
	for _i in 60:
		wizard.max_stamina = most
		wizard.mending.say("gamble")
		if losses.size() > before or wizard.dead:
			return
