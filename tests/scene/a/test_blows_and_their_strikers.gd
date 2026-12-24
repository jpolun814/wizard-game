extends CreatureStage

## A blow belongs to whoever cast it, and the world's laws have their say in it, whichever way it
## reaches the body.


## How much of their stamina a wizard has lost.
func _lost(wizard: Wizard) -> int:
	return roundi(Wizard.MAX_STAMINA - wizard.max_stamina)


func _shot(shot: Projectile, spell: String, by: Wizard) -> Projectile:
	shot.caster = by
	_lab.add_child(shot)
	shot.setup(spell, _spot + Vector2(2000.0, -2000.0), 0.0)
	return shot


## A blow of each kind that does not go through `SpellTargets.hurt`, on one body, and its harm.
func _direct_blows(by: Wizard, body: Node2D) -> Dictionary:
	var out := {}
	var shots := {"Ignite": Fireball.new(), "Frostbolt": IceSpear.new(), "Pebble": Pebble.new(),
		"Barbs": Thorn.new()}
	for spell: String in shots:
		var shot := _shot(shots[spell], spell, by)
		out[spell] = [func() -> void: shot._on_hit(body), shot.damage()]
	var stone := HailStone.new()
	stone.caster = by
	_lab.add_child(stone)
	out["Hailstorm"] = [func() -> void: stone._on_hit(body), HailStone.HARM]
	return out


func test_adrenaline_strengthens_every_shot() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	var mob := _mob("dummy", Vector2(200.0, 0.0))
	mob._spawn = 0.0
	striker.adrenaline_time = 10.0
	for body: Node2D in [victim, mob]:
		var blows := _direct_blows(striker, body)
		for spell: String in blows:
			TestStage.reset_wizard(victim, _spot)
			victim.grace = 0.0
			mob.hp = 1000
			(blows[spell][0] as Callable).call()
			var lost := _lost(victim) if body == victim else 1000 - mob.hp
			assert_eq(lost, roundi(int(blows[spell][1]) * Wizard.ADRENALINE_DEALT),
				"%s on a %s" % [spell, "wizard" if body == victim else "creature"])
	striker.free()
	victim.free()


func test_adrenaline_strengthens_stings_and_thorns() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	victim.set_collision_layer_value(3, true)
	striker.adrenaline_time = 10.0
	var swarm := InsectPlague.new()
	swarm.caster = striker
	_lab.add_child(swarm)
	swarm.setup("Insect Plague", victim.center() + Vector2(0.0, 30.0), 0.0)
	swarm.set_physics_process(false)
	await wait_physics_frames(3)
	swarm._sting()
	assert_eq(_lost(victim), roundi(InsectPlague.STING * Wizard.ADRENALINE_DEALT), "Insect Plague")
	swarm.free()
	TestStage.reset_wizard(victim, _spot)
	var thorns := Bramble.new()
	thorns.line = PackedVector2Array([_spot + Vector2(-60.0, -4.0), _spot + Vector2(60.0, -4.0)])
	_lab.add_child(thorns)
	thorns.set_meta("caster", striker)
	thorns.set_physics_process(false)
	victim.move_and_slide()
	victim.velocity = Vector2(50.0, 0.0)
	thorns._stride[victim] = Bramble.STEP
	assert_true(WizardNet.stands(victim), "it stands in the thorns")
	thorns._physics_process(1.0 / 60.0)
	assert_eq(_lost(victim), roundi(Bramble.DAMAGE * Wizard.ADRENALINE_DEALT), "Bramble")
	thorns.free()
	striker.free()
	victim.free()


## A spell that keeps no caster of its own is known by the mark its cast put on it.
func test_adrenaline_finds_the_caster_by_the_cast() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	striker.adrenaline_time = 10.0
	var sun := Supernova.new()
	var icicle := Icicle.new()  # (it has the property, which its recipe never sets)
	for node: Node in [sun, icicle]:
		node.set_meta("caster", striker)
		TestStage.reset_wizard(victim, _spot)
		victim.grace = 0.0
		SpellTargets.hurt(victim, 20, "Water", false, false, node)
		assert_eq(_lost(victim), 30)
		node.free()
	striker.free()
	victim.free()


