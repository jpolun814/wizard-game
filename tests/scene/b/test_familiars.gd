extends GutTest

const WORLD_SCENE := preload("res://scenes/world.tscn")

var _was_silent := MatchRecorder.silent  # (the tests here quiet it, and give it back)


func after_each() -> void:
	MatchRecorder.silent = _was_silent


func test_familiar_fades_and_ignores_circle_area_spell() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var w := lab.player
	TestStage.reset_wizard(w, TestStage.floor_spot(lab, -10))
	w.ledger = Ledger.of(["Ignite"])
	w.ledger.set_familiar("Fire")
	Familiar.keep(w)
	await wait_physics_frames(3)

	assert_true(w.has_meta(&"familiar"))
	var fam := w.get_meta(&"familiar") as Familiar
	assert_not_null(fam)
	assert_eq(fam.collision_layer, 0)
	assert_false(fam.is_in_group("wizards"))
	assert_false(SpellTargets.affects(fam))

	# A circle-area spell right on the familiar does not touch or remove it.
	SpellTargets.hurt_within(lab.get_tree(), fam.global_position, 120.0, 50, "Fire")
	await wait_physics_frames(2)
	assert_true(is_instance_valid(fam))
	assert_false(fam.is_queued_for_deletion())

	# Fading the wizard fades its familiar and turns off its light.
	w.fade_time = 2.0
	await wait_physics_frames(2)
	var sprite := fam.get("_sprite") as AnimatedSprite2D
	var light := fam.get("_light") as PointLight2D
	assert_almost_eq(sprite.modulate.a, Wizard.FADE_ALPHA, 0.01)
	assert_not_null(light)
	assert_false(light.enabled)
	assert_false(fam.is_in_group("lights"), "an Eclipse cuts no hole round it")
	GlowAura.give(w)  # nor round the glow of a Glowcap
	await wait_physics_frames(2)
	var aura: Array = w.get_children().filter(func(n: Node) -> bool: return n is GlowAura)
	assert_false(aura[0].is_in_group("lights"), "the glow of a faded wizard")
	w.fade_time = 0.0
	await wait_physics_frames(2)
	assert_almost_eq(sprite.modulate.a, 1.0, 0.01)
	assert_true(light.enabled)
	assert_true(fam.is_in_group("lights"))
	assert_true(aura[0].is_in_group("lights"))

	TestStage.close(lab)


## What a node has drawn stays on the screen until it draws again.
func test_a_hidden_familiar_takes_its_sparks_off_the_screen() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var w := lab.player
	TestStage.reset_wizard(w, TestStage.floor_spot(lab, -10))
	w.ledger = Ledger.of([])
	w.ledger.set_familiar("Water")
	Familiar.keep(w)
	await wait_physics_frames(3)
	var fam := w.get_meta(&"familiar") as Familiar
	var drawn := [0]
	fam.draw.connect(func() -> void: drawn[0] += 1)
	w.remove_from_group("player")  # as another person's screen has it: faded is unseen
	w.fade_time = 2.0
	await wait_physics_frames(4)
	await wait_process_frames(2)
	assert_false((fam.get("_sprite") as AnimatedSprite2D).visible)
	var after_hiding: int = drawn[0]
	assert_gt(after_hiding, 0, "drawn once more, with nothing")
	await wait_physics_frames(4)
	await wait_process_frames(2)
	assert_eq(drawn[0], after_hiding, "and then left alone")
	w.add_to_group("player")
	TestStage.close(lab)


