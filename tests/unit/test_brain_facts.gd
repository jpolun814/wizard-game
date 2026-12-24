extends GutTest

## What an AI wizard knows, and that what it does is what it chose: each test holds one fault found
## in reading the brain (the issue's number is by it).

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab
var _me: Wizard
var _brain: WizardBrain
var _rival: Wizard


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	_lab.player.global_position = Vector2(-9000.0, -9000.0)
	_me = _wizard_at(TestStage.floor_spot(_lab, -10))
	_brain = WizardBrain.new(_me)
	_me.brain = _brain
	_rival = null
	await wait_physics_frames(2)
	_me.eyes.snap()


func after_each() -> void:
	for node: Node in _lab.get_tree().get_nodes_in_group("mobs"):
		node.free()
	for node: Node in _lab.get_tree().get_nodes_in_group("decoys"):
		node.free()
	_me.free()
	if is_instance_valid(_rival):
		_rival.free()


## A wizard who does nothing of their own accord, standing at `feet`.
func _wizard_at(feet: Vector2) -> Wizard:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.human = false
	_lab.add_child(wizard)
	wizard.set_physics_process(false)
	wizard.global_position = feet
	return wizard


func _creature_at(feet: Vector2) -> Mob:
	var mob: Mob = Arena.MOB_SCENE.instantiate()
	mob.kind = "basic"
	_lab.add_child(mob)
	mob.global_position = feet
	return mob


## The names of the spells offered against creatures.
func _against_creatures() -> Array:
	_brain.clock += 5.0
	_brain.picture.refresh()
	var ready := SpellData.that_strike().filter(_brain.ready_to_cast)
	var out: Array[Dictionary] = []
	_brain.hands._creatures(out, ready)
	return out.map(func(option: Dictionary) -> String: return option["name"])


# --- the stroke for a creature is the stroke of the spell that was chosen (#186) ---


func test_a_spell_meant_for_a_creature_is_read_as_that_spell() -> void:
	var from := _me.center()
	for name: String in [
		"Eldritch Blast", "Bat Swarm", "Jolt", "Lodestone", "Thorn Whip", "Flaming Sphere",
		"Ignite", "Barbs", "Frostbolt", "Pebble", "Firewall", "Fireworks", "Scythe",
	]:
		for to: Vector2 in [Vector2(200, 0), Vector2(-200, 0), Vector2(180, -90), Vector2(-180, -90)]:
			var stroke := _brain.hand.strike_stroke(name, from + to)
			var read := _me.caster.glimpse(SpellData.spells[name].buttons, stroke)
			assert_eq(read.get("spell", "nothing"), name, "%s drawn at %s" % [name, to])


func test_a_pointed_spell_points_at_the_creature() -> void:
	for name: String in ["Eldritch Blast", "Bat Swarm", "Jolt", "Lodestone", "Thorn Whip"]:
		var spell: Spell = SpellData.spells[name]
		for to: Vector2 in [Vector2(200, 0), Vector2(-200, 0), Vector2(180, -90), Vector2(-180, -90)]:
			if to.y != 0.0 and spell.strikes.get("level", false):
				continue  # (its shape is read only level, and it is cast only at what stands level)
			for stroke: PackedVector2Array in [
				_brain.hand.strike_stroke(name, _me.center() + to),
				MoveWorld.stroke_at(_brain.go, spell, _me.center() + to),
			]:
				var off := absf(angle_difference(StrokeMeasure.far_way(stroke).angle(), to.angle()))
				assert_lt(rad_to_deg(off), 2.0, "%s drawn at %s" % [name, to])
				var read := _me.caster.glimpse(spell.buttons, stroke)
				assert_eq(read.get("spell", "nothing"), name, "%s drawn at %s" % [name, to])


func test_a_pointed_spell_meant_for_a_rival_is_read_as_that_spell_on_either_side() -> void:
	_brain.skill = 1.0  # (a true aim: how it is pointed is what is asked)
	for side: float in [-1.0, 1.0]:
		_rival = _wizard_at(_me.global_position + Vector2(side * 100.0, 0.0))
		_rival.set_physics_process(true)
		await wait_physics_frames(20)
		_brain._sense(0.1)
		_brain._sense(0.1)
		for name: String in ["Eldritch Blast", "Bat Swarm", "Jolt", "Lodestone", "Thorn Whip"]:
			var stroke := _brain.hand.attack_stroke(name)
			var read := _me.caster.glimpse(SpellData.spells[name].buttons, stroke)
			assert_eq(read.get("spell", "nothing"), name, "%s drawn to the side %d" % [name, side])
			var to := _rival.center() - _me.center()
			var off := absf(angle_difference(StrokeMeasure.far_way(stroke).angle(), to.angle()))
			assert_lt(rad_to_deg(off), 5.0, "%s drawn to the side %d" % [name, side])
		_rival.free()


func test_a_ball_of_fire_is_rolled_toward_the_creature() -> void:
	for side: float in [-1.0, 1.0]:
		var stroke := _brain.hand.strike_stroke("Flaming Sphere", _me.center() + Vector2(side * 200, 0))
		assert_eq(BrainStrokes.side_of(stroke), side, "it rolls the way its stroke runs")


