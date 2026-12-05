extends Node

## A whole network match, played by two copies of the game on this computer: one hosts, the other joins. Both walk into the waiting
## room's portal, skip the cut-scene and land in the same world, where brains play the two empty seats on the host and likenesses of
## them stand on the other machine. The one who joined reads a page (the host says it may), the portal collapses into the next world for
## both at once, the one who joined falls and drops its book, and when the host is the last standing everyone goes back to the waiting
## room.
##
##     godot --headless --path . tests/checks/net_match_check.tscn -- role=host  (in the background)
##     godot --headless --path . tests/checks/net_match_check.tscn -- role=client
## Add `leave` to both for the one who joined to leave the game in the second world instead: its wizard must fall there all the same.
## Each prints what it saw, then PASS or FAIL, and exits with code 1 on a failure. Run in real time (no --fixed-fps): the two copies
## talk over the network, which keeps the clock on the wall.


func _ready() -> void:
	var driver := Driver.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			driver.out = arg.get_slice("=", 1)
		elif arg == "leave":
			driver.leave = true
	NetDriver.start(self, driver)


class Driver extends NetDriver:
	var out := ""  # a folder for pictures of what each copy sees (needs a window: leave out --headless)
	var leave := false  # the one who joined leaves the game in the second world, rather than falling there

	func _play() -> void:
		var room: Node = await _into_the_room(2)
		await _seconds(1.0)
		if role == "client":
			await _seconds(2.0)  # (the host goes to the book first, and must wait for the other)
		var world: Node = await _into_the_world(room, 1)
		await _seconds(2.0)
		_check_world(world, 0)
		if out != "":
			await _snap("world")
			if role == "host":  # the host walks to the other, so the picture shows them both
				var guest: Wizard = world.get_node(Wizard.name_for(Net.roster[1]))
				world.player.global_position = guest.global_position + Vector2(-90, 0)
			await _seconds(1.5)
			await _snap("together")
		# The one who joined reads a page, which the host must allow. Both must see it gone, and in that wizard's book.
		var page: Node2D = get_tree().get_first_node_in_group("pages")
		var page_name := String(page.name)
		var page_text: String = page.page
		var reader_name := Wizard.name_for(Net.roster[1])
		var reader: Wizard = world.get_node(reader_name)
		if role == "client":
			reader.global_position = page.global_position
			await _seconds(0.3)
			world.read_page(page, reader)
		await _seconds(2.0)
		_check(world.get_node_or_null(page_name) == null, "the page read by the one who joined is gone here")
		_check(reader.ledger.knows(page_text), "it is in that wizard's book here (%s)" % page_text)
		# A fan of starting pages is read all at once, and is gone from both machines.
		await _read_a_page(world, reader, true, "in the first world")
		# Gates cleared on the host's machine are gone from the other's too. (The brains clear gates of their own as they go, so each
		# machine's first gate may differ: the host clears every one.)
		var gates := func() -> Array:
			return world.get_children().filter(func(child: Node) -> bool: return String(child.name).begins_with("Gate") and not child.is_queued_for_deletion())
		var had: int = gates.call().size()
		if role == "host":
			for piece: Node in gates.call():
				piece.queue_free()
		await _seconds(2.0)
		_check(gates.call().is_empty(), "every gate the host cleared is gone here (%d of %d left)" % [gates.call().size(), had])
		# The collapse: the host hurries its clock; the other machine must follow the host's.
		if role == "host":
			host.state.hurry = 0.01
		var world_id := world.get_instance_id()
		await _until(func() -> bool: return host.current == null or host.current.get_instance_id() != world_id, "the world to collapse")
		var next: Node = await _scene(WORLD)
		await _until(func() -> bool: return Net.peers_here().size() == 1, "the other in the second world")
		await _seconds(2.0)
		host.state.hurry = 100.0  # no second collapse while the rest is checked
		_check(host.state.stage == 1, "in the second world of the match (stage %d)" % host.state.stage)
		_check_world(next, 1)
		if role == "host":  # the brains are put away: one that reads the fallen book before it is looked for would spoil what is checked
			for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
				if wizard.brain != null:
					wizard.set_physics_process(false)
					wizard.global_position = Vector2(-9000.0, -9000.0)
		# In the second world the books are carried over: a page read there is read, and gone, on both machines.
		await _read_a_page(next, next.get_node(reader_name), false, "in the second world")
		# The one who joined falls: its book lies where it fell, on both machines.
		var fallen: Wizard = next.get_node(reader_name)
		if role == "client" and leave:
			Net.leave()
			return
		if role == "client":
			fallen.take_damage(9999)
		await _seconds(2.0)
		_check(fallen.dead, "the one who joined has fallen, as seen here")
		_check(next.get_node_or_null("Spoils" + reader_name) != null, "its book lies where it fell")
		if out != "":
			await _snap("fallen")
		# The host beats the brains, and is the last standing: everyone goes back to the waiting room.
		if role == "host":
			for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
				if wizard.brain != null:
					wizard.take_damage(9999)
		if role == "host":
			for k in 8:  # the winner's stats come up and hold the ending until someone puts them away: nobody is here to, so the test does
				await _seconds(1.0)
				for screen: Node in get_tree().root.find_children("*", "StatsScreen", true, false):
					screen.hide()
		await _scene(WAITING_ROOM)
		_check(true, "back in the waiting room after the match")
		if leave:
			await _seconds(1.0)
			_check(Net.roster == [1], "the seat of the one who left is given up (roster %s)" % [Net.roster])
		else:
			await _until(func() -> bool: return Net.peers_here().size() == 1, "the other back in the room")

	## The same world on both machines: the seed, four seats, brains on the host and likenesses of them on the other.
	func _check_world(world: Node, stage: int) -> void:
		var wizards := get_tree().get_nodes_in_group("wizards")
		var names: Array[String] = []
		for wizard: Wizard in wizards:
			names.append(String(wizard.name))
		names.sort()
		print("%s: world %d, seed %d, wizards %s, pages %d" % [role, stage, world.seed_value, names, get_tree().get_nodes_in_group("pages").size()])
		_check(wizards.size() == World.WIZARDS or stage > 0, "every wizard in the first world (%d)" % wizards.size())
		var brains := 0
		var brain_likenesses := 0
		for wizard: Wizard in wizards:
			if wizard.brain != null:
				brains += 1
			elif not wizard.human:
				brain_likenesses += 1
		if role == "host":
			_check(brains == wizards.size() - 2 and brain_likenesses == 0, "brains play the empty seats here (%d)" % brains)
		else:
			_check(brains == 0 and brain_likenesses == wizards.size() - 2, "the brains' wizards are likenesses here (%d)" % brain_likenesses)
		_check(world.player.ledger == world.ledgers[Net.seat_of(Net.my_id())], "the player holds the ledger of their seat")

	func _snap(name: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, name, role])

	## The one who joined reads the first page (by name) of a kind: a fan of a wizard's starting pages, or a page of the map. The host must allow it, and both
	## machines must see it gone and its pages in that wizard's book. A page the book already holds is left alone: the host does not take that one.
	func _read_a_page(world: Node, reader: Wizard, fan: bool, where: String) -> void:
		var names: Array[String] = []
		for each: Node in get_tree().get_nodes_in_group("pages"):
			if each is PagePickup and not each is Mirage and each.fan == fan and each.gives(reader.ledger) and not each.is_queued_for_deletion():
				names.append(String(each.name))
		names.sort()
		if names.is_empty():
			_check(false, "there is a page to read %s" % where)
			return
		var pickup := world.get_node(names[0]) as PagePickup
		var pages: Array[String] = []
		pages.assign(pickup.spoils if not pickup.spoils.is_empty() else [pickup.page])
		if role == "client":
			reader.global_position = pickup.global_position
			await _seconds(0.3)
			world.read_page(pickup, reader)
		await _seconds(2.0)
		_check(world.get_node_or_null(names[0]) == null, "%s: the page %s is gone here" % [where, names[0]])
		var known := true
		for each: String in pages:
			known = known and reader.ledger.knows(each)
		_check(known, "%s: all of it is in that wizard's book here (%s)" % [where, ", ".join(pages)])