## A stone is a blow of force: it breaks a wizard out of the ice, as it does a creature, once.
func test_pebble_shatters_the_frozen() -> void:
	var victim := _wizard(Vector2.ZERO)
	var mob := _mob("dummy", Vector2(200.0, 0.0))
	mob._spawn = 0.0
	mob.hp = 1000
	victim.freeze(4.0)
	mob.freeze(4.0)
	_shot(Pebble.new(), "Pebble", null)._on_hit(victim)
	_shot(Pebble.new(), "Pebble", null)._on_hit(mob)
	var whole := roundi(Pebble.HARM * Damage.SHATTER)
	assert_false(victim.is_frozen())
	assert_eq(_lost(victim), whole)
	assert_false(mob.is_frozen())
	assert_eq(1000 - mob.hp, whole)
	victim.free()


func test_ignite_lights_a_creature() -> void:
	var mob := _mob("dummy")
	mob._spawn = 0.0
	_shot(Fireball.new(), "Ignite", _lab.player)._on_hit(mob)
	assert_true(mob.is_burning())
	assert_eq(Substances.lighter_of(mob), _lab.player, "the fire is its caster's")
	var victim := _wizard(Vector2(200.0, 0.0))
	victim.oiled_time = 5.0
	_shot(Fireball.new(), "Ignite", _lab.player)._on_hit(victim)
	assert_almost_eq(victim.burning_time, Substances.BURN_SECONDS * Substances.OILED_BURN, 0.1,
		"lit once: the oil doubles it once")
	victim.free()


## A wet creature does not catch.
func test_ignite_leaves_a_wet_creature_unlit() -> void:
	var wet := _mob("dummy")
	wet._spawn = 0.0
	wet.wet_time = 5.0
	_shot(Fireball.new(), "Ignite", _lab.player)._on_hit(wet)
	assert_false(wet.is_burning())


## A wizard in the falling sparks is burnt as often as the spell says, and other blows land as well.
func test_sparks_burn_a_wizard_as_often_as_they_say() -> void:
	var victim := _wizard(Vector2.ZERO)
	var sparks := FireworkSparks.new()
	sparks.position = victim.center()
	_lab.add_child(sparks)
	sparks.set_physics_process(false)
	sparks._sparks = [{"pos": victim.center(), "vel": Vector2.ZERO, "age": 0.0, "cool": 0}]
	for k in 60:  # a second
		sparks._age += 1.0 / 60.0
		sparks._touch()
	var every: float = SpellData.spells["Fireworks"].strikes["every"]
	assert_almost_eq(_lost(victim), roundi(1.0 / every) * FireworkSparks.HARM, 0)
	assert_eq(victim.grace, 0.0, "no safety from anything else")
	sparks.free()
	victim.free()


## Every stone of a storm is its caster's, and so is the blow of a Shadow Step.
func test_hail_and_shadow_step_are_their_casters() -> void:
	var striker := _wizard(Vector2.ZERO)
	var victim := _wizard(Vector2(120.0, 0.0))
	var hex := Hex.new()
	hex.caster = striker
	hex.target = victim
	_lab.add_child(hex)
	var over := _spot + Vector2(0.0, -250.0)
	_lab.spawn_spell("Hailstorm", "shape", over, 0.0,
		{"line": PackedVector2Array([over + Vector2(600.0, 0.0), over + Vector2(700.0, 0.0)])}, striker)
	await wait_physics_frames(18)
	var stones := get_tree().get_nodes_in_group("shots").filter(
		func(shot: Node) -> bool: return shot is HailStone)
	assert_gt(stones.size(), 0)
	for stone: HailStone in stones:
		assert_eq(MatchStats.owner_of(stone), striker)
	victim.max_stamina = Wizard.MAX_STAMINA
	victim.grace = 0.0
	_lab.spawn_spell("Shadow Step", "step", striker.center(), 0.0, {"length": 260.0}, striker)
	assert_eq(_lost(victim), roundi(CasterSpells.STEP_DAMAGE * hex.bonus))
	hex.free()
	striker.free()
	victim.free()


