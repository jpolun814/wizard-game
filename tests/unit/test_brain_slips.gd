extends "res://tests/support/brain_test.gd"

## The chance the score gives an aimed attack of coming out, against strokes its hand draws itself
## (#433): a way near one where the stroke is another spell's, and a way well clear of it, at the
## usual level and at the top one.

const STROKES := 100  # seeds a way is drawn with
const NEAR := 120.0   # px away, where a cone is drawn at its smallest
## The degrees the rival is put at (below 0 is up): near the way the stroke becomes another, and
## well clear of it.
const _EDGES := {"Water Jet": [-50.0, -52.0, -15.0], "Shadow Step": [-66.0], "Thorn Whip": [38.0]}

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
		for spell_name: String in _EDGES:
			for degrees: float in _EDGES[spell_name]:
				_aim_at(spell_name, degrees)
				var said := _chance(spell_name)
				var drawn := _share_read(spell_name)
				gut.p("level %d %s at %.0f: said %.2f, drawn %.2f" % [level, spell_name, degrees,
					said, drawn])
				assert_almost_eq(said, drawn, _spread_of(drawn), "level %d %s at %.0f" % [level,
					spell_name, degrees])


func test_the_score_weighs_the_chance_that_the_stroke_comes_out() -> void:
	_brain.set_level(BrainLevel.DEFAULT)
	_aim_at("Water Jet", _EDGES["Water Jet"][0])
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


## A rival put so that the stroke it means to draw points this way.
func _aim_at(spell_name: String, degrees: float) -> void:
	var off := 0.0
	for _try in 6:
		_rival.global_position = (_me.center() + Vector2.from_angle(deg_to_rad(degrees + off)) * NEAR
			+ _rival.global_position - _rival.center())
		_brain.picture.foes.clear()
		_brain._sense(0.1)
		_brain._sense(0.1)
		_brain.opponent = _rival
		var meant := _brain.hand.attack_stroke(spell_name, true)
		var way := BrainShapes.way_of(SpellData.spells[spell_name], meant)
		off += degrees - rad_to_deg(way.angle())


func _chance(spell_name: String) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	return _brain.hand.slips.chance_read(spell, _brain.hand.attack_stroke(spell_name, true),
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


## Three standard errors of the difference between a share of `STROKES` and one of
## `BrainSlips.HANDS` tilts, with one stroke in all of them to spare.
func _spread_of(share: float) -> float:
	return (3.0 * sqrt(share * (1.0 - share) * (1.0 / STROKES + 1.0 / BrainSlips.HANDS))
		+ 1.0 / BrainSlips.HANDS)
