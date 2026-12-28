extends "res://tests/support/brain_test.gd"

## What a spell's data says it leaves (`Spell.leaves`) is where the thing its cast makes begins, so
## that what an AI wizard reckons before a cast is what the cast does (#427); and it is on the side
## the wizard is drawn turned to, whichever way they were turned before it (#429).

const LAB_CAST_AT := Vector2(200.0, -100.0)


func before_each() -> void:
	_lab.player.set_physics_process(false)
	await super()
	_ready_to_cast(_me)


## Holding every page and never short of stamina, its staff in its hand.
func _ready_to_cast(who: Wizard) -> void:
	who.ledger = Ledger.complete()
	who.infinite_time = 1.0e9
	WizardShow.animate(who, 0.0)


## The person of this machine, standing where the AI wizard stood (which is put out of the way).
func _person() -> Wizard:
	var person := _lab.player
	person.global_position = _me.global_position
	_me.global_position = Vector2(-9000.0, -5000.0)
	_ready_to_cast(person)
	return person


## Where the thing a cast has made begins.
func _began(made: Node) -> Vector2:
	if made is ThornWhip:
		return made.get("_from")
	if made is WaterJet or made is FireBreath or made is SporePuff:
		return made.get("_mouth")
	return (made as Node2D).global_position


## Turned one way, going at this pace, with nothing left of the last cast.
func _stand(who: Wizard, facing: float, pace := 0.0) -> void:
	who.facing = facing
	who.look_dir = 0.0
	who.velocity = Vector2(pace, 0.0)
	who.max_stamina = Wizard.MAX_STAMINA  # (Necromancy pays with it, and no store lasts them all)
	who.stamina = Wizard.MAX_STAMINA
	WizardShow.animate(who, 0.0)


## Where a stroke ends that is drawn on this side of the caster.
func _pen(who: Wizard, side: float) -> Vector2:
	return who.center() + Vector2(100.0 * side, 0.0)


## Casts it along `aim` as the game does when a stroke has been read, the stroke ending on the side
## it is aimed (or on `drawn_on`). {} when it made nothing; else where its first thing began.
func _cast(who: Wizard, spell: String, aim: float, drawn_on := 0.0) -> Dictionary:
	var at := who.center() + LAB_CAST_AT * Vector2(signf(cos(aim)), 1.0)
	var info := {"spread": 0.3, "reach": 300.0, "length": 100.0,
		"pen": _pen(who, drawn_on if drawn_on != 0.0 else signf(cos(aim))),
		"line": PackedVector2Array([who.center(), at])}
	who.made.erase(spell)
	_lab.casting.by(spell, SpellData.spells[spell].targeting, at, aim, info, who)
	var things: Array = who.made.get(spell, [])
	assert_false(things.is_empty(), "%s made nothing" % spell)
	if things.is_empty():
		return {}
	var out := {"began": _began(things[0])}
	for thing: Node in things:
		thing.free()
	return out


## Every spell that leaves from somewhere of its own, cast each way from each way of standing: it
## begins where it was said it would, on the side the picture is turned.
func _ask_every_spell(who: Wizard, where: String, pace: float) -> void:
	var told := 0
	var wrong := PackedStringArray()
	for spell: String in SpellData.spells:
		var data: Spell = SpellData.spells[spell]
		if data.leaves == "body":
			continue
		for aim: float in [0.0, PI, -PI * 0.5 - 0.1, PI * 0.25, PI * 0.75]:
			for facing: float in [1.0, -1.0]:
				_stand(who, facing, pace * facing)
				var side := signf(cos(aim))
				var at := who.center() + LAB_CAST_AT * Vector2(side, 1.0)
				var said := SpellCast.start_ahead(data, who, aim, null, at, _pen(who, side))
				var shot := _cast(who, spell, aim)
				WizardShow.animate(who, 0.0)  # (the release is shown)
				var what := "%s, %s, aim %.2f, facing %d" % [spell, where, aim, facing]
				var drawn := -1.0 if who.sprite.flip_h else 1.0
				# (someone who walks faces the way they go, whatever they cast)
				if drawn != (facing if pace != 0.0 else side):
					wrong.append("%s: drawn facing %d" % [what, drawn])
				var there := SpellCast.start_of(data, who, aim, WizardStance.launch_tip(who, drawn))
				if data.leaves == "mouth":
					there = WizardStance.mouth(who, drawn)
				var began: Vector2 = shot.get("began", Vector2.INF)
				if began.distance_to(said) > 0.05:
					wrong.append("%s: began %v, said %v" % [what, began - who.center(), said - who.center()])
				if began.distance_to(there) > 0.05:
					wrong.append("%s: began %v, drawn %v" % [what, began - who.center(),
						there - who.center()])
				told += 1
	assert_gt(told, 0)
	assert_eq(wrong.size(), 0, "\n".join(wrong.slice(0, 12)))