## Lightning runs through the water it lands in, and not up into a pond over the place it lands.
func test_spark_shocks_only_the_pond_it_lands_in() -> void:
	var swimmer := _wizard(Vector2(0.0, -300.0))
	var above := Pond.new()
	above.width = 400.0
	above.depth = 100.0
	above.position = _spot + Vector2(-200.0, -360.0)
	_lab.add_child(above)
	await wait_physics_frames(3)
	assert_true(above.holds(swimmer) and above.overlaps_body(swimmer), "in the water")
	_lab.spawn_spell("Spark", "positional", _spot + Vector2(120.0, -20.0), 0.0, {}, _lab.player)
	await wait_physics_frames(6)
	assert_eq(_lost(swimmer), 0, "over the room it struck")
	above.free()
	var pool: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava:
			pool = pond
	swimmer.global_position = pool.global_position + Vector2(pool.width * 0.5, 80.0)
	await wait_physics_frames(3)
	TestStage.reset_wizard(swimmer, swimmer.global_position)
	var over_it := pool.global_position + Vector2(pool.width * 0.25, -30.0)  # (it lands on the bed)
	_lab.spawn_spell("Spark", "positional", over_it, 0.0, {}, _lab.player)
	await wait_physics_frames(6)
	assert_gt(_lost(swimmer), 0, "in the pool it struck")
	swimmer.free()


## A firework is a fire to everything that cares about fire: the rocket in flight, and each spark.
func test_fireworks_are_fire() -> void:
	var slick := OilSlick.new()
	slick.position = _spot + Vector2(0.0, 0.0)
	_lab.add_child(slick)
	await wait_physics_frames(2)
	var sparks := FireworkSparks.new()
	sparks.position = _spot + Vector2(0.0, -40.0)
	_lab.add_child(sparks)
	await wait_physics_frames(3)
	assert_true(FireQueries.fire_touching(get_tree(),
		Rect2(sparks.global_position - Vector2(60.0, 60.0), Vector2(120.0, 120.0))), "the sparks")
	await wait_seconds(1.0)
	assert_false(is_instance_valid(slick), "they light oil")
	sparks.free()
	var rocket := FireworkRocket.new()
	rocket.target = _spot + Vector2(400.0, -600.0)
	_lab.add_child(rocket)
	rocket.setup("Fireworks", _spot + Vector2(0.0, -600.0), 0.0)
	await wait_physics_frames(2)
	assert_true(FireQueries.fire_touching(get_tree(),
		Rect2(rocket.global_position - Vector2(4.0, 4.0), Vector2(8.0, 8.0))), "the rocket")
	rocket.free()
	for patch: Node in _lab.get_children():
		if patch is Hazard:
			patch.free()


## One wall is one blow a tick, on a creature as on a wizard, however many of its columns they are
## in.
func test_a_firewall_hurts_a_creature_once_however_many_columns() -> void:
	var between := _mob("dummy", Vector2(13.0, 0.0))  # in two of the columns
	var edge := _mob("dummy", Vector2(48.0, 0.0))  # at the end of the last one only
	for mob: Mob in [between, edge]:
		mob._spawn = 0.0
		mob.hp = 1000
	await wait_physics_frames(2)
	var cast := SpellCast.new(_lab, "Firewall", "shape", _spot, 0.0,
		{"line": PackedVector2Array([_spot + Vector2(-39.0, 0.0), _spot + Vector2(39.0, 0.0),
			_spot + Vector2(39.0, -1.0)])}, _lab.player)
	PlacedSpells.new(_lab)._firewall(cast)
	await wait_seconds(Firewall.WARN + 2.1)
	assert_lt(edge.hp, 1000)
	assert_eq(1000 - between.hp, 1000 - edge.hp)
	for node: Node in _lab.get_children():
		if node is Firewall:
			node.free()


