extends Check

## Thunderstorms over the jungle (owner, 2026-12-04): the strikes of a storm come from the world's seed and the storm's number alone (the same list every time),
## average about a second apart and stay between 0.2 s and 5 s; the storm comes on in the downpour's own timetable; a strike hurts a wizard standing in the open,
## not one under a roof, and a wet wizard takes more; and each strike is a Spark (the same bolt, not a copy).
##
##     godot --headless --fixed-fps 60 --path . tests/checks/thunderstorm_check.tscn
## It prints PASS or FAIL for each thing and exits with code 1 if any failed.


func _ready() -> void:
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = 0  # a jungle first: the downpour and its storms are the jungle's
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	_put_away_all_but([world.player])  # (nobody else is being checked)
	var storms := get_tree().get_nodes_in_group("thunderstorms")
	_check(storms.size() == 1, "the jungle has one set of thunderstorms (%d)" % storms.size())
	if storms.size() != 1:
		CheckEnd.quit(self, 1)
		return
	var storm: Thunderstorm = storms[0]
	var span := float(world.gen.world_size.x * ArenaGen.TILE)

	# The same storm, from the same seed, is the same list of strikes every time, and another storm is another list.
	var first := Thunderstorm.plan_of(world.state.dice, 0, 30.0, span)
	_check(str(first) == str(Thunderstorm.plan_of(world.state.dice, 0, 30.0, span)), "storm 0 has the same %d strikes every time" % first.size())
	_check(str(first) != str(Thunderstorm.plan_of(world.state.dice, 1, 30.0, span)), "storm 1 has strikes of its own")
	var long := Thunderstorm.plan_of(world.state.dice, 7, 100000.0, span)
	var gaps := 0.0
	var least := INF
	var most := 0.0
	var last := 0.0
	for strike: Dictionary in long:
		var gap: float = strike["at"] - last
		gaps += gap
		least = minf(least, gap)
		most = maxf(most, gap)
		last = strike["at"]
	var mean := gaps / long.size()
	_check(least >= Thunderstorm.GAP_LEAST - 0.0001 and most <= Thunderstorm.GAP_MOST + 0.0001, "gaps stay between %.1f and %.1f s (least %.2f, most %.2f)" % [Thunderstorm.GAP_LEAST, Thunderstorm.GAP_MOST, least, most])
	_check(absf(mean - 0.443) < 0.02, "strikes come often: the average gap is about 0.44 s (%.3f s over %d)" % [mean, long.size()])
	# A given wizard very likely sees one: most storms have a strike within half a screen (640 px) of the middle of the world.
	var seen := 0
	for k in 40:
		for strike: Dictionary in Thunderstorm.plan_of(world.state.dice, k, 30.0, span):
			if absf(strike["x"] - span * 0.5) < 640.0:
				seen += 1
				break
	_check(seen >= 34, "most storms have a strike in view of a wizard in the middle of the world (%d of 40)" % seen)
	print("the share of storms with a strike in view: %.2f" % (seen / 40.0))
	var columns_ok := true
	for strike: Dictionary in long:
		columns_ok = columns_ok and strike["x"] >= 0.0 and strike["x"] < span
	_check(columns_ok, "every strike falls somewhere in the world's width")

	# The storms keep the downpour's timetable: none before it begins, then one from its start, and the plan is made for that storm.
	var player: Wizard = world.player
	world.stage_time = 20.0
	await _frames(3)
	_check(storm._storm_now() == -1, "no storm before the downpour begins (at 20 s)")
	world.stage_time = 30.0
	await _frames(3)
	_check(storm._storm_now() == 0 and storm._plan.size() == first.size(), "storm 0 is on at 30 s, with its %d strikes" % first.size())
	world.stage_time = 28.0 + 90.0 + 1.0
	await _frames(3)
	_check(storm._storm_now() == 1, "storm 1 is on 90 s after the first")
	world.stage_time = 28.0 + 90.0 + 40.0
	await _frames(3)
	_check(storm._storm_now() == -1, "the sky is clear again after a storm's 30 s")
	world.stage_time = 5.0  # before the downpour: its rain wets whoever it falls on, and these strikes must find a dry wizard (the rain is off)
	await _frames(3)

	# A strike hurts a wizard in the open, but not one under a roof (a roof stops the bolt, as a Spark is stopped), and a wet wizard takes more.
	# Stand the wizard in the open: a column where the first thing a strike from the sky meets is the ground they stand on, with nothing over it.
	var open := _open_column(world, storm, player.global_position)
	_check(open != Vector2.INF, "there is open ground near the wizard for the strike test")
	if open == Vector2.INF:
		CheckEnd.quit(self, 1)
		return
	player.global_position = Vector2(open.x, open.y - 60.0)
	await _frames(90)
	var feet := SpellTargets.ground_below(world.get_world_2d(), player.global_position, 4000.0)
	var x := feet.x
	_check(absf(feet.x - open.x) < 2.0, "the wizard stands on that open ground (x %.0f, y %.0f)" % [feet.x, feet.y])
	player.stamina = player.max_stamina
	var roof := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(320.0, 16.0)
	var holder := CollisionShape2D.new()
	holder.shape = shape
	roof.add_child(holder)
	roof.collision_layer = 1
	roof.position = Vector2(x, feet.y - 160.0)
	world.add_child(roof)
	await _frames(2)
	var before := player.stamina
	storm._fall(x)
	await _frames(20)
	var under_roof := before - player.stamina
	_check(under_roof <= 0.0, "under a roof the strike does not reach the wizard (lost %.1f stamina)" % under_roof)
	roof.queue_free()
	await _frames(2)
	player.stamina = player.max_stamina
	player.wet_time = 0.0
	await _frames(60)  # the grace between two blows from one source
	_check(not player.is_wet(), "the wizard is dry for the first strike")
	before = player.stamina
	storm._fall(x)
	await _frames(20)
	var dry := before - player.stamina
	_check(dry > 0.0, "in the open a strike hurts the wizard standing under it (lost %.1f stamina)" % dry)
	player.stamina = player.max_stamina
	await _frames(60)
	Substances.soak(player, 10.0)
	await _frames(2)
	_check(player.is_wet(), "the wizard is wet for the second strike")
	before = player.stamina
	storm._fall(x)
	await _frames(20)
	var wet := before - player.stamina
	_check(wet > dry, "a wet wizard takes more from a strike (dry %.1f, wet %.1f)" % [dry, wet])

	# Rain puts out a fire that it falls on: in the open during the downpour, not under a roof, and not while it is dry.
	var fire_script: Script = load("res://tests/support/test_fire.gd")
	world.stage_time = 40.0  # the downpour is on
	await _frames(3)
	# A spot near the wizard that the rain falls on: nothing (a ledge of the canopy included) overhead.
	var rained := Vector2.INF
	for k in 600:
		var column_x := x + (k if k % 2 == 0 else -k) * 16.0
		var surface := SpellTargets.ground_below(world.get_world_2d(), storm._origin_of(column_x) + Vector2(0.0, -SparkStrike.SKY), 4000.0, true)
		var at := surface + Vector2(0.0, -4.0)
		if absf(surface.y - feet.y) < 200.0 and Elements.rained_on(get_tree(), world.get_world_2d(), at):
			rained = at
			break
	_check(rained != Vector2.INF, "there is a spot near the wizard that the rain falls on (%s)" % str(rained))
	if rained == Vector2.INF:
		CheckEnd.quit(self, 1)
		return
	var open_fire := Node2D.new()
	open_fire.set_script(fire_script)
	world.add_child(open_fire)
	open_fire.global_position = rained
	var roofed := Node2D.new()
	roofed.set_script(fire_script)
	world.add_child(roofed)
	roofed.global_position = Vector2(x - 300.0, feet.y - 4.0)
	var cover := StaticBody2D.new()
	var cover_shape := RectangleShape2D.new()
	cover_shape.size = Vector2(200.0, 16.0)
	var cover_holder := CollisionShape2D.new()
	cover_holder.shape = cover_shape
	cover.add_child(cover_holder)
	cover.collision_layer = 1
	cover.position = Vector2(x - 300.0, feet.y - 160.0)
	world.add_child(cover)
	await _frames(3)
	_check(not is_instance_valid(open_fire) or open_fire.is_queued_for_deletion(), "rain puts out a fire in the open during the downpour")
	_check(is_instance_valid(roofed) and not roofed.is_queued_for_deletion(), "a fire under a roof stays lit in the rain")
	cover.queue_free()
	world.stage_time = 5.0  # dry
	await _frames(3)
	var dry_fire := Node2D.new()
	dry_fire.set_script(fire_script)
	world.add_child(dry_fire)
	dry_fire.global_position = rained
	await _frames(3)
	_check(is_instance_valid(dry_fire) and not dry_fire.is_queued_for_deletion(), "a fire in the open stays lit when it is not raining")

	print("the sky falls where the dice say" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## The landing point of a strike nearest to the wizard where nothing stands between the sky and the ground: the first thing a strike from above meets
## is the ground itself. Vector2.INF when there is none near.
func _open_column(world: World, storm: Thunderstorm, near: Vector2) -> Vector2:
	for k in 200:
		for side: float in [1.0, -1.0]:
			var x := near.x + side * k * 8.0
			var landing := SpellTargets.ground_below(world.get_world_2d(), storm._origin_of(x) + Vector2(0.0, -SparkStrike.SKY), 4000.0, true)
			var underfoot := SpellTargets.ground_below(world.get_world_2d(), landing + Vector2(0.0, -120.0), 200.0)
			if absf(landing.y - near.y) < 300.0 and absf(underfoot.y - landing.y) < 2.0:
				return landing
	return Vector2.INF


func _frames(count: int) -> void:
	for k in count:
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		_failures += 1