func test_walker_familiar_waits_at_gap() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var spot := TestStage.floor_spot(lab, -10)
	var start := spot + Vector2(-400.0, -400.0)
	var w := lab.player
	TestStage.reset_wizard(w, start)
	w.ledger = Ledger.of([])
	w.ledger.set_familiar("Earth")

	# Two elevated platforms separated by a 96 px gap (narrower than TELEPORT_FAR).
	var left_plat := StaticBody2D.new()
	left_plat.collision_layer = 1
	var left_shape := CollisionShape2D.new()
	var left_rect := RectangleShape2D.new()
	left_rect.size = Vector2(120.0, 32.0)
	left_shape.shape = left_rect
	left_plat.add_child(left_shape)
	left_plat.global_position = start + Vector2(0.0, 16.0)
	lab.add_child(left_plat)

	var right_plat := StaticBody2D.new()
	right_plat.collision_layer = 1
	var right_shape := CollisionShape2D.new()
	var right_rect := RectangleShape2D.new()
	right_rect.size = Vector2(120.0, 32.0)
	right_shape.shape = right_rect
	right_plat.add_child(right_shape)
	right_plat.global_position = start + Vector2(216.0, 16.0)
	lab.add_child(right_plat)

	Familiar.keep(w)
	await wait_physics_frames(4)
	var fam := w.get_meta(&"familiar") as Familiar
	assert_not_null(fam)
	fam.global_position = start + Vector2(0.0, -1.0)
	# Place wizard on the right platform, facing right so goal is still across the gap.
	w.global_position = start + Vector2(236.0, -1.0)
	w.facing = 1
	var gap_left_edge := start.x + 60.0
	await wait_physics_frames(45)
	assert_lt(fam.global_position.x, gap_left_edge + 12.0, "walker should stop at gap edge")
	assert_lt(fam.global_position.y, start.y + 40.0, "walker should not walk off into the gap")

	left_plat.queue_free()
	right_plat.queue_free()
	TestStage.close(lab)


func test_world_bells_swap_drop_and_carry() -> void:
	MatchRecorder.silent = true
	var host := MatchHost.new()
	add_child(host)
	var state := host.state
	state.arrive_by_portal = false
	state.random_start = false
	state.width_scale = 1.0
	state.first_biome = "graveyard"
	state.next_seed = 77
	host.go(WORLD_SCENE.resource_path)
	var w1 := await _wait_world(host)
	assert_not_null(w1)
	await wait_physics_frames(4)

	# Every school has a bell in the world, and none lies within 3 tiles of a page.
	var bells: Array[FamiliarBell] = []
	var pages: Array[PagePickup] = []
	var schools := {}
	for node: Node in get_tree().get_nodes_in_group("bells"):
		if node is FamiliarBell:
			var b := node as FamiliarBell
			bells.append(b)
			schools[b.school] = true
	for node: Node in get_tree().get_nodes_in_group("pages"):
		if node is PagePickup and not node is FamiliarBell:
			pages.append(node as PagePickup)
	for school: String in SpellData.SCHOOL_BUTTONS:
		assert_true(schools.has(school), "world missing familiar bell for %s" % school)
	assert_gt(bells.size(), 0, "expected bells in world")
	var min_gap := 3.0 * ArenaGen.TILE
	for b: FamiliarBell in bells:
		for p: PagePickup in pages:
			assert_gte(
				b.global_position.distance_to(p.global_position),
				min_gap - 1.0,
				"%s bell too close to page %s" % [b.school, p.name]
			)
	if bells.size() < 2:
		host.queue_free()
		return

	# Swapping in a world leaves <name>_old behind.
	w1.player.ledger.set_familiar("Fire")
	var swap_bell := bells[0]
	var swap_school := swap_bell.school
	if swap_school == "Fire":
		swap_bell = bells[1]
		swap_school = swap_bell.school
	var swap_name := String(swap_bell.name)
	var swap_at := swap_bell.global_position
	w1.call("_bonded", "test_swap_1", swap_name, String(w1.player.name), swap_school, swap_at)
	assert_eq(w1.player.ledger.familiar, swap_school)
	var old_bell := w1.get_node_or_null(NodePath(swap_name + "_old")) as FamiliarBell
	assert_not_null(old_bell, "swap in a world must leave <name>_old bell")
	assert_eq(old_bell.school, "Fire")

	# Dying lays a bell apart from the book and clears the familiar.
	var rival: Wizard = null
	for r: Wizard in w1.rivals:
		if is_instance_valid(r) and not r.dead:
			rival = r
			break
	assert_not_null(rival)
	rival.ledger = Ledger.of(["Ignite"])
	rival.ledger.set_familiar("Blood")
	w1.pages.drop(rival)
	await wait_physics_frames(2)
	assert_eq(rival.ledger.familiar, "")
	var spoils := w1.get_node_or_null(NodePath("Spoils" + String(rival.name))) as PagePickup
	var fallen := w1.get_node_or_null(
		NodePath("Bell" + String(rival.name) + "_fallen")
	) as FamiliarBell
	assert_not_null(fallen, "death must lay a fallen familiar bell")
	assert_eq(fallen.school, "Blood")
	if spoils != null:
		assert_gt(fallen.global_position.distance_to(spoils.global_position), ArenaGen.TILE)

	# Late joiner receives _bonds_gone replay: wizard bonds and bell is consumed.
	var replay_bell := FamiliarBell.new()
	replay_bell.name = "BellReplayTest"
	replay_bell.school = "Air"
	replay_bell.global_position = w1.player.global_position
	w1.add_child(replay_bell)
	w1.player.ledger.set_familiar("")
	w1.call("_bonds_gone", [{
		"id": "late_bond_1",
		"bell": "BellReplayTest",
		"wizard": String(w1.player.name),
		"school": "Air",
		"at": replay_bell.global_position,
	}])
	await wait_physics_frames(2)
	assert_eq(w1.player.ledger.familiar, "Air")
	assert_true(not is_instance_valid(replay_bell) or replay_bell.is_queued_for_deletion())

	# A world-1 bond carries into world 2.
	w1.ledgers[w1.my_seat()] = w1.player.ledger
	var vitals: Array[Dictionary] = []
	for seat: Wizard in w1.seats:
		if is_instance_valid(seat):
			vitals.append({"alive": not seat.dead, "max": seat.max_stamina, "stamina": seat.stamina})
		else:
			vitals.append({"alive": false, "max": 0.0, "stamina": 0.0})
	state.next_seed = state.advance(w1.ledgers, vitals, Incantation.seed_count())
	host.go(WORLD_SCENE.resource_path)
	var w2 := await _wait_world(host, w1)
	assert_not_null(w2)
	await wait_physics_frames(4)
	assert_eq(w2.player.ledger.familiar, "Air")

	host.queue_free()
	await wait_physics_frames(2)