## A blow that does not land leaves no one waiting to be credited with the next harm.
func test_a_turned_blow_leaves_no_striker_behind() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	var mob := _mob("dummy", Vector2(200.0, 0.0))  # (still arriving: nothing lands on it)
	var stats := MatchStats.of(victim)
	var blows := _direct_blows(striker, victim)
	for spell: String in blows:
		victim.veil = 1
		victim.veil_cool = 0.0
		(blows[spell][0] as Callable).call()
		assert_true(stats.last_striker_is_cleared(), "%s on a veil" % spell)
	for spell: String in _direct_blows(striker, mob):
		stats.strike(null)
		(_direct_blows(striker, mob)[spell][0] as Callable).call()
		assert_true(stats.last_striker_is_cleared(), "%s on an arriving creature" % spell)
	var stone := Lodestone.new()
	stone.caster = striker
	_lab.add_child(stone)
	stone.setup("Lodestone", victim.center(), 0.0)
	var swarm := BatSwarm.new()
	var plague := InsectPlague.new()
	for node: Node2D in [swarm, plague]:
		node.set("caster", striker)
		_lab.add_child(node)
	plague.setup("Insect Plague", victim.center() + Vector2(0.0, 30.0), 0.0)
	await wait_physics_frames(3)
	stats.strike(null)
	victim.veil = 9
	victim.veil_cool = 0.0
	plague._sting()
	assert_true(stats.last_striker_is_cleared(), "Insect Plague")
	# (the three that say who struck only through SpellTargets.hurt, and a footfall in thorns)
	var octopus := Octopus.new()
	octopus.caster = striker
	_lab.add_child(octopus)
	octopus.set_physics_process(false)
	var thorns := Bramble.new()
	thorns.line = PackedVector2Array([_spot + Vector2(-60.0, -4.0), _spot + Vector2(60.0, -4.0)])
	_lab.add_child(thorns)
	thorns.set_meta("caster", striker)
	thorns.set_physics_process(false)
	stone.set_physics_process(false)
	swarm.set_physics_process(false)
	stone.global_position = victim.center()
	swarm.global_position = victim.center()
	octopus.global_position = victim.center()
	swarm.set("_clear", true)
	stone.set("_struck", {})  # (it passed through them as it was thrown)
	stone.set("_leg", RefCounted.new())
	victim.move_and_slide()
	victim.velocity = Vector2(50.0, 0.0)
	thorns._stride[victim] = Bramble.STEP
	var blows_of := {"Lodestone": stone._strike, "Bat Swarm": swarm._gnaw,
		"Octopus": octopus._lash_bodies, "Bramble": func() -> void: thorns._physics_process(1.0 / 60.0)}
	for spell: String in blows_of:
		victim.veil = 1
		victim.veil_cool = 0.0
		victim.grace = 0.0
		(blows_of[spell] as Callable).call()
		assert_eq(victim.veil, 0, "%s reached the veil" % spell)
		assert_true(stats.last_striker_is_cleared(), spell)
	octopus.free()
	thorns.free()
	for node: Node in [stone, swarm, plague, striker, victim]:
		node.free()


## The flame that stands over a lava lake is a fire: it lights oil while it stands, and not before.
func test_a_lava_surge_is_fire_while_it_stands() -> void:
	var surge := LavaSurge.new()
	surge.width = 160.0
	surge.position = _spot + Vector2(-80.0, 0.0)
	_lab.add_child(surge)
	var box := Rect2(_spot + Vector2(-10.0, -60.0), Vector2(20.0, 20.0))
	surge.seconds = 0.5  # (bubbling)
	await wait_physics_frames(2)
	assert_false(FireQueries.fire_touching(get_tree(), box), "nothing stands yet")
	var slick := OilSlick.new()
	slick.position = _spot
	_lab.add_child(slick)
	await wait_physics_frames(2)
	assert_true(is_instance_valid(slick))
	surge.seconds = LavaSurge.BUBBLING + LavaSurge.SWELL * 0.5
	await wait_physics_frames(3)
	assert_true(FireQueries.fire_touching(get_tree(), box), "up the flame")
	assert_false(is_instance_valid(slick), "it lights the oil")
	surge.free()
	for patch: Node in _lab.get_children():
		if patch is Hazard:
			patch.free()


