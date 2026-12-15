extends GdUnitTestSuite
## Layer: spells (the laws of harm, on the blows the real spells deal to a stand-in creature).
## Lightning: each spell made of lightning is cast at a creature standing in front of the caster, twice: once wet, once dry. The wet creature
## must take more harm from the same spell (Substances.shocked: lightning strikes a wet body harder), and the dry one must take some (the spell
## does hit). Ice: a creature that is frozen is shattered by a blow of force (Damage.shatters, SpellTargets.hurt): the blow is multiplied, the
## creature thaws; an unfrozen creature takes the blow as it is. The blow is the game's own SpellTargets.hurt, the creature is SuiteMob.
## A failing line names the spell or the law.

const SETTLE_FRAMES := 90
const WAIT_FRAMES := 60


func _lightning_spells() -> Array[String]:
	var names: Array[String] = []
	for spell_name: String in SpellData.spells:
		if (SpellData.spells[spell_name] as Spell).made_of.has("lightning"):
			names.append(spell_name)
	names.sort()
	return names


## Spark strikes only physical bodies (its shape's overlaps), and a SuiteMob has none: so Spark is judged on a real creature, by the health it
## loses. The creature is given time to rise first (Mob._spawn), so the blow is not wasted on its spawn invulnerability.
func _spark_harm(wet: bool) -> int:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	ArenaDebug.learn_every_page(arena)
	wizard.infinite_time = 0.0
	wizard.stamina = wizard.max_stamina
	var mob: Mob = load("res://scenes/mob.tscn").instantiate()
	mob.kind = "basic"
	arena.add_child(mob)
	mob.global_position = wizard.global_position + Vector2(110.0, 0.0)
	await SuiteRoom.frames(self, 120)
	mob.wet_time = 30.0 if wet else 0.0
	mob.hp = mob.max_hp
	var spell: Spell = SpellData.spells["Spark"]
	var stroke := BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), wizard.global_position + Vector2(110.0, 0.0), 1.0)
	WizardHand.ensure_caster(wizard).cast_stroke(SpellData.SCHOOL_BUTTONS[spell.school], stroke)
	await SuiteRoom.frames(self, WAIT_FRAMES)
	var harm := mob.max_hp - mob.hp
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	return harm


## One spell at one creature, wet or dry. Returns the harm the creature took.
func _harm_from(spell_name: String, wet: bool) -> int:
	var spell: Spell = SpellData.spells[spell_name]
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	ArenaDebug.learn_every_page(arena)
	wizard.infinite_time = 0.0
	wizard.stamina = wizard.max_stamina
	var mob := SuiteMob.new()
	# Each spell reaches a body at its own height: Spark strikes the ground it lands on, Jolt is a bolt at the middle of the body.
	mob.global_position = wizard.center() + Vector2(110.0, 0.0) if spell_name != "Spark" else wizard.global_position + Vector2(110.0, 0.0)
	mob.wet_time = 30.0 if wet else 0.0
	arena.add_child(mob)
	await SuiteRoom.frames(self, 2)
	var picture := GestureTemplates.preview_points(spell.gesture)
	var stroke := BrainStrokes.offset(picture, mob.global_position, 1.0)
	WizardHand.ensure_caster(wizard).cast_stroke(SpellData.SCHOOL_BUTTONS[spell.school], stroke)
	await SuiteRoom.frames(self, WAIT_FRAMES)
	var harm := mob.harm
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	return harm


func test_lightning_harms_a_wet_creature_more_than_a_dry_one() -> void:
	var problems := PackedStringArray()
	var names := _lightning_spells()
	for spell_name in names:
		print("PROGRESS lightning %s" % spell_name)  # (the runner kills a silent job after five minutes)
		var dry := 0
		var wet := 0
		if spell_name == "Spark":
			dry = await _spark_harm(false)
			wet = await _spark_harm(true)
		else:
			dry = await _harm_from(spell_name, false)
			wet = await _harm_from(spell_name, true)
		if dry <= 0:
			problems.append("%s: a dry creature in front of it took no harm (the spell did not hit it)" % spell_name)
		elif wet <= dry:
			problems.append("%s: a wet creature took %d harm, not more than the dry one's %d" % [spell_name, wet, dry])
	assert_array(problems) \
		.override_failure_message("%d of %d lightning spells broke the wet-body law:\n  %s" % [problems.size(), names.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_force_shatters_a_frozen_creature_and_thaws_it() -> void:
	# Shattering is the creature's own law (Mob.take_damage): a real basic creature, frozen and not, takes the same Earth blow (a force blow).
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var frozen: Mob = load("res://scenes/mob.tscn").instantiate()
	frozen.kind = "basic"
	var free: Mob = load("res://scenes/mob.tscn").instantiate()
	free.kind = "basic"
	arena.add_child(frozen)
	arena.add_child(free)
	frozen.global_position = arena.player.global_position + Vector2(200.0, 0.0)
	free.global_position = arena.player.global_position + Vector2(-200.0, 0.0)
	# A new creature cannot be hurt for a short while (Mob._spawn), so the test waits that out.
	await SuiteRoom.frames(self, 120)
	var problems := PackedStringArray()
	if not frozen.freeze(10.0):
		problems.append("a basic creature could not be frozen, so the shatter cannot be judged")
	var frozen_before := frozen.hp
	var free_before := free.hp
	# Earth and Air are both force; the creature resists one of them (its data), so the blow uses the other.
	var data: MobKind = load("res://data/mobs/basic.tres")
	var school := "Air" if data.resist == "Earth" else "Earth"
	frozen.take_damage(10, school)
	free.take_damage(10, school)
	var frozen_harm := frozen_before - frozen.hp
	var free_harm := free_before - free.hp
	if free_harm <= 0:
		problems.append("the unfrozen control took no harm from a force blow, so the shatter cannot be judged")
	if frozen_harm <= free_harm:
		problems.append("a force blow did %d to a frozen creature, not more than the %d it did to the unfrozen one's control" % [frozen_harm, free_harm])
	if frozen.is_frozen():
		problems.append("a force blow did not thaw the frozen creature it shattered")
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	assert_array(problems) 		.override_failure_message("%d shatter laws are not as the world says:
  %s" % [problems.size(), "
  ".join(problems)]) 		.is_empty()