func test_a_shape_that_cannot_point_so_steeply_is_not_offered_against_a_creature() -> void:
	_me.ledger = Ledger.of(["Bat Swarm", "Eldritch Blast"])
	_creature_at(_me.global_position + Vector2(20.0, -150.0))
	var offered := _against_creatures()
	assert_does_not_have(offered, "Bat Swarm", "a swarm points no steeper than its shape is read")
	assert_has(offered, "Eldritch Blast", "an arrow points any way")


# --- a spell is weighed against a creature only where it can work (#189) ---


func test_icicles_are_offered_against_a_creature_only_under_a_ceiling() -> void:
	_me.ledger = Ledger.of(["Icicles", "Ignite"])
	var mob := _creature_at(_me.global_position + Vector2(150.0, 0.0))
	await wait_physics_frames(3)
	var offered := _against_creatures()
	assert_does_not_have(offered, "Icicles", "no ceiling over it")
	assert_has(offered, "Ignite", "a shot needs none")

	_me.global_position = TestStage.floor_spot(_lab, TestStage.ceiling_center_col() - 3)
	_me.eyes.snap()
	mob.global_position = TestStage.floor_spot(_lab, TestStage.ceiling_center_col())
	await wait_physics_frames(3)
	assert_has(_against_creatures(), "Icicles", "a ceiling to hang from")


func test_a_lasting_spell_is_not_laid_again_where_it_still_lies_under_a_creature() -> void:
	_me.ledger = Ledger.of(["Stalagmite"])
	var mob := _creature_at(_me.global_position + Vector2(100.0, 0.0))
	await wait_physics_frames(20)
	assert_has(_against_creatures(), "Stalagmite")
	var spike := Node2D.new()
	_lab.add_child(spike)
	spike.global_position = mob.global_position
	_me.made["Stalagmite"] = [spike]
	assert_does_not_have(_against_creatures(), "Stalagmite", "the last one stands there still")
	spike.free()


# --- a golem's two blows (#195) ---


func _blow_scores() -> Dictionary:
	_brain.picture.refresh()
	_brain.threat.refresh()
	var out: Array[Dictionary] = []
	_brain.hands._shape_blows(out)
	var scores := {}
	for option: Dictionary in out:
		scores[option["kind"]] = option["score"]
	return scores


func test_a_golem_prefers_the_smash_and_never_a_blow_that_is_not_ready() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(60.0, 0.0))
	_me.facing = 1.0
	_brain._sense(0.1)
	_me.golem.begin()
	for k in 90:  # the ground grows up, and the golem gets to its feet
		_me.golem.tick(1.0 / 60.0)
	var scores := _blow_scores()
	assert_gt(scores.get("smash", 0.0), scores.get("slam", INF), "less warned of for its harm")
	var w: float = _brain.threat.worth_of(_brain.picture.foes[0])
	assert_almost_eq(scores["smash"] / w, 21.5, 0.5)
	assert_almost_eq(scores["slam"] / w, 17.3, 0.5)

	_me.golem.smash()
	assert_eq(_blow_scores(), {}, "nothing can be swung while both fists are coming down")
	for k in int(GolemForm.SMASH_TIME * 60.0) + 2:
		_me.golem.tick(1.0 / 60.0)
	assert_eq(_blow_scores().keys(), ["slam"], "the fist is ready before both fists are")
	for k in int((GolemForm.SMASH_COOLDOWN - GolemForm.SMASH_TIME) * 60.0) + 2:
		_me.golem.tick(1.0 / 60.0)
	assert_has(_blow_scores(), "smash")
	_me.golem.end()


# --- a Decoy shows only what a Decoy shows (#201) ---


## A rival's Decoy, already standing when it is first seen, that the AI wizard takes for them.
func _fooled_by_a_decoy(decoy_x: float) -> Decoy:
	var decoy := Decoy.new()
	decoy.caster = _rival
	_lab.add_child(decoy)
	decoy.set_physics_process(false)
	decoy.global_position = _me.global_position + Vector2(decoy_x, 0.0)
	decoy._age = 1.0
	_brain._sense(0.1)
	_brain._sense(0.1)
	assert_eq(_brain.sight.lure, decoy, "it takes the Decoy for its caster")
	return decoy


func test_a_wizard_taken_in_by_a_decoy_learns_nothing_of_the_hidden_caster() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(1200.0, -300.0))
	assert_false(_brain.eyes_see(_rival), "out of its sight")
	_rival.burning_time = 5.0
	_rival.shield_time = 5.0
	_rival.golem.on = true
	var points := PackedVector2Array([_rival.center(), _rival.center() + Vector2(90.0, 0.0)])
	_rival.pen.begin(BrainStrokes.densify(points), SpellData.LEFT, 5.0)
	assert_true(_rival.pen.active())
	var decoy := _fooled_by_a_decoy(200.0)
	var row: Dictionary = _brain.picture.foes[0]
	assert_true(row["seen"], "it is still a figure in plain view, to be dealt with")
	assert_eq(row["feet"], decoy.global_position)
	assert_true(row["grounded"])
	for sign: String in ["burning", "drawing", "chanting", "shield", "stone", "submerged"]:
		assert_false(row[sign], "%s is the hidden caster's" % sign)
	# where it will be is reckoned from the Decoy, which stands, not from a caster in the air
	assert_almost_eq(_brain.predict(0.5).y, _brain.sight.seen_center(_rival).y, 0.01)
	_rival.golem.on = false


