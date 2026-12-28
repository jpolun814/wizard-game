extends CreatureStage

## Lightning in a pool, as the game deals it and as the AI expects it.


func _lost(wizard: Wizard) -> int:
	return roundi(Wizard.MAX_STAMINA - wizard.max_stamina)


## What the AI expects of lightning on someone under water is what it does to them: the struck take
## the bolt or the ray alone, and the pool's shock is Spark's for whoever else is in the water
## (#373).
func test_the_ai_expects_of_lightning_in_a_pool_what_it_does() -> void:
	var pool: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava:
			pool = pond
	var bed := Vector2(pool.global_position.x + pool.width * 0.25, pool.global_position.y + 80.0)
	var struck := _wizard(Vector2.ZERO)
	var beside := _wizard(Vector2.ZERO)
	struck.global_position = bed
	beside.global_position = bed + Vector2(120.0, 0.0)
	await wait_physics_frames(3)
	var under_water := {"frozen": false, "veil": 0, "wet": true, "submerged": true, "hexed": false,
		"stone": false, "bear": false, "strength": Wizard.MAX_STAMINA}
	var casts := {
		"Spark": ["positional", Vector2(bed.x, pool.global_position.y - 30.0), 0.0],
		"Jolt": ["pointed", bed, PI * 0.5],
	}
	for spell_name: String in casts:
		for wizard: Wizard in [struck, beside]:
			TestStage.reset_wizard(wizard, wizard.global_position)
			wizard.grace = 0.0
			wizard.source_grace.clear()
			wizard.wet_time = 5.0
		# (a Jolt leaves its caster's staff, and fizzles under water: the caster hangs over them)
		if spell_name == "Jolt":
			_lab.player.global_position = bed + Vector2(0.0, -200.0)
		await wait_physics_frames(2)
		var cast: Array = casts[spell_name]
		# (the Jolt is said to leave from right over them)
		_lab.spawn_spell(spell_name, cast[0], cast[1], cast[2],
			{"gem": bed + Vector2(0.0, -200.0)}, _lab.player)
		await wait_physics_frames(8)
		var spell: Spell = SpellData.spells[spell_name]
		assert_eq(roundi(AttackModel.harm_to(spell, under_water, 150.0)), _lost(struck),
			spell_name + " on the one struck")
		if spell_name == "Spark":
			assert_eq(roundi(AttackModel.shock_to(spell, under_water)), _lost(beside),
				"the pool's shock beside it")
		else:
			assert_eq(AttackModel.shock_to(spell, under_water), 0.0, spell_name + " shocks no pool")
	struck.free()
	beside.free()