func test_in_the_open() -> void:
	_ask_every_spell(_me, "an AI's cast", 0.0)


func test_a_persons_cast() -> void:
	_ask_every_spell(_person(), "a person's cast", 0.0)


func test_on_the_run() -> void:
	_ask_every_spell(_me, "on the run", 200.0)


func test_with_someone_at_arms_length() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(36.0, 0.0))
	await wait_physics_frames(2)
	_ask_every_spell(_me, "someone ahead", 0.0)


## A person's own machine under the dedicated server casts ahead of it: the shot it shows starts
## where the server's will, and the body is left to the server to turn.
func test_a_cast_made_ahead_of_the_server() -> void:
	var person := _person()
	_stand(person, 1.0)
	var data: Spell = SpellData.spells["Eldritch Blast"]
	var said := SpellCast.start_ahead(data, person, PI)
	var info := {"spread": 0.3, "reach": 300.0, "length": 100.0}
	_lab.casting.predict("Eldritch Blast", data.targeting, person.center() + Vector2(-200.0, 0.0), PI,
		info)
	assert_almost_eq(SpellCast.start_of(data, person, PI, info["gem"]), said, Vector2(0.05, 0.05))
	assert_lt(said.x, person.center().x)
	assert_eq(person.look_dir, 0.0)


## A stroke drawn on one side sends the shot from that side, over the head or under the feet if it
## is aimed back that way; only a shot that would go through its caster turns them round to it.
func test_a_cast_turns_them_only_from_going_through_them() -> void:
	# [aim, whether a stroke drawn on their right turns them left]: level behind them, straight up,
	# straight down, and just to the left of straight up
	for row: Array in [[PI, true], [-PI * 0.5, false], [PI * 0.5 + 0.05, false],
			[-PI * 0.5 - 0.1, false], [0.0, false]]:
		_stand(_me, -1.0)
		_cast(_me, "Eldritch Blast", row[0], 1.0)
		WizardShow.animate(_me, 0.0)
		assert_eq(_me.sprite.flip_h, row[1], "aim %.2f" % row[0])


## A person's own machine picks the side the server does, though the word of its body's turn is
## old.
func test_the_cast_made_ahead_is_from_the_side_of_the_stroke() -> void:
	var person := _person()
	var data: Spell = SpellData.spells["Eldritch Blast"]
	for drawn_on: float in [1.0, -1.0]:
		var told := []
		for ahead: bool in [false, true]:
			_stand(person, -drawn_on)
			var info := {"pen": _pen(person, drawn_on)}
			if ahead:
				person.look_dir = -drawn_on  # (the server's word of the turn has not come)
				_lab.casting.predict("Eldritch Blast", data.targeting, person.center(), -PI * 0.5, info)
			else:
				_lab.casting.by("Eldritch Blast", data.targeting, person.center(), -PI * 0.5, info, person)
			told.append([info.get("turned"), info.get("gem")])
		assert_eq(told[0], told[1], "drawn on %d" % drawn_on)