# --- the nearest figure it sees is the one it deals with, its real caster too (#198) ---


func test_a_caster_who_comes_nearer_than_their_decoy_in_plain_view_is_noticed() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(1200.0, 0.0))
	var decoy := _fooled_by_a_decoy(300.0)

	_rival.global_position = _me.global_position + Vector2(400.0, 0.0)
	_brain._sense(0.1)
	_brain._sense(0.1)
	assert_true(_brain.eyes_see(_rival))
	assert_eq(_brain.sight.lure, decoy, "farther off than the Decoy: it is still taken in")

	_rival.global_position = _me.global_position + Vector2(60.0, 0.0)
	_rival.fade_time = 5.0
	_brain._sense(0.1)
	_brain._sense(0.1)
	assert_false(_brain.eyes_see(_rival))
	assert_eq(_brain.sight.lure, decoy, "nearer, but not to be seen: it is still taken in")

	_rival.fade_time = 0.0
	_brain._sense(0.1)
	_brain._sense(0.1)
	assert_null(_brain.sight.lure, "nearer and in plain view: they are the one it deals with")
	assert_eq(_brain.sight.seen_feet(_rival), _rival.global_position)

	_rival.global_position = _me.global_position + Vector2(1200.0, 0.0)
	_brain._sense(0.1)
	_brain._sense(0.1)
	assert_eq(_brain.sight.lure, decoy, "gone again: the Decoy can take it in once more")


# --- a Necromancy page is priced in the wizard's own strength (#207) ---


func test_what_a_necromancy_page_is_worth_does_not_hang_on_ordinary_stamina() -> void:
	_brain.picture.refresh()
	_me.stamina = 50.0
	for k in 20:
		_brain.stamina_value.note([[50.0, 60.0]])
		_brain.stamina_value.update(1.0, 200.0)
	var worth := _brain.goals.worth
	assert_gt(_brain.stamina_value.price(20.0), 0.0)
	var dear := {}
	for name: String in ["Scythe", "Hemorrhage", "Ignite"]:
		dear[name] = worth.spell_worth(name, 1)
	_me.infinite_time = 10.0  # (ordinary stamina is free for a while)
	worth._worth_until = -1.0
	for name: String in ["Scythe", "Hemorrhage"]:
		assert_almost_eq(worth.spell_worth(name, 1), dear[name], 0.001, name)
	assert_gt(worth.spell_worth("Ignite", 1), dear["Ignite"], "an ordinary spell is worth more so")

	# one price: a cast now and a page of it are charged alike, at the level each is asked about
	var scythe: Spell = SpellData.spells["Scythe"]
	assert_eq(_brain.hands.price_at(scythe, 1), scythe.cost_at({}, 1))
	assert_eq(_brain.hands.price_at(scythe, 3), scythe.cost_at({}, 3))


# --- a shot that is gone is no longer coming (#211) ---


func test_a_shot_that_is_gone_is_not_weighed() -> void:
	_brain.picture.refresh()
	var shot := Node2D.new()
	_lab.add_child(shot)
	shot.global_position = _me.center() + Vector2(-100.0, 0.0)
	_brain.picture.shots = [{"node": shot, "eta": 0.5, "dir": Vector2.RIGHT, "speed": 200.0,
		"harm": 10.0, "thick": 6.0}] as Array[Dictionary]
	assert_eq(_brain.threat.still_hit(_me.global_position, 0.0), 10.0)
	shot.free()
	await wait_physics_frames(1)
	assert_eq(_brain.threat.still_hit(_me.global_position, 0.0), 0.0)


func test_a_stroke_of_a_wizard_who_has_left_is_not_weighed() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	_brain._sense(0.1)
	var here := _me.center()
	_brain.picture.strokes = [{"spell": "", "rect": Rect2(here, Vector2.ONE), "left": 0.5,
		"foe": _brain.picture.foes[0], "id": 1}] as Array[Dictionary]
	_rival.free()
	await wait_physics_frames(1)
	assert_eq(_brain.threat.still_hit(_me.global_position, 0.0), 0.0)


func test_a_place_is_chosen_with_a_rival_gone_since_the_last_look() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	_brain._sense(0.1)
	assert_eq(_brain.picture.foes.size(), 1)
	_rival.free()
	await wait_physics_frames(1)
	_brain.places._until = -1.0
	_brain.places.step(1.0 / 60.0)
	assert_eq(_brain.picture.foes.size(), 0)
