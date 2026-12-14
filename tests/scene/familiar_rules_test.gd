extends GdUnitTestSuite
## Layer: scene. The rules a familiar keeps once it is out (33_familiars.md): a faded wizard's familiar fades and its
## light goes out; nothing a spell does can hit it; a walker stops at a drop and does not walk off it. The familiar
## is built as the game builds it (Familiar.new, with no collision shape of its own), so a missing body shows here.


func test_a_faded_wizards_familiar_fades_and_its_light_goes_out() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := host.current as World
	var wizard: Wizard = world.player
	wizard.ledger = Ledger.new()
	wizard.ledger.set_familiar("Fire")
	Familiar.keep(wizard)  # the body the arena makes from the ledger, every frame
	await SuiteRoom.frames(self, 2)
	var familiar := wizard.get_meta(&"familiar") as Familiar
	assert_object(familiar).override_failure_message("the bonded wizard has no familiar body").is_not_null()
	var sprite := _child_of_type(familiar, AnimatedSprite2D) as AnimatedSprite2D
	var light := _child_of_type(familiar, PointLight2D) as PointLight2D
	assert_float(sprite.modulate.a).override_failure_message("an unfaded familiar is not fully drawn").is_equal(1.0)
	assert_bool(light.enabled).override_failure_message("an unfaded Fire familiar's light is off").is_true()
	WizardStatus.fade_from_sight(wizard, 5.0)  # what Sneak does
	await SuiteRoom.frames(self, 2)
	assert_float(sprite.modulate.a) \
		.override_failure_message("the faded wizard's familiar has alpha %.2f, not the fade %.2f" % [sprite.modulate.a, Wizard.FADE_ALPHA]) \
		.is_equal_approx(Wizard.FADE_ALPHA, 0.001)
	assert_bool(light.enabled).override_failure_message("the faded wizard's familiar still lights the room").is_false()


## A familiar that goes (freed from outside, as the arena's teardown does) must not stay on its wizard as a
## reference: the next keep makes a new one. Before the fix, keep cast the freed body and stopped there.
func test_a_familiar_that_is_freed_is_replaced_by_the_next_keep() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := host.current as World
	var wizard: Wizard = world.player
	wizard.ledger = Ledger.new()
	wizard.ledger.set_familiar("Fire")
	Familiar.keep(wizard)
	await SuiteRoom.frames(self, 2)
	var first := wizard.get_meta(&"familiar") as Familiar
	first.queue_free()
	await SuiteRoom.frames(self, 2)
	Familiar.keep(wizard)
	await SuiteRoom.frames(self, 2)
	var again: Variant = wizard.get_meta(&"familiar") if wizard.has_meta(&"familiar") else null
	assert_bool(is_instance_valid(again)) \
		.override_failure_message("after the familiar was freed, the next keep made no new familiar").is_true()
	assert_bool(again == first) \
		.override_failure_message("the wizard still holds the freed familiar").is_false()


## A dead wizard's familiar goes on its own (it leaves when its leader is dead), and the wizard must not keep it.
func test_a_dead_wizards_familiar_leaves_no_reference_on_the_wizard() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := host.current as World
	var wizard: Wizard = world.player
	wizard.ledger = Ledger.new()
	wizard.ledger.set_familiar("Fire")
	Familiar.keep(wizard)
	await SuiteRoom.frames(self, 2)
	wizard.dead = true
	await SuiteRoom.frames(self, 3)
	Familiar.keep(wizard)  # a dead wizard keeps no familiar
	await SuiteRoom.frames(self, 2)
	assert_bool(wizard.has_meta(&"familiar")) \
		.override_failure_message("a dead wizard still holds a familiar reference").is_false()


func test_no_spell_can_hit_a_familiar() -> void:
	var familiar := _familiar_for(_wizard_node(), "Water")
	# the groups a spell searches for what it can hurt, and the body it can touch
	for group in ["danger", "wizards", "mobs", "shots", "fires", "rocks"]:
		assert_bool(familiar.is_in_group(group)) \
			.override_failure_message("a familiar is in the group '%s', which a spell can hit" % group).is_false()
	assert_int(familiar.collision_layer) \
		.override_failure_message("a familiar is on collision layer %d: a spell's shape can hit it" % familiar.collision_layer) \
		.is_equal(0)
	var as_node: Node = familiar
	assert_bool(as_node is Wizard).override_failure_message("a familiar is a Wizard").is_false()


func test_a_walker_stops_at_a_drop_and_does_not_walk_off_it() -> void:
	var root := Node2D.new()
	add_child(root)
	# ground to the left of a gap (x 60 to 160), its top at y 0 (a StaticBody2D on layer 1 is the floor)
	_ground(root, Vector2(-100.0, 0.0), Vector2(160.0, 16.0))
	_ground(root, Vector2(160.0, 0.0), Vector2(200.0, 16.0))
	var leader := Node2D.new()
	leader.position = Vector2(250.0, -20.0)
	root.add_child(leader)
	var walker := Familiar.new()
	walker.school = "Fire"  # a walker, not a floater
	walker.wizard = leader  # a plain node: it faces right, so the walker waits at x 210, past the gap
	walker.position = Vector2(-50.0, -20.0)
	root.add_child(walker)
	# (it may land from its start first: the fall is measured once it has had time to settle)
	for tick in 30:
		await get_tree().physics_frame
	var start_y := walker.global_position.y
	for tick in 270:
		await get_tree().physics_frame
	var fell := walker.global_position.y - start_y
	assert_float(fell) \
		.override_failure_message("the walker fell %.0f px from its ground (it should stand on the floor, not drop)" % fell) \
		.is_less(4.0)
	assert_float(walker.global_position.x) \
		.override_failure_message("the walker went past the gap's edge at x 60, to x %.0f" % walker.global_position.x) \
		.is_less(60.0)
	root.queue_free()


## A wizard stand-in: a plain node at the place a wizard is, facing right (a familiar of a plain node is a decoy's).
func _wizard_node() -> Node2D:
	var wizard := Node2D.new()
	wizard.position = Vector2(0.0, -20.0)
	add_child(wizard)
	return wizard


func _familiar_for(wizard: Node2D, school: String) -> Familiar:
	var familiar := Familiar.new()
	familiar.school = school
	familiar.wizard = wizard
	familiar.floats = Familiar.FLOATS.has(school)
	familiar.position = wizard.position
	add_child(familiar)
	return familiar


func _ground(root: Node2D, at: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = at + size * 0.5
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = size
	body.add_child(shape)
	root.add_child(body)


func _child_of_type(node: Node, type: Variant) -> Node:
	for child: Node in node.get_children():
		if is_instance_of(child, type):
			return child
	return null


func test_a_circle_push_moves_only_what_spells_can_move_and_never_a_familiar() -> void:
	# the push circle moves what SpellTargets.all gives it, and the snails, rocks and shots (push_zone.gd)
	var familiar := _familiar_for(_wizard_node(), "Air")
	assert_bool(SpellTargets.all(get_tree()).has(familiar)) \
		.override_failure_message("a circle push would move a familiar: it is in SpellTargets.all").is_false()
	for group in ["snails", "rocks", "shots"]:
		assert_bool(familiar.is_in_group(group)) \
			.override_failure_message("a circle push would move a familiar: it is in '%s'" % group).is_false()
