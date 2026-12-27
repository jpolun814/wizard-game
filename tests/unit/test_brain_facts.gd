extends "res://tests/support/brain_test.gd"

## What an AI wizard knows, and that what it does is what it chose: each test holds one fault found
## in reading the brain (the issue's number is by it).


# --- the stroke for a creature is the stroke of the spell that was chosen (#186) ---


func test_a_spell_meant_for_a_creature_is_read_as_that_spell() -> void:
	var from := _me.center()
	for name: String in [
		"Eldritch Blast", "Bat Swarm", "Jolt", "Lodestone", "Thorn Whip", "Flaming Sphere",
		"Ignite", "Barbs", "Frostbolt", "Pebble", "Firewall", "Fireworks", "Scythe", "Leech", "Push",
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
			var point := _me.center() + to
			var from := BrainAim.start(_brain, spell, point)  # (it points from where it leaves: #427)
			if spell.strikes.get("level", false):
				point.y = from.y
			for stroke: PackedVector2Array in [
				_brain.hand.strike_stroke(name, point),
				MoveWorld.stroke_at(_brain.go, spell, point),
			]:
				var off := absf(angle_difference(StrokeMeasure.far_way(stroke).angle(),
					(point - from).angle()))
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
			var spell: Spell = SpellData.spells[name]
			var to := _rival.center() - BrainAim.start(_brain, spell, _rival.center())
			if spell.strikes.get("level", false):
				to.y = 0.0  # (its bolt flies level: what it strikes is what that line crosses)
			var off := absf(angle_difference(StrokeMeasure.far_way(stroke).angle(), to.angle()))
			assert_lt(rad_to_deg(off), 5.0, "%s drawn to the side %d" % [name, side])
		_rival.free()


func test_a_ball_of_fire_is_rolled_toward_the_creature() -> void:
	for side: float in [-1.0, 1.0]:
		var stroke := _brain.hand.strike_stroke("Flaming Sphere", _me.center() + Vector2(side * 200, 0))
		assert_eq(signf(StrokeMeasure.far_way(stroke).x), side, "it rolls the way its stroke runs")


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


# --- a reach is measured from where the spell starts (#366) ---


func test_a_rival_counts_a_scythe_as_far_as_it_cuts() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(225.0, 0.0))
	_rival.ledger = Ledger.complete()
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var id := _rival.get_instance_id()
	_brain.threat._tables[id] = (_brain.threat._tables[id] as Array).filter(
		func(row: Dictionary) -> bool: return row["spell"].spell_name == "Scythe")
	assert_false((_brain.threat._tables[id] as Array).is_empty(), "it knows of the Scythe")
	var foe: Dictionary = _brain.picture.foes[0]
	assert_gt(_brain.threat.rate_from(foe, _me.global_position), 0.0, "225 px off: it is cut there")


func test_the_worth_of_a_page_counts_the_scythe_as_far_as_it_cuts() -> void:
	var blows: Dictionary = _brain.goals.worth._blows_at("Scythe", 1)
	assert_true(blows.has(192.0), "192 px off the blade still cuts: it is swung from the staff")
	assert_false(blows.has(320.0))


## The same distance from the rival is not the same distance from their staff: what is worked out
## for one place is not handed to another. (Both are high in the air, so nothing else tells them
## apart.)
func test_the_scythes_reach_is_asked_anew_for_another_side_of_them() -> void:
	_me.global_position += Vector2(0.0, -300.0)
	_me.eyes.snap()
	_rival = _wizard_at(_me.global_position + Vector2(225.0, 0.0))
	_rival.ledger = Ledger.complete()
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var id := _rival.get_instance_id()
	_brain.threat._tables[id] = (_brain.threat._tables[id] as Array).filter(
		func(row: Dictionary) -> bool: return row["spell"].spell_name == "Scythe")
	var foe: Dictionary = _brain.picture.foes[0]
	var level := Vector2(-225.0, 0.0)
	var steep := Vector2(-20.0, -224.1)
	for order: Array in [[level, steep], [steep, level]]:
		_brain.threat._harms = {}
		for off: Vector2 in order:
			var rate := _brain.threat.rate_from(foe, foe["feet"] + off)
			assert_eq(rate > 0.0, off == level, "%s, asked %s" % [off, order])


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


func test_no_attack_is_worth_less_than_nothing_to_hold() -> void:
	_brain.picture.refresh()
	_me.stamina = 40.0
	for k in 20:  # (stamina is dear)
		_brain.stamina_value.note([[50.0, 60.0]])
		_brain.stamina_value.update(1.0, 200.0)
	for name: String in SpellData.that_strike():
		for level in [1, 3, 8]:
			assert_gte(_brain.goals.worth.spell_worth(name, level), 0.0, "%s, %d" % [name, level])
	for school: String in SpellData.SCHOOL_BUTTONS:
		assert_gte(_brain.goals.worth.school_value(school), 0.0, school)


func test_an_attack_keeps_what_it_is_worth_where_it_would_be_cast() -> void:
	_brain.picture.refresh()
	var worth := _brain.goals.worth
	var scythe: Spell = SpellData.spells["Scythe"]
	# over all the distances of a fight it costs more than it does, and close by it pays
	assert_lt(worth.kit_blow(["Scythe"], {"Scythe": 6}), scythe.cost_at({}, 6))
	assert_gt(worth.spell_worth("Scythe", 6), 0.0)


func test_a_level_adds_what_it_brings_to_a_spell_worth_nothing_yet() -> void:
	_me.ledger = Ledger.of(["Scythe"])
	_brain.picture.refresh()
	var worth := _brain.goals.worth
	assert_eq(worth.spell_worth("Scythe", 1), 0.0)
	assert_eq(worth.level_gain_of(["Scythe"]), 0.0, "still not worth a cast at the next")
	var there := worth.spell_worth("Scythe", 6)
	assert_almost_eq(worth.level_gain_of(["Scythe"], 4), there, 0.001, "five levels on it is")
	assert_gt(worth.spell_worth("Scythe", 7), there)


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
	_brain._feet_free = true
	_brain.places._until = -1.0
	_brain._think_quickly(1.0 / 60.0)
	assert_eq(_brain.picture.foes.size(), 0)


func test_an_errand_is_chosen_with_a_rival_gone_since_the_last_look() -> void:
	_lab.map_room(_brain.tile_of(_me.global_position))
	_me.nav = _lab.nav
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	_brain._sense(0.1)
	_rival.free()
	await wait_physics_frames(1)
	_brain._feet_free = true
	_brain.places._until = INF  # (no place is due to be chosen: its feet are on their way)
	_brain._think_quickly(1.0 / 60.0)
	_brain.goals.choose()  # (as its travel does when an errand ends)
	assert_eq(_brain.picture.foes.size(), 0)
