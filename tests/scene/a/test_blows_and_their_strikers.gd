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
	mob.spawn_left = 0.0
	striker.adrenaline_time = 10.0
	for body: Node2D in [victim, mob]:
		var blows := _direct_blows(striker, body)
		for spell: String in blows:
			TestStage.reset_wizard(victim, _spot)
			victim.grace = 0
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
	swarm._stung[victim.get_instance_id()] = 2.0
	swarm._sting()
	assert_eq(_lost(victim), roundi(2.0 * Wizard.ADRENALINE_DEALT), "Insect Plague")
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
		victim.grace = 0
		SpellTargets.hurt(victim, 20, "Water", false, false, node)
		assert_eq(_lost(victim), 30)
		node.free()
	striker.free()
	victim.free()


## A stone is a blow of force: it breaks a wizard out of the ice, as it does a creature, once.
func test_pebble_shatters_the_frozen() -> void:
	var victim := _wizard(Vector2.ZERO)
	var mob := _mob("dummy", Vector2(200.0, 0.0))
	mob.spawn_left = 0.0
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
	mob.spawn_left = 0.0
	_shot(Fireball.new(), "Ignite", _lab.player)._on_hit(mob)
	assert_true(mob.is_burning())
	assert_eq(Substances.lighter_of(mob), _lab.player, "the fire is its caster's")
	var victim := _wizard(Vector2(200.0, 0.0))
	victim.oiled_time = 5.0
	_shot(Fireball.new(), "Ignite", _lab.player)._on_hit(victim)
	assert_almost_eq(victim.burning_time, Damage.burn_seconds_for("Ignite") * Substances.OILED_BURN,
		0.1, "lit once: the oil doubles it once")
	victim.free()


## A wet creature does not catch.
func test_ignite_leaves_a_wet_creature_unlit() -> void:
	var wet := _mob("dummy")
	wet.spawn_left = 0.0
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
	assert_eq(victim.grace, 0, "no safety from anything else")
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
	victim.grace = 0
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
		mob.spawn_left = 0.0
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
	plague._stung[victim.get_instance_id()] = 2.0
	plague._sting()
	assert_true(stats.last_striker_is_cleared(), "Insect Plague")
	assert_lt(victim.veil, 9, "it reached the veil")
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
		victim.grace = 0
		(blows_of[spell] as Callable).call()
		assert_eq(victim.veil, 0, "%s reached the veil" % spell)
		assert_true(stats.last_striker_is_cleared(), spell)
	octopus.free()
	thorns.free()
	for node: Node in [stone, swarm, plague, striker, victim]:
		node.free()


## A skeleton's blow is its master's doing: it is counted as their damage, their kill and their
## Stitch, once. One with no master does it for nobody.
func test_a_raised_skeletons_blow_is_its_masters() -> void:
	var master := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	var other := _mob("dummy", Vector2(200.0, 0.0))
	other.spawn_left = 0.0
	other.hp = 1000
	var stats := MatchStats.of(victim)
	stats.begin(master, _lab.state)
	var raised := _mob("basic", Vector2(400.0, 0.0), {"master": master, "roams": true})
	var wild := _mob("basic", Vector2(500.0, 0.0), {"roams": true})
	raised.set_physics_process(false)
	wild.set_physics_process(false)
	master.mending.begin("stitch")
	for body: Node2D in [victim, other]:
		TestStage.reset_wizard(master, _spot + Vector2(900.0, 0.0))
		master.max_stamina = 100.0
		var dealt := stats.dealt
		Blows.land(body, 10, raised)
		assert_almost_eq(stats.dealt, dealt + 10.0, 0.01, "dealt")
		assert_almost_eq(master.max_stamina, 100.0 + Mending.STITCH_PER_HIT, 0.01, "one stitch")
		assert_true(stats.last_striker_is_cleared())
		master.mending.tick(1.0)  # (the allowance of healing over time fills again)
	var before := stats.dealt
	victim.grace = 0
	Blows.land(victim, 10, wild)
	Blows.land(other, 10, wild)
	assert_almost_eq(stats.dealt, before, 0.01, "nobody's skeleton")
	victim.grace = 0
	victim.veil = 1
	victim.veil_cool = 0.0
	Blows.land(victim, 10, raised)
	assert_true(stats.last_striker_is_cleared(), "a blow turned away")
	TestStage.reset_wizard(victim, _spot)
	victim.grace = 0
	victim.veil_cool = 0.0
	victim.max_stamina = 5.0
	Blows.land(victim, 10, raised)
	assert_eq(stats.kills, 1)
	stats.begin(_lab.player, _lab.state)
	for node: Node in [master, victim]:
		node.free()