## The three streams come out of the drawn mouth and go the way they were aimed: standing, running
## the other way, and on a machine the word of the body's turn has not reached yet.
func test_a_stream_goes_the_way_it_was_aimed() -> void:
	for spell: String in ["Fire Breath", "Spore Puff", "Water Jet"]:
		for pace: float in [0.0, 200.0]:
			_stand(_me, 1.0, pace)
			var info := {"spread": 0.3, "reach": 200.0}
			_me.made.erase(spell)
			_lab.casting.by(spell, "cone", _me.center(), PI, info, _me)
			var stream: Node = _me.made[spell][0]
			await wait_physics_frames(3)
			assert_lt((stream.call("_direction") as Vector2).x, 0.0, "%s, going %d" % [spell, pace])
			if stream is SporePuff:
				for puff: Dictionary in stream.get("_puffs"):
					assert_lt((puff["vel"] as Vector2).x, 0.0, "its puffs, going %d" % pace)
			stream.free()
		_stand(_me, 1.0)
		var told := {"spread": 0.3, "reach": 200.0, "turned": -1.0}
		_me.made.erase(spell)
		_lab.spawn_spell(spell, "cone", _me.center(), PI * 0.9, told, _me)
		var made: Node = _me.made[spell][0]
		assert_lt((made.call("_direction") as Vector2).x, 0.0, "%s, not yet told" % spell)
		assert_lt(_began(made).x, _me.center().x, spell)
		made.free()


## A scythe swings, and is held, on the side it was drawn: a stale turn of the body does not move
## it.
func test_a_scythe_swings_where_it_was_drawn() -> void:
	for pace: float in [0.0, 200.0]:
		_stand(_me, 1.0, pace)
		_me.look_dir = 1.0
		_me.made.erase("Scythe")
		_lab.spawn_spell("Scythe", "positional", _me.center() + Vector2(-60.0, 0.0), PI, {}, _me)
		var swing: Scythe = _me.made["Scythe"][0]
		assert_eq(swing.facing, -1.0, "going %d" % pace)
		swing.free()


## A fist lands where the body is drawn punching.
func test_a_punch_lands_the_way_the_body_is_turned() -> void:
	_stand(_me, 1.0)
	_cast(_me, "Ignite", PI)
	WizardShow.animate(_me, 0.0)
	assert_true(_me.sprite.flip_h, "it is drawn turned left")
	_rival = _wizard_at(_me.global_position + Vector2(-30.0, 0.0))
	await wait_physics_frames(2)
	_rival.grace = 0
	var before := _rival.stamina + _rival.max_stamina
	_me.punch.swing()
	_me.punch.tick(Punch.DELAY + 0.01)
	assert_lt(_rival.stamina + _rival.max_stamina, before, "the one it is turned to is struck")


## A mark steeply over or under it, nearer across than the staff reaches, is behind the gem of
## whichever side is turned to it: the stroke ends on the side it is aimed from, and that cast goes
## through the mark.
func test_a_mark_straight_overhead_is_aimed_at_as_it_will_be_cast() -> void:
	_me.magic.weapon = "staff_skull"
	_brain = WizardBrain.new(_me)
	_me.brain = _brain
	var spell: Spell = SpellData.spells["Eldritch Blast"]
	for facing: float in [1.0, -1.0]:
		_stand(_me, facing)
		for off_x: float in [-24.0, -8.0, 0.0, 8.0, 24.0]:
			for off_y: float in [-220.0, 160.0]:
				var mark := _me.center() + Vector2(off_x, off_y)
				var what := "mark %d, %d from it, facing %d" % [off_x, off_y, facing]
				var aimed := BrainAim.solve(_brain, spell, mark)
				assert_true(aimed["holds"], what)
				var from: Vector2 = aimed["from"]
				var way: Vector2 = (aimed["way"] as Vector2).normalized()
				var stroke := _brain.hand.strike_stroke("Eldritch Blast", mark)
				var real := SpellCast.start_ahead(spell, _me, way.angle(), [], mark,
					stroke[stroke.size() - 1])
				assert_almost_eq(real, from, Vector2(1.0, 1.0), what)
				var passes := mark.distance_to(real + way * maxf((mark - real).dot(way), 0.0))
				assert_lt(passes, 1.0, what)


## A shot that goes through the staff and forgets to say it would be aimed, and started, from the
## chest: every pointed spell leaves the gem, and every directional one that is an effect of its own
## (no recipe to start it) says where it starts.
func test_every_spell_sent_along_a_stroke_says_where_it_leaves() -> void:
	for spell: String in SpellData.spells:
		var data: Spell = SpellData.spells[spell]
		if data.targeting == "pointed":
			assert_eq(data.leaves, "gem", spell)
		elif data.targeting == "directional" and data.effect_path != "":
			assert_ne(data.leaves, "body", spell)