## Only the machine that drives a body knows what a blow took from it, and it says so once.
func test_a_blow_on_a_wizard_another_machine_drives_is_counted_when_that_machine_tells() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	victim.set_multiplayer_authority(2)
	var stats := MatchStats.of(victim)
	var me := stats.me
	var before := stats.dealt
	stats.me = striker
	SpellTargets.hurt(victim, 40, "Earth", false, false, striker)
	assert_eq(stats.dealt, before, "counted on a guess")
	stats.credit(striker, victim, 33.0, "Earth", false)
	assert_eq(stats.dealt, before + 33.0)
	for _k in 2:
		stats.credit(striker, victim, 7.0, "Earth", true)
	assert_eq(stats.kills, 1, "felled once")
	stats.me = me
	stats.dealt = before
	stats.kills = 0
	striker.free()
	victim.free()


## A raised skeleton's blow and an Immortal Snail's touch are credited to their master or caster:
## the damage dealt, and a kill. A skeleton with no master, and a snail with no caster, credit no one.
func test_a_raised_skeleton_and_a_snail_are_credited_to_their_caster() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	var stats := MatchStats.of(victim)
	var me := stats.me
	var dealt0 := stats.dealt
	var kills0 := stats.kills
	stats.me = striker
	var skeleton := _mob("dummy", Vector2(200.0, 0.0), {"master": striker})
	skeleton._spawn = 0.0
	skeleton.hp = 1000
	var creature := _mob("dummy", Vector2(260.0, 0.0))
	creature._spawn = 0.0
	creature.hp = 1000
	var orphan := _mob("dummy", Vector2(300.0, 0.0))
	orphan._spawn = 0.0
	orphan.hp = 1000
	# a raised skeleton's blow on a wizard, and on a creature
	TestStage.reset_wizard(victim, _spot)
	victim.grace = 0.0
	var before := stats.dealt
	Blows.strike_wizard(victim, 20, skeleton, "", Vector2.ZERO, 0.0)
	assert_gt(stats.dealt, before, "the skeleton's blow on a wizard is its master's")
	before = stats.dealt
	Blows.strike_creature(creature, 20, skeleton, "", Vector2.ZERO)
	assert_gt(stats.dealt, before, "the skeleton's blow on a creature is its master's")
	# a skeleton with no master credits no one
	before = stats.dealt
	Blows.strike_creature(creature, 20, orphan, "", Vector2.ZERO)
	assert_eq(stats.dealt, before, "a skeleton with no master credits no one")
	# an Immortal Snail's touch is its caster's, and a felled wizard is their kill
	TestStage.reset_wizard(victim, _spot)
	victim.grace = 0.0
	victim.veil = 0
	victim.veil_cool = 0.0
	var snail := InvincibleSnail.conjure(_lab, victim.center(), victim, striker,
		"Snail_credit_test", true)
	snail.set_physics_process(false)
	snail.global_position = victim.center()
	before = stats.kills
	snail._physics_process(1.0 / 60.0)
	assert_true(victim.dead, "the snail's touch ends the wizard it hunts")
	assert_eq(stats.kills, before + 1, "the caster is credited with the kill")
	# a snail with no caster credits no one
	TestStage.reset_wizard(victim, _spot)
	victim.grace = 0.0
	var orphan_snail := InvincibleSnail.conjure(_lab, victim.center(), victim, null,
		"Snail_orphan_test", true)
	orphan_snail.set_physics_process(false)
	orphan_snail.global_position = victim.center()
	before = stats.kills
	orphan_snail._physics_process(1.0 / 60.0)
	assert_eq(stats.kills, before, "a snail with no caster credits no one")
	orphan_snail.free()
	snail.free()
	stats.me = me
	stats.dealt = dealt0
	stats.kills = kills0
	striker.free()
	victim.free()