## A snail's touch is the doing of whoever sent it, and its sender's own death by it is nobody's.
func test_a_snails_touch_is_its_casters() -> void:
	var sender := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	var stats := MatchStats.of(victim)
	stats.begin(sender, _lab.state)
	var snail := InvincibleSnail.conjure(_lab, victim.center(), victim, sender, "SnailTest", true)
	snail.set_physics_process(false)
	victim.veil = 1
	victim.veil_cool = 0.0
	snail._physics_process(1.0 / 60.0)
	assert_true(stats.last_striker_is_cleared(), "a touch turned away")
	TestStage.reset_wizard(victim, _spot)
	victim.grace = 0
	victim.source_grace.clear()
	victim.veil_cool = 0.0
	snail.global_position = victim.center()
	snail._physics_process(1.0 / 60.0)
	assert_true(victim.dead)
	assert_eq(stats.kills, 1)
	assert_gt(stats.dealt, 0.0)
	var dealt := stats.dealt
	snail.global_position = sender.center()
	snail.target = sender
	snail._physics_process(1.0 / 60.0)
	assert_true(sender.dead)
	assert_eq(stats.kills, 1)
	assert_almost_eq(stats.dealt, dealt, 0.01)
	snail.free()
	stats.begin(_lab.player, _lab.state)
	for node: Node in [sender, victim]:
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


## Damage by school holds what was done to wizards as well as to creatures, and what the person has
## taken is counted by the time they fall, when their match is written down.
func test_a_blow_is_counted_with_its_school_and_before_its_victim_falls() -> void:
	var striker := _wizard(Vector2(900.0, 0.0))
	var victim := _wizard(Vector2.ZERO)
	var stats := MatchStats.of(victim)
	var me := stats.me
	var blows := _direct_blows(striker, victim)
	for spell: String in blows:
		if int(blows[spell][1]) <= 0:
			continue  # (Ignite deals its harm through burning, not on impact)
		TestStage.reset_wizard(victim, _spot)
		victim.grace = 0
		stats.me = striker
		stats.damage_by_school = {}
		(blows[spell][0] as Callable).call()
		assert_eq(stats.damage_by_school.size(), 1, spell)
	stats.me = victim
	stats.taken = 0.0
	TestStage.reset_wizard(victim, _spot)
	victim.grace = 0
	var at_the_fall := []
	victim.died.connect(func() -> void: at_the_fall.append(stats.taken))
	# (and the play log, which closes at the fall, has the blow by then)
	var recorder := MatchRecorder.new()
	recorder.arena = _lab
	_lab.add_child(recorder)
	var written: Array = recorder.recent
	written.clear()
	var logged := []
	victim.died.connect(func() -> void: logged.append_array(written.map(
		func(entry: Dictionary) -> String: return entry["type"])))
	SpellTargets.hurt(victim, 9999, "Fire", false, false, striker)
	assert_eq(at_the_fall, [Wizard.MAX_STAMINA])
	assert_has(logged, "hit")
	recorder.free()
	stats.me = me
	stats.dealt = 0.0
	stats.taken = 0.0
	stats.damage_by_school = {}
	striker.free()
	victim.free()