func _wait_world(host: MatchHost, previous: Node = null) -> World:
	for _i in 300:
		if (
			is_instance_valid(host.current)
			and host.current != previous
			and host.current is World
		):
			return host.current as World
		await wait_physics_frames(1)
	return null


func test_familiar_of_a_wizard_another_machine_drives_teleports() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var spot := TestStage.floor_spot(lab, -10)
	var w: Wizard = load("res://scenes/wizard.tscn").instantiate()
	w.peer = 2
	w.position = spot
	w.ledger = Ledger.of([])
	w.ledger.set_familiar("Earth")
	lab.add_child(w)
	assert_true(w.is_likeness())
	Familiar.keep(w)
	await wait_physics_frames(3)
	var fam := w.get_meta(&"familiar") as Familiar
	# in the air it waits, on the ground it comes
	w.marks = 0
	fam.global_position = spot + Vector2(600.0, -4.0)
	await wait_physics_frames(3)
	assert_gt(fam.global_position.x, spot.x + 400.0)
	w.marks = Wizard.GROUNDED
	await wait_physics_frames(2)
	assert_lt(fam.global_position.distance_to(spot), 80.0)
	TestStage.close(lab)


## The swirl of a familiar put down behind its wizard would show where a faded one stands.
func test_the_familiar_of_an_unseen_wizard_comes_without_a_swirl() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var w := lab.player
	var spot := TestStage.floor_spot(lab, -10)
	TestStage.reset_wizard(w, spot)
	w.ledger = Ledger.of([])
	w.ledger.set_familiar("Earth")
	Familiar.keep(w)
	w.remove_from_group("player")  # as another person's screen has it: faded is unseen
	await wait_physics_frames(3)
	var fam := w.get_meta(&"familiar") as Familiar
	var sparks := [0]
	lab.child_entered_tree.connect(func(node: Node) -> void:
		if node is Sprite2D or node is CPUParticles2D:
			sparks[0] += 1)
	for faded: bool in [true, false]:
		w.fade_time = 5.0 if faded else 0.0
		sparks[0] = 0
		fam.global_position = spot + Vector2(600.0, -4.0)
		await wait_physics_frames(3)
		assert_lt(fam.global_position.distance_to(spot), 80.0, "it has come")
		assert_eq(sparks[0] == 0, faded, "a swirl only where the wizard is seen")
	w.add_to_group("player")
	TestStage.close(lab)
