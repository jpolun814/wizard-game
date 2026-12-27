extends "res://tests/support/brain_test.gd"

## The chance the score gives an aimed attack of coming out, against strokes its hand draws itself
## (#433): a way near one where the stroke is another spell's, and a way well clear of it, at the
## usual level and at the top one.

const STROKES := 200  # seeds a way is drawn with
const NEAR := 120.0   # px away, where a cone is drawn at its smallest
## The ways the meant stroke points, in degrees (below 0 is up): a few degrees or less from where it
## becomes another spell's, and well clear of it.
const _WAYS := {"Water Jet": [-51.6, -15.0], "Shadow Step": [-66.0]}

var _got: Array[String] = []


func before_each() -> void:
	await super()
	_me.ledger = Ledger.complete()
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
func _share_read(spell_name: String) -> float:
	var read := 0
	for number in STROKES:
		_brain.rng.seed = 1000 + number
		var drawing := InputRecord.new()
		drawing.buttons = SpellData.spells[spell_name].buttons
		drawing.cursor = _brain.hand.handed(_brain.hand.attack_stroke(spell_name))
		_got.clear()
		_me.caster.read(drawing)
		_me.caster.read(InputRecord.new())
		read += int(_got == ([spell_name] as Array[String]))
	return float(read) / STROKES