## One cast is one blow: whoever Spark's bolt strikes in a pool takes the bolt, made harder for
## being wet, and not the pool's shock; everyone else in that pool takes the shock.
func test_spark_in_a_pool_gives_the_struck_the_bolt_alone() -> void:
	var pool: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava:
			pool = pond
	var bed := Vector2(pool.global_position.x + pool.width * 0.25, pool.global_position.y + 80.0)
	var struck := _wizard(Vector2.ZERO)
	var beside := _wizard(Vector2.ZERO)
	struck.global_position = bed
	beside.global_position = bed + Vector2(120.0, 0.0)
	var mob := _mob("dummy")
	mob.global_position = bed
	mob.spawn_left = 0.0
	await wait_physics_frames(3)
	for wizard: Wizard in [struck, beside]:
		TestStage.reset_wizard(wizard, wizard.global_position)
		wizard.grace = 0
		wizard.source_grace.clear()
		wizard.wet_time = 5.0
	mob.wet_time = 5.0
	await wait_physics_frames(2)
	for body: Node2D in [struck, beside, mob]:
		assert_true(pool.holds(body) and pool.overlaps_body(body), "in the water")
	var hp := mob.hp
	_lab.spawn_spell("Spark", "positional", Vector2(bed.x, pool.global_position.y - 30.0), 0.0, {},
		_lab.player)
	await wait_physics_frames(8)
	var bolt := roundi(SparkStrike.DAMAGE * Substances.SHOCK)
	assert_eq(_lost(struck), bolt, "the wizard under the bolt")
	assert_eq(hp - mob.hp, bolt, "the creature under the bolt")
	assert_eq(_lost(beside), roundi(SparkStrike.SHOCK * Substances.SHOCK), "the wizard beside it")
	struck.free()
	beside.free()
	mob.free()


## Over dry ground the bolt is all there is.
func test_spark_on_dry_ground_is_the_bolt() -> void:
	var victim := _wizard(Vector2.ZERO)
	await wait_physics_frames(3)
	victim.grace = 0
	_lab.spawn_spell("Spark", "positional", _spot + Vector2(0.0, -40.0), 0.0, {}, _lab.player)
	await wait_physics_frames(8)
	assert_eq(_lost(victim), SparkStrike.DAMAGE)
	victim.free()


## Where the water has run to, Spark finds it: over a pit dug in a pool's bed, and in one dug beside
## the pool. A bolt that stops on ice finds the water under it. (Last in this file: the pool stays
## dug.)
func test_spark_follows_the_water_into_new_ground() -> void:
	var pool: Pond = null
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava:
			pool = pond
	var corner := pool.global_position
	var middle := corner.x + pool.width * 0.5
	var bed := corner.y + pool.depth - 16.0
	var swimmer := _wizard(Vector2.ZERO)
	swimmer.global_position = Vector2(corner.x + 60.0, bed)
	pool.ensure_grid()
	await wait_until(func() -> bool: return pool.grid != null, 5.0)
	assert_true(pool.freeze_span(middle - 48.0, middle + 48.0, 1.0))
	await _spark_shocks(swimmer, pool, Vector2(middle, corner.y - 40.0), "on the ice")
	for at: Array in [[Vector2(middle, bed), 48.0, 120.0, middle],
			[Vector2(corner.x - 8.0, corner.y), 96.0, 130.0, corner.x - 40.0]]:
		assert_true(_lab.terrain().dig(at[0], at[1], at[2]))
		var over := Vector2(at[3], corner.y - 40.0)
		await wait_physics_frames(2)
		var floor_now := SpellTargets.ground_below(_lab.get_world_2d(), over)
		await wait_until(func() -> bool: return pool.wet_at(floor_now - Vector2(0.0, 4.0)), 8.0,
			"water over the new floor")
		await _spark_shocks(swimmer, pool, over, "a strike at %d" % roundi(over.x))
	swimmer.free()


## Strikes over `at` and checks that the swimmer in the pool is shocked.
func _spark_shocks(swimmer: Wizard, pool: Pond, at: Vector2, what: String) -> void:
	TestStage.reset_wizard(swimmer, swimmer.global_position)
	swimmer.grace = 0
	swimmer.source_grace.clear()
	await wait_physics_frames(3)
	assert_true(pool.holds(swimmer), "in the water")
	_lab.spawn_spell("Spark", "positional", at, 0.0, {}, _lab.player)
	await wait_physics_frames(6)
	assert_gt(_lost(swimmer), 0, what)
