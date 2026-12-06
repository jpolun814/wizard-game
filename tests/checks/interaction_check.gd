extends Check
## Spells that meet each other: cold and water put fire out (a Frostbolt, a Geyser, Blizzard snow), fire bakes a Mudslide dry, lightning sets a
## plant alight, and lightning that lands in a pool shocks whoever stands in it.
##
##     godot --headless --path . --fixed-fps 60 tests/checks/interaction_check.tscn
## It prints PASS or FAIL for each meeting and exits with code 1 if any failed.



## Walks up and down.
class Pacer extends WizardBrain:
	var dir := 1.0

	func think(_delta: float) -> void:
		wizard.walk(dir * WizardBrain.WALK_SPEED)


func _ready() -> void:
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = 8
	state.hurry = 100.0
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var victim: Wizard = null  # the other one: it stands where it is put, and does only what is done to it
	for other: Wizard in SpellTargets.wizards(get_tree()):
		if other != world.player:
			victim = other
	_put_away_all_but([world.player, victim])
	victim.brain.dormant = true
	var feet: Vector2 = world.player.global_position
	var spot := feet + Vector2(0.0, -20.0)

	var wall := Firewall.new()
	world.add_child(wall)
	wall.setup("Firewall", spot + Vector2(150.0, 0.0), 0.0)
	var patch := Hazard.place(world, spot + Vector2(-150.0, 20.0), 40.0, 30.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not Elements.splash(get_tree(), spot + Vector2(900.0, 0.0), 50.0), "water far from every fire puts out nothing")
	_verdict(Elements.splash(get_tree(), wall.global_position, 50.0), "water at a Firewall puts it out")
	_verdict(Elements.splash(get_tree(), patch.global_position, 50.0), "water at burning ground puts it out")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not is_instance_valid(wall) or wall.is_queued_for_deletion(), "the Firewall is gone")
	_verdict(not is_instance_valid(patch) or patch.is_queued_for_deletion(), "the burning ground is gone")

	# The law, not the spell: a plain stand-in for water (nothing in it is a spell) puts out every kind of fire that lies in it.
	var stand_in := Node2D.new()
	stand_in.set_script(preload("res://tests/checks/water_stand_in.gd"))
	world.add_child(stand_in)
	stand_in.global_position = spot + Vector2(1200.0, 0.0)
	var wall3 := Firewall.new()
	world.add_child(wall3)
	wall3.setup("Firewall", stand_in.global_position, 0.0)
	var flare := Flare.new()
	world.add_child(flare)
	flare.global_position = stand_in.global_position + Vector2(10.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not is_instance_valid(wall3) or wall3.is_queued_for_deletion(), "water from no spell at all puts a Firewall out")
	_verdict(not is_instance_valid(flare) or flare.is_queued_for_deletion(), "and a Flare")
	stand_in.queue_free()

	var frost := IceSpear.new()
	world.add_child(frost)
	frost.setup("Frostbolt", spot + Vector2(400.0, 0.0), 0.0)
	var wall2 := Firewall.new()
	world.add_child(wall2)
	wall2.setup("Firewall", spot + Vector2(420.0, 0.0), 0.0)
	frost.global_position = wall2.global_position  # (the ground may rise or fall here)
	frost._impact_effect()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not is_instance_valid(wall2) or wall2.is_queued_for_deletion(), "a Frostbolt that lands at a Firewall puts it out")

	var mud := Mudslide.new()
	mud.width = 100.0
	world.add_child(mud)
	mud.global_position = spot + Vector2(-500.0, 0.0)
	var patch2 := Hazard.place(world, mud.global_position + Vector2(20.0, 20.0), 40.0, 30.0)
	for k in 200:
		await get_tree().physics_frame
	_verdict(not is_instance_valid(mud) or mud.is_queued_for_deletion(), "fire beside a Mudslide bakes it dry")
	if is_instance_valid(patch2):
		patch2.queue_free()

	var bramble := Bramble.new()
	var thorn_at := SpellTargets.ground_below(world.get_world_2d(), feet + Vector2(-250.0, -300.0))
	bramble.line = PackedVector2Array([thorn_at + Vector2(-40.0, 0.0), thorn_at + Vector2(40.0, 0.0)])
	world.add_child(bramble)
	await get_tree().physics_frame
	var strike := SparkStrike.new()
	world.add_child(strike)
	strike.setup("Spark", thorn_at + Vector2(0.0, -100.0), 0.0)
	for k in 30:
		await get_tree().physics_frame
	_verdict(not is_instance_valid(bramble) or bramble.is_queued_for_deletion() or bramble.is_burning(), "lightning sets a Bramble alight")

	for old in get_tree().get_nodes_in_group("flora"):
		old.queue_free()
	await get_tree().physics_frame
	var lost := []  # one thicket, and then four lying over one another: a walk through them costs the same
	for layers: int in [1, 4]:
		var thickets := []
		for k in layers:
			var thicket := Bramble.new()
			thicket.line = PackedVector2Array([feet + Vector2(-70.0, 0.0), feet + Vector2(70.0, 0.0)])
			world.add_child(thicket)
			thickets.append(thicket)
			for wait in 5:  # (not all on one beat)
				await get_tree().physics_frame
		victim.max_stamina = 200.0
		victim.stamina = 200.0
		victim.global_position = feet + Vector2(0.0, -2.0)
		var pacer := Pacer.new(victim)
		var own_brain: WizardBrain = victim.brain
		victim.brain = pacer
		for k in 120:
			pacer.dir = 1.0 if (k / 24) % 2 == 0 else -1.0
			await get_tree().physics_frame
		victim.brain = own_brain
		lost.append(200.0 - victim.max_stamina)
		for thicket: Bramble in thickets:
			thicket.queue_free()
		for wait in 40:
			await get_tree().physics_frame
	print("thorns: one thicket %.0f, four %.0f" % lost)
	_verdict(lost[0] > 0.0 and lost[1] <= lost[0] + Bramble.DAMAGE, "four thickets over one another prick a walker no more than one (%.0f and %.0f)" % lost)

	var whirl := Tornado.new()
	whirl.dice = world.state.dice.branch()
	var whirl_at := SpellTargets.ground_below(world.get_world_2d(), feet + Vector2(250.0, -300.0))
	whirl.global_position = whirl_at
	world.add_child(whirl)
	Hazard.place(world, whirl_at + Vector2(0.0, 10.0), 40.0, 8.0)
	for k in 60:
		await get_tree().physics_frame
	_verdict(whirl.ablaze, "a Tornado that stands over a fire becomes a fire whirl")

	var pond := Pond.new()
	pond.width = 240.0
	pond.depth = 100.0
	world.add_child(pond)
	pond.global_position = feet + Vector2(-120.0, -2.0)  # sunk round where the wizard stands
	var wizard: Wizard = world.player
	await get_tree().physics_frame
	await get_tree().physics_frame
	var before := wizard.stamina
	var bolt := SparkStrike.new()
	world.add_child(bolt)
	bolt.setup("Spark", feet + Vector2(0.0, -100.0), 0.0)
	for k in 30:
		await get_tree().physics_frame
	_verdict(wizard.stamina < before, "lightning that lands in a pool shocks whoever stands in it (%.0f to %.0f)" % [before, wizard.stamina])

	var drawn := Firewall.new()  # a Firewall drawn into the pond: its foot is under the water, so it goes out of itself
	world.add_child(drawn)
	drawn.setup("Firewall", pond.global_position + Vector2(100.0, 40.0), 0.0)
	drawn.global_position = pond.global_position + Vector2(100.0, 40.0)  # (setup lands it on the ground above; put it in the water)
	for k in 20:
		await get_tree().physics_frame
	_verdict(not is_instance_valid(drawn) or drawn.is_queued_for_deletion() or not drawn.is_inside_tree(), "a Firewall drawn into a pond goes out")

	var wiz: Wizard = world.player
	pond.queue_free()  # (a wizard still standing in it would hold their breath)
	await _fresh(wiz, feet)
	_verdict(wiz.haste_time < 100.0 and wiz.air_jump_time < 100.0, "before the chants are said, neither Swift Feet nor the Second Leap holds")
	wiz.ledger.settle("haste")
	wiz.ledger.settle("double_jump")
	_verdict(wiz.haste_time > 1000.0 and wiz.air_jump_time > 1000.0, "once said, Swift Feet and the Second Leap hold for good")

	_verdict(not wiz.lungs.holding(), "a wizard in the open air is not holding their breath")
	var max_before := wiz.max_stamina
	wiz.lungs.smother(true)
	_verdict(wiz.lungs.holding(), "a wizard with the air drawn out holds their breath")
	for k in 600:
		await get_tree().physics_frame
	_verdict(wiz.max_stamina < max_before, "and when the air runs out they suffocate (%.0f to %.0f)" % [max_before, wiz.max_stamina])
	wiz.lungs.smother(false)
	_verdict(not wiz.lungs.holding(), "and they breathe again when it is let back in")

	await _fresh(wiz, feet)
	world.spawn_spell("Vacuum", "positional", victim.center() + Vector2(20.0, -10.0), 0.0, {}, wiz)
	await get_tree().physics_frame
	_verdict(victim.lungs.smothered and victim.lungs.holding(), "a Vacuum drawn over someone smothers them")
	wiz.damaged.emit(5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not victim.lungs.smothered, "and lets go when its caster is hurt")
	world.spawn_spell("Vacuum", "positional", victim.center(), 0.0, {}, wiz)
	await get_tree().physics_frame
	_verdict(victim.lungs.smothered, "a Vacuum drawn again smothers them again")
	world.spawn_spell("Gust", "directional", wiz.center(), 0.0, {"length": 80.0}, wiz)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not victim.lungs.smothered, "and lets go when its caster casts something else")

	await _fresh(wiz, feet)
	var column := Updraft.new()
	column.global_position = wiz.global_position
	world.add_child(column)
	var low := wiz.global_position.y
	var high := low
	for k in 90:
		await get_tree().physics_frame
		high = minf(high, wiz.global_position.y)
	_verdict(low - high > 150.0, "an Updraft carries whoever stands in it up (%.0f px)" % (low - high))
	world.spawn_spell("Silence", "positional", wiz.center(), 0.0, {}, victim)
	await get_tree().physics_frame
	_verdict(wiz.silenced() and wiz.is_muted(), "whoever stands in a ring of Silence is silenced")
	wiz.global_position += Vector2(600.0, 0.0)
	await get_tree().physics_frame
	_verdict(not wiz.silenced(), "and is not once they have stepped out")

	await _fresh(wiz, feet)
	var seer: Wizard = world.player
	seer.ledger = Ledger.of(["Ignite"])  # (the waiting room's book holds everything; this one holds almost nothing)
	seer.ledger.learn("chant:dowsing")
	world.rituals.finished("dowsing", 1.0, false)
	await get_tree().process_frame
	var shown := get_tree().get_nodes_in_group("dowsings")
	_verdict(shown.size() == 1 and shown[0].target is PagePickup, "the Chant of Dowsing points to a page")
	if shown.size() == 1:
		var near: PagePickup = Dowsing.nearest_unread(get_tree(), seer.center(), seer.ledger)
		_verdict(near == shown[0].target, "the page it points to is the nearest one not yet read")
		for page_name: String in near.new_pages(seer.ledger):  # (a pickup may hold several pages, as the first cluster does)
			seer.ledger.learn(page_name)
		await get_tree().process_frame
		await get_tree().process_frame
		_verdict(get_tree().get_nodes_in_group("dowsings").is_empty() or get_tree().get_nodes_in_group("dowsings")[0].is_queued_for_deletion(), "and the arrow goes once that page is read")

	victim.ledger = Ledger.of(["Ignite", "Frostbolt", "Barbs", "Pebble"])  # (spells that can be cast anywhere: one of its own five may be refused where it stands, a ceiling wanted or someone to aim at)
	var fought := false
	var fled := false
	for trial in 12:
		victim.rage_time = 0.0
		victim.fear_time = 0.0
		victim.last_spell = ""
		victim.thaw()  # (whatever was done to it before: one shut in ice casts nothing, of its own accord or not)
		victim.stamina = victim.max_stamina
		var stir := FightOrFlight.new()
		stir.dice = world.state.dice.branch()
		stir.target = victim
		stir.caster = wiz
		world.add_child(stir)
		await get_tree().physics_frame
		if victim.rage_time > 0.0:
			fought = true
			for k in 90:
				await get_tree().physics_frame
			_verdict(victim.last_spell != "" or victim.stamina < victim.max_stamina, "someone made to fight casts spells of their own accord (%s)" % victim.last_spell)
		elif victim.fear_time > 0.0 and victim.afraid_of == wiz:
			fled = true
		stir.queue_free()
		if fought and fled:
			break
	_verdict(fought and fled, "Fight or Flight sends them one way or the other by chance (fought %s, fled %s)" % [fought, fled])
	await _fresh(victim, victim.global_position)
	await _fresh(wiz, feet)

	var geyser := Geyser.new()
	world.add_child(geyser)
	geyser.global_position = wiz.global_position + Vector2(-900.0, 0.0)
	for k in int((Geyser.WARNING + 0.3) * 60.0):
		await get_tree().physics_frame
	var fireball := Fireball.new()
	world.add_child(fireball)
	fireball.setup("Ignite", geyser.global_position + Vector2(0.0, -60.0), 0.0)
	fireball.global_position = geyser.global_position + Vector2(0.0, -60.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not is_instance_valid(fireball) or fireball.is_queued_for_deletion(), "a fireball that flies into a rising Geyser goes out")
	geyser.queue_free()

	wiz.fade_from_sight(5.0)
	for k in 150:  # (a wizard hurt a moment ago flashes red, then blinks while it cannot be hurt: both hide the fade, so wait until they are over, as long as the fade lasts)
		await get_tree().physics_frame
		if wiz.is_faded() and (wiz.get_node("Look") as PartsSprite).tinted().a < 0.5:
			break
	_verdict(wiz.is_faded() and (wiz.get_node("Look") as PartsSprite).tinted().a < 0.5, "Sneak leaves the wizard faint")
	wiz.fade_time = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_verdict(not wiz.is_faded() and wiz.get_node("Look").modulate.a > 0.9, "and the wizard shows again when it ends")

	var mark := HuntersMark.new()
	mark.caster = world.player
	world.add_child(mark)
	await get_tree().process_frame
	var prey: Wizard = HuntersMark.nearest_other(get_tree(), world.player.center(), world.player)
	_verdict(prey != null and mark.target == prey and prey != world.player, "Hunter's Mark points to the nearest other wizard")
	mark.queue_free()

	print("the spells meet as they should" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## Whatever the step before left is cleared away (what a spell made, and what it did to this wizard), and the wizard stands whole where the next step wants it.
func _fresh(wizard: Wizard, at: Vector2) -> void:
	for group in ["lasting", "fires", "flares", "winds", "clouds", "shots", "projectiles", "rocks"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node is Pond:
				node.queue_free()
	for k in 2:  # (what is being freed acts once more: it is gone before anyone is put in place)
		await get_tree().physics_frame
	Substances.wash(wizard)
	Substances.relieve(wizard)
	wizard.wet_time = 0.0
	wizard.max_stamina = Wizard.MAX_STAMINA
	wizard.stamina = wizard.max_stamina
	wizard.global_position = at
	wizard.velocity = Vector2.ZERO
	for k in 30:
		await get_tree().physics_frame
