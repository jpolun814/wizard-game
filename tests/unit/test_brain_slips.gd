extends "res://tests/support/brain_test.gd"

## The chance the score gives an aimed attack of coming out, against strokes its hand draws itself
## (#433): a way near one where the stroke is another spell's, and a way well clear of it, at the
## usual level and at the top one.

const STROKES := 200  # seeds a way is drawn with
# one whose shape a low level's hand never gets right, and one it mostly does (#439)
const _SHAPES: Array[String] = ["Hex", "Stonefall"]
const FEW := 24  # seeds a shape is drawn with
const NEAR := 120.0   # px away, where a cone is drawn at its smallest
## The ways the meant stroke points, in degrees (below 0 is up): a few degrees or less from where it
## becomes another spell's, and well clear of it.
const _WAYS := {"Water Jet": [-51.6, -15.0], "Shadow Step": [-66.0]}

var _got: Array[String] = []


func before_each() -> void:
	await super()
	_me.ledger = Ledger.complete()
	# (only what each stroke is read as is asked: nothing is to be cast in the shared room)
	for wired: Dictionary in _me.caster.cast_resolved.get_connections():
		_me.caster.cast_resolved.disconnect(wired["callable"])
	_me.caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
			_i: Dictionary) -> void: _got.append(spell))
	_me.caster.read_lag = 0
	_me.caster.casts = false
	_me.caster.predicts = true
	_rival = _wizard_at(_me.global_position)


func test_the_chance_is_how_often_its_hand_draws_the_spell() -> void:
	for level: int in [BrainLevel.DEFAULT, BrainLevel.LEVELS]:
		_brain.set_level(level)
		for spell_name: String in _WAYS:
			for degrees: float in _WAYS[spell_name]:
				_aim_at(spell_name, degrees)
				var said := _chance(spell_name)
				var drawn := _share_read(spell_name)
				gut.p("level %d %s at %.1f: said %.2f, drawn %.2f" % [level, spell_name, degrees,
					said, drawn])
				# (the table says where an edge is to within half a step, so what is said may be what
				# is said of a stroke turned that far either way; and three standard errors of a share)
				var half := deg_to_rad(BrainStrokes.READ_EVERY * 0.5)
				var one := _chance(spell_name, -half)
				var other := _chance(spell_name, half)
				var spare := 3.0 * sqrt(drawn * (1.0 - drawn) / STROKES) + 1.0 / STROKES
				assert_between(drawn, minf(one, other) - spare, maxf(one, other) + spare,
					"level %d %s at %.1f" % [level, spell_name, degrees])


func test_the_chance_of_a_shape_is_how_often_its_hand_draws_it() -> void:
	_rival_beside()
	for level: int in [1, BrainLevel.LEVELS]:
		_brain.set_level(level)
		for spell_name: String in _SHAPES:
			var said := _chance(spell_name)
			var drawn := _share_read(spell_name, FEW)
			gut.p("level %d %s: said %.2f, drawn %.2f" % [level, spell_name, said, drawn])
			# (three standard errors of the two shares, the table's and this one's)
			var spare := 3.0 * sqrt(said * (1.0 - said) / BrainReads.HANDS
				+ drawn * (1.0 - drawn) / FEW) + 2.0 / BrainReads.HANDS
			assert_almost_eq(said, drawn, spare, "level %d %s" % [level, spell_name])


func test_the_score_weighs_the_chance_that_the_stroke_comes_out() -> void:
	_brain.set_level(BrainLevel.DEFAULT)
	_aim_at("Water Jet", _WAYS["Water Jet"][0])
	var foe: Dictionary = _brain.picture.foes[0]
	var ready := ["Water Jet"]
	_brain.threat.refresh()
	var out: Array[Dictionary] = []
	_brain.hands._attacks(out, ready)
	assert_eq(out.size(), 1, "it is offered still: a chance, not a veto")
	var found := _brain.attack.value("Water Jet", foe, _brain.draw_time("Water Jet"), ready)
	var comes_out := _chance("Water Jet")
	assert_between(comes_out, 0.3, 0.9, "near the edge the hand often misses")
	assert_almost_eq(float(out[0]["worth"]), float(found["value"]) * comes_out, 0.001)
	assert_almost_eq(float(out[0]["chance"]), float(found["chance"]) * comes_out, 0.001)


