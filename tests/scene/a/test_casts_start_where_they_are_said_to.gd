extends "res://tests/support/brain_test.gd"

## What a spell's data says it leaves (`Spell.leaves`) is where the thing its cast makes begins, so
## that what an AI wizard reckons before a cast is what the cast does (#427).


func before_each() -> void:
	_lab.player.set_physics_process(false)
	await super()
	_me.ledger = Ledger.complete()
	WizardShow.animate(_me, 0.0)


## Where the thing a cast has made begins.
func _began(made: Node) -> Vector2:
	if made is ThornWhip:
		return made.get("_from")
	if made is WaterJet or made is FireBreath or made is SporePuff:
		return made.get("_mouth")
	return (made as Node2D).global_position


## Casts it along `aim` as the game does, and gives where its first thing began.
func _cast(spell: String, aim: float) -> Vector2:
	var info := {"gem": WizardShow.launch_tip(_me), "spread": 0.3, "reach": 300.0, "length": 100.0,
		"line": PackedVector2Array([_me.center(), _me.center() + Vector2(200.0, -100.0)])}
	_me.made.erase(spell)
	_lab.spawn_spell(spell, SpellData.spells[spell].targeting, _me.center()
		+ Vector2(200.0, -100.0), aim, info, _me)
	var things: Array = _me.made[spell]
	assert_false(things.is_empty(), "%s made nothing" % spell)
	if things.is_empty():
		return Vector2.INF
	var at := _began(things[0])
	for thing: Node in things:
		thing.free()
	return at


func _ask_every_spell(where: String) -> void:
	var told := 0
	for spell: String in SpellData.spells:
		var data: Spell = SpellData.spells[spell]
		if data.leaves == "body":
			continue
		for aim: float in [0.0, PI, -PI * 0.5, PI * 0.25]:
			for facing: float in [1.0, -1.0]:
				_me.facing = facing
				var said := SpellCast.start_ahead(data, _me, aim)
				var began := _cast(spell, aim)
				assert_almost_eq(began, said, Vector2(0.01, 0.01),
					"%s, %s, aim %.2f, facing %d" % [spell, where, aim, facing])
				told += 1
	assert_gt(told, 0)


func test_in_the_open() -> void:
	_ask_every_spell("in the open")


func test_with_someone_at_arms_length() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(36.0, 0.0))
	await wait_physics_frames(2)
	_ask_every_spell("someone ahead")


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
