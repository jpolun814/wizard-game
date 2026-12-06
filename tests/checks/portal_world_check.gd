extends Node

## The portal world: portals open on a rhythm, each a color of its own, and walking into one brings you out of another.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/portal_world_check.tscn

var failed := false
var _seen: Node
var out_dir := ""


var _host := MatchHost.new()

func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failed = true


func _ready() -> void:
	var seed_value := -1
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("out="):
			out_dir = argument.substr(4)
	for s in 400:
		_host.state.begin(s)
		if _host.state.biome_of(0) == "portals":
			seed_value = s
			break
	_check(seed_value >= 0, "a match can begin in the portal world (seed %d)" % seed_value)
	_host.state.random_start = false
	_host.state.arrive_by_portal = false
	_host.state.next_seed = seed_value
	call_deferred("_start")


func _start() -> void:
	reparent(get_tree().root)
	get_tree().root.add_child(_host)  # the host shows the scenes, and this check stays where it is
	_host.go("res://scenes/world.tscn")


func _process(_delta: float) -> void:
	var scene := _host.current
	if not (scene is World) or scene == _seen or scene.player == null or scene.ledgers.size() == 0 or scene.nav == null:
		return
	_seen = scene
	set_process(false)
	_run(scene)


func _run(world: World) -> void:
	for k in 6:
		await get_tree().process_frame
	var field: PortalField = world.get_children().filter(func(n: Node) -> bool: return n is PortalField).front()
	var first := field.schedule(0.0)
	_check(first.size() >= 2, "at least two open at the start (%d)" % first.size())
	var again := field.schedule(0.0)
	_check(first == again, "and the same ones open the second time you ask")
	var most := 0
	var shared := 0
	var lasts := true
	for step in 400:
		var age := step * 1.0
		var open := field.schedule(age)
		most = maxi(most, open.size())
		var seen := {}
		for portal in open:
			var tint := PortalField.tint_of(portal["id"]).to_html()
			if seen.has(tint):
				shared += 1
			seen[tint] = true
			if age - portal["born"] >= PortalField.LIFETIME or age < portal["born"]:
				lasts = false
	var reachable_always := true
	var some_in_the_air := false
	for step in 400:
		var open := field.schedule(step * 1.0)
		var grounded := false
		for portal in open:
			grounded = grounded or portal["lift"] <= PortalField.JUMPABLE
			some_in_the_air = some_in_the_air or portal["lift"] > 0.0
		reachable_always = reachable_always and (open.is_empty() or grounded)
	_check(reachable_always, "some portal that is open can always be reached from the ground, by walking or jumping")
	_check(some_in_the_air, "and some hang in the air")
	_check(shared == 0, "no two portals open together share a color (most open at once: %d)" % most)
	_check(lasts, "each stays open for three intervals and no longer")
	var sizes := {}
	for wave in range(1, 60):
		sizes[field.wave_size(wave)] = true
	_check(sizes.has(0) and sizes.has(8) and not sizes.has(9), "later waves bring none to eight")
	var sides := 0
	var all := 0
	for step in range(0, 600, int(PortalField.INTERVAL)):
		for portal in field.schedule(float(step)):
			if portal["born"] == float(step):
				all += 1
				var share: float = float(portal["column"]) / float(field.floors.size())
				if share < 0.25 or share > 0.75:
					sides += 1
	_check(all > 20 and float(sides) / all > 0.4, "they open toward the sides of the world as much as in the middle (%d of %d)" % [sides, all])
	var live := field.open_portals()
	_check(live.size() >= 2, "and the world has them standing (%d)" % live.size())
	if live.size() >= 2:
		var a: FieldPortal = live[0]
		var tints := {}
		for p in live:
			tints[p.tint.to_html()] = true
		_check(tints.size() == live.size(), "each in its own color")
		world.player.global_position = a.global_position + Vector2(0.0, Portal.RY)
		for k in 8:
			await get_tree().physics_frame
		var landed := false
		for p in live:
			if p != a and world.player.global_position.distance_to(p.global_position + Vector2(0.0, Portal.RY)) < 60.0:
				landed = true
		_check(landed, "stepping into one brings the wizard out of another")
		# Each portal leads to one portal, always the same: the pairs of a wave are joined both ways, and whoever steps into one comes out of its partner.
		var partner_of_a: FieldPortal = field.exit_of(a)
		_check(partner_of_a != null and field.exit_of(a) == partner_of_a, "a portal does not lead to the same portal each time")
		_check(partner_of_a != null and world.player.global_position.distance_to(partner_of_a.global_position + Vector2(0.0, Portal.RY)) < 60.0, "stepping into a portal brings the wizard out of its partner")
		var joined := 0
		var kept := 0
		for step in range(0, 600, int(PortalField.INTERVAL)):
			var entries := field.schedule(float(step))
			for entry in entries:
				if entry["partner"] != -1:
					kept += 1
					var other: Dictionary = entries.filter(func(e: Dictionary) -> bool: return e["id"] == entry["partner"]).front()
					_check(other["wave"] == entry["wave"] and other["id"] != entry["id"], "a portal leads to another of its own wave")
					joined += 1 if other["partner"] == entry["id"] else 0
		_check(kept > 20 and float(joined) / kept > 0.8, "pairs of portals lead to each other (%d of %d)" % [joined, kept])
		var gate: FieldPortal = live[1]
		var exit: FieldPortal = field.exit_of(gate)  # (the shot starts well to the left of it, flying right, so it truly flies in)
		world.spawn_spell("Ignite", "directional", gate.global_position + Vector2(-70.0, 0.0), 0.0, {}, world.player)
		var fired: Projectile = get_tree().get_nodes_in_group("projectiles").back()
		fired.global_position = gate.global_position + Vector2(-70.0, 0.0)
		fired.reset_physics_interpolation()
		var came_out := false
		for k in 18:
			await get_tree().physics_frame
			if is_instance_valid(fired) and exit != null and fired.global_position.distance_to(exit.global_position) < 90.0:
				came_out = true
		_check(came_out, "a shot that flies into a portal comes out of its partner")
		await get_tree().create_timer(PortalField.COOLDOWN + 0.3).timeout  # the rider's cooldown is over
		var open_now := field.open_portals().filter(func(p: FieldPortal) -> bool: return not p.is_closing() and p.remaining() > 3.0)
		if open_now.size() >= 2:
			field.stable = true  # the match is decided
			var spot: Vector2 = open_now[0].global_position + Vector2(0.0, Portal.RY)
			world.player.global_position = spot
			for k in 12:
				await get_tree().physics_frame
			_check(world.player.global_position.distance_to(spot) < 40.0, "once the match is won, a portal carries no one")
			field.stable = false
	var riders := {}
	var player := world.player
	field.carried.connect(func(body: Node2D) -> void: riders[body] = riders.get(body, 0) + 1)
	var rider: Wizard = null
	for w in get_tree().get_nodes_in_group("wizards"):
		if w != player and w.brain != null:
			rider = w
	for w in get_tree().get_nodes_in_group("wizards"):  # the others keep out of its way: with eight in one field one would fight it, or ride the same portal
		if w != player and w != rider:
			w.set_physics_process(false)
			w.global_position += Vector2(0.0, -3000.0)
	for page in get_tree().get_nodes_in_group("pages"):
		rider.brain.goals.failed(page.get_instance_id(), 1e9)  # with no page it can go for, it looks to the portals
	var grounded := field.open_portals().filter(func(p: FieldPortal) -> bool: return p.lift == 0.0)  # the AI walks to ones on the ground
	grounded.sort_custom(func(a: FieldPortal, b: FieldPortal) -> bool: return a.remaining() > b.remaining())
	var near: FieldPortal = grounded[0]  # the one with the most time left
	player.global_position += Vector2(0.0, -3000.0)  # (and the person out of its sight: a rival with spells in its book would deal with them first)
	rider.global_position = near.global_position + Vector2(-220.0, 0.0)
	rider.brain.goal = ""
	Engine.time_scale = 3.0
	await get_tree().create_timer(12.0, true, false, true).timeout
	print("rider: ", rider.brain.status())
	Engine.time_scale = 1.0
	var ai_rides := 0
	for body in riders:
		if body != player:
			ai_rides += riders[body]
	_check(ai_rides > 0, "and the AI wizards use them too (%d rides by %d wizards)" % [ai_rides, riders.size()])
	var hung := []
	Engine.time_scale = 3.0
	for k in 60:  # wait for one hung low enough to jump to, with time left to do it
		hung = field.open_portals().filter(func(p: FieldPortal) -> bool: return p.lift > 0.0 and p.lift <= PortalField.JUMPABLE and p.remaining() > 8.0)
		if not hung.is_empty():
			break
		await get_tree().create_timer(1.0, true, false, true).timeout
	Engine.time_scale = 1.0
	if not hung.is_empty():
		hung.sort_custom(func(a: FieldPortal, b: FieldPortal) -> bool: return a.lift < b.lift)  # the easiest jump
		var high: FieldPortal = hung[0]
		var lift_at := high.lift
		var before: int = riders.get(rider, 0)
		rider.global_position = high.global_position + Vector2(-220.0, -300.0)  # dropped from above, to land on whatever ground lies there
		rider.brain.goal = ""
		Engine.time_scale = 3.0
		await get_tree().create_timer(minf(high.remaining(), 12.0), true, false, true).timeout
		Engine.time_scale = 1.0
		print("jumper: ", rider.brain.status())
		_check(riders.get(rider, 0) > before, "and a wizard jumps for a portal hung in the air (lift %.0f)" % lift_at)
	if out_dir != "" and DisplayServer.get_name() != "headless" and not field.open_portals().is_empty() and is_instance_valid(world):
		world.player.global_position = field.open_portals()[0].global_position + Vector2(-120.0, 0.0)
		for k in 40:
			await get_tree().physics_frame
		DirAccess.make_dir_recursive_absolute(out_dir)
		get_viewport().get_texture().get_image().save_png(out_dir + "/portals.png")
	print("the portal world opens" if not failed else "portal world check FAILED")
	CheckEnd.quit(self, 1 if failed else 0)
