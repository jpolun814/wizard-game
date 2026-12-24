extends CreatureStage

## What a cure takes off a body goes, with all it did to them.


func _curse_and_cut(victim: Wizard, by: Wizard) -> void:
	for node: Node2D in [Hemorrhage.new(), Hex.new()]:
		node.set("target", victim)
		if node is Hex:
			node.set("caster", by)
		_lab.add_child(node)


func test_closed_wound_steadies_the_hand() -> void:
	var victim := _wizard(Vector2.ZERO)
	var hand := WizardHand.ensure_caster(victim)
	var cures := {"Bathe": Substances.wash, "a rest": Substances.relieve}
	for cure: String in cures:
		_curse_and_cut(victim, _lab.player)
		await wait_physics_frames(2)
		assert_eq(hand.tremor, Hemorrhage.TREMOR)
		(cures[cure] as Callable).call(victim)
		await wait_physics_frames(2)
		assert_eq(hand.tremor, 0.0, cure)
	victim.free()


## Two wizards may cut and curse the same one: a wash takes it all off, a rest every wound, and a
## wound still open goes on shaking the hand when another closes.
func test_every_wound_and_curse_goes() -> void:
	var tree := get_tree()
	var victim := _wizard(Vector2.ZERO)
	var hand := WizardHand.ensure_caster(victim)
	for k in 2:
		_curse_and_cut(victim, _lab.player)
	await wait_physics_frames(2)
	Hemorrhage.on(tree, victim).queue_free()
	await wait_physics_frames(2)
	assert_eq(hand.tremor, Hemorrhage.TREMOR, "one is still open")
	_curse_and_cut(victim, _lab.player)
	Substances.relieve(victim)
	await wait_physics_frames(2)
	assert_null(Hemorrhage.on(tree, victim))
	assert_not_null(Hex.on(tree, victim), "a rest lifts no curse")
	_curse_and_cut(victim, _lab.player)
	Substances.wash(victim)
	await wait_physics_frames(2)
	assert_null(Hemorrhage.on(tree, victim))
	assert_null(Hex.on(tree, victim))
	victim.free()


## A fit of casting ends with the cure that takes the confusion off.
func test_a_cure_ends_the_casting_of_fight_or_flight() -> void:
	var victim := _wizard(Vector2.ZERO)
	var frenzy: FightOrFlight = null
	for throw: int in 20:  # (the throw of the dice that fights)
		var dice := RandomNumberGenerator.new()
		dice.seed = throw
		if dice.randf() < 0.5:
			frenzy = FightOrFlight.new()
			dice.seed = throw
			frenzy.dice = dice
			break
	frenzy.target = victim
	_lab.add_child(frenzy)
	await wait_physics_frames(2)
	assert_gt(victim.rage_time, 0.0)
	Substances.wash(victim)
	var stamina := victim.stamina
	await wait_seconds(3.0)
	assert_eq(victim.stamina, stamina, "nothing more is cast or paid for")
	assert_false(is_instance_valid(frenzy), "it is over")


## In a network game every machine has a curse, a wound and a snail of its own from the cast. Each
## has the same name everywhere, and goes at the word of the machine that drives its victim.
func test_a_cure_elsewhere_ends_what_was_cast_on_them_here() -> void:
	var caster := _wizard(Vector2(-60.0, 0.0))
	caster.name = "Someone"
	var victim := _wizard(Vector2(60.0, 0.0))
	victim.set_multiplayer_authority(2)
	var kinds := {"Hex": "Hex", "Hemorrhage": "Hemorrhage", "Immortal Snail": "Snail"}
	for spell: String in kinds:
		var cast := SpellCast.new(_lab, spell, "positional", victim.center(), 0.0,
			{"number": 7}, caster)
		(AimedSpells.new(_lab).recipes()[spell] as Callable).call(cast)
		var ill := _lab.get_node_or_null(kinds[spell] + "_Someone_7")
		assert_not_null(ill, spell)
		assert_eq(ill.get_multiplayer_authority(), 2, spell)
		ill.call(&"heard", [])
		await wait_seconds(0.8)
		assert_false(is_instance_valid(ill), spell)
	caster.free()
	victim.free()