## Ignite would do it far more than a Push, but a level 1 hand seldom draws the one and mostly
## draws the other.
func test_a_low_level_picks_what_it_can_draw() -> void:
	_brain.set_level(1)
	_rival_beside()
	var foe: Dictionary = _brain.picture.foes[0]
	_brain.threat.refresh()
	var worth := {}
	var score := {}
	for spell_name: String in ["Ignite", "Push"]:
		worth[spell_name] = _brain.attack.value(spell_name, foe, _brain.draw_time(spell_name),
			[spell_name])["value"]
		var out: Array[Dictionary] = []
		_brain.hands._attacks(out, [spell_name])
		score[spell_name] = out[0]["score"]
	assert_gt(float(worth["Ignite"]), 2.0 * float(worth["Push"]), "drawn, Ignite is worth far more")
	assert_gt(float(score["Push"]), float(score["Ignite"]))


## A page of a spell its hand cannot draw is worth nothing to it.
func test_a_spell_it_cannot_draw_is_worth_nothing_to_hold() -> void:
	_rival_beside()
	_brain.set_level(BrainLevel.LEVELS)
	_brain.threat.refresh()
	assert_gt(_brain.goals.worth.spell_worth("Hex", 1), 0.0)
	_brain.set_level(1)
	_brain.clock += BrainGoals.BANDS_EVERY
	assert_eq(_brain.goals.worth.spell_worth("Hex", 1), 0.0)


## Drawn with care, every spell it casts for itself is read today: told here that one is not, the
## score goes by it.
func test_what_it_casts_for_itself_is_weighed_by_the_chance_too() -> void:
	_rival_beside()
	_brain.threat.refresh()
	_me.max_stamina = 40.0  # (hurt, so that a heal is worth casting)
	var out: Array[Dictionary] = []
	_brain.hands._for_itself(out)
	assert_gt(out.size(), 0)
	var spell_name: String = out[0]["name"]
	var rows: Dictionary = BrainReads.table()["spells"][spell_name]["ways"]
	var kept := rows.duplicate(true)
	for counts: Array in rows.values():
		counts[0] = 0
	out.clear()
	_brain.hands._for_itself(out)
	rows.merge(kept, true)
	assert_false(out.any(func(option: Dictionary) -> bool: return option["name"] == spell_name))


## The rival a little way to one side, seen.
func _rival_beside() -> void:
	_rival.global_position = _me.global_position + Vector2(150.0, 0.0)
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.opponent = _rival


## A rival put so that the stroke it means to draw points this way. (Where a cast starts goes round
## with the way it is pointed, so it is come at by part of what is left each time.)
func _aim_at(spell_name: String, degrees: float) -> void:
	var off := 0.0
	var got := INF
	for _try in 40:
		_rival.global_position = (_me.center() + Vector2.from_angle(deg_to_rad(degrees + off)) * NEAR
			+ _rival.global_position - _rival.center())
		_brain.picture.foes.clear()
		_brain._sense(0.1)
		_brain._sense(0.1)
		_brain.opponent = _rival
		var meant := _brain.hand.attack_stroke(spell_name, true)
		got = rad_to_deg(BrainShapes.way_of(SpellData.spells[spell_name], meant).angle())
		if absf(degrees - got) < 0.1:
			break
		off += (degrees - got) * 0.4
	assert_almost_eq(got, degrees, 0.3, "%s pointed where it is meant to be" % spell_name)


## The chance the score gives the stroke it means to draw, turned by `turn` radians.
func _chance(spell_name: String, turn := 0.0) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	var meant := _brain.hand.attack_stroke(spell_name, true)
	return _brain.hand.slips.chance_read(spell, BrainStrokes.turned(meant, turn),
		_brain.hand.slips.aim_spread(spell))


## The share of the strokes its hand draws, seed after seed, that are read as the spell.
func _share_read(spell_name: String, strokes := STROKES) -> float:
	var read := 0
	for number in strokes:
		_brain.rng.seed = 1000 + number
		var drawing := InputRecord.new()
		drawing.buttons = SpellData.spells[spell_name].buttons
		drawing.cursor = _brain.hand.handed(_brain.hand.attack_stroke(spell_name))
		_got.clear()
		_me.caster.read(drawing)
		_me.caster.read(InputRecord.new())
		read += int(_got == ([spell_name] as Array[String]))
	return float(read) / strokes
