class_name WorldPages
extends RefCounted

## The pages of a world: where they lie (the map's, the clusters the wizards start by, the sky's
## rising ones), the book a fallen wizard leaves, and the
## host's reminder of which still lie.
##
## A page lying on the map is sealed (`PagePickup.sealed`): the spot says where it is, not which
## page
## it is. Which page it is gets decided when someone reads it (`draw`), from the bags this world
## keeps
## of what it lays, so a reader's familiar can lean that draw toward its school. The allotment still
## decides how many pages each world lays and which unique ones are in it.

## How many tiles apart the pages of a cluster lie, and the farthest from the spawn they may lie.
const CLUSTER_GAP := 3
const CLUSTER_REACH := 30
const PAGES_TOLD_EVERY := 3.0

var world: World

# The bags of a world (filled by `lay`, emptied by `draw`): the unique pages of its open halls and
# of
# its locked rooms, and for the first world's starting piles, one bag for each kind of starter
# (attack, move, defense, heal) and the light pages that were dealt on top of those.
var open_bag: Array[String] = []
var locked_bag: Array[String] = []
var start_bags: Array = [[], [], [], []]
var light_bag: Array[String] = []

var _told := 0.0

func _init(owner: World) -> void:
	world = owner


## The spellbook of the run: only the starter spells are known, and a page for each of the others
## lies in a hall of the map.
func lay() -> void:
	# nobody starts with a spell: the pages they would have started with lie by their spawn
	world.ledgers = world.state.ledgers if world.carried else Pages.start_empty(World.WIZARDS)
	world.state.ledgers = world.ledgers
	world.player.ledger = world.ledgers[world.my_seat()]
	world.spellbook.refresh()
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + 7919  # the pages come from the seed, apart from the rest of the map
	var gate_kinds := []
	for entry in world.gates:
		if not gate_kinds.has(entry["kind"]):
			gate_kinds.append(entry["kind"])
	# What lies in a world was settled when the match began: each world has pages of its own, apart
	# from the ones the wizards were dealt.
	var allotment := world.state.page_allotment(World.WIZARDS)
	var spare: Array[String] = []
	spare.assign(allotment["spare"])
	# (the pages in the clusters count as held, for the gates' openers)
	world.copies_laid = 0
	var layout := Pages.plan(world.graph, rng,
		Pages.starting_deal(world.state.seed_base, World.WIZARDS, world.state.biome_of(0)),
		allotment["worlds"][world.state.stage], gate_kinds, spare,
		world.ledgers if world.carried else Pages.starting_deal(world.state.seed_base, World.WIZARDS,
		world.state.biome_of(0)))
	world.layout_columns = []
	world.copy_columns = []
	open_bag = []
	locked_bag = []
	for entry: Dictionary in layout:
		if entry.has("x"):
			world.layout_columns.append(entry["x"])
		if entry.get("copy", false) or entry.get("stack", false):
			world.copies_laid += 1
			if entry.has("x"):
				world.copy_columns.append(entry["x"])
		if not (entry.get("copy", false) or entry.get("stack", false) or entry.has("bottle")):
			_bag_of_entry(entry).append(entry["page"])
	# how many copies the allotment gave this world: the measurements see the ones dropped for lack
	# of a spot
	world.copies_made = 0
	for entry: String in allotment["worlds"][world.state.stage]:
		if Pages.is_copy(entry):
			world.copies_made += 1
	world.pages_laid = true
	MatchRecorder.event(world, "copies", {"laid": world.copies_laid, "made": world.copies_made})
	if world.flies():
		_lay_sky(layout)
		if not world.carried:
			_lay_clusters(layout.size())
		return
	var count := {}
	for index in layout.size():
		var entry: Dictionary = layout[index]
		var room: int = entry["room"]
		var pickup := _node_for(entry, false)
		# the same on every machine
		pickup.name = ("Bottle%d" if entry.has("bottle") else "Page%d") % index
		_seal(pickup, entry)
		# up in the castle: a column from its west end, and the floor's height in rows
		if entry.has("castle"):
			var spot: Vector2i = entry["castle"]
			var castle_at: int = entry["castle_x"]
			pickup.position = Vector2((castle_at + spot.x + 0.5) * World.TILE,
				(WorldGraph.SURFACE_ROW - spot.y) * World.TILE)
			world.add_child(pickup)
			continue
		if entry.has("x"):  # out on the surface, near the start
			var column: int = entry["x"]
			var tree := _tree_at(column)
			if not tree.is_empty():  # on the branch of a great tree
				pickup.position = Vector2(
					(column + 0.5) * World.TILE,
					world.graph.surface["floor"][column] * float(World.TILE) + 2.0
				) + JungleTree.perch(tree["size"], tree["mirror"])
				world.add_child(pickup)
				continue
			pickup.position = world.floor_under(Vector2((column + 0.5) * World.TILE,
				world.graph.surface["floor"][column] * World.TILE - 40.0))
			world.add_child(pickup)
			continue
		var spot := world.stand_at(world.markers[room])
		var k: int = count.get(room, 0)
		count[room] = k + 1
		var lie := spot + Vector2((k - 0.5) * 70.0 if k > 0 else 0.0, 0.0)
		pickup.position = world.floor_under(lie)  # on the floor, wherever the marker's tile ends
		world.add_child(pickup)
	if not world.carried:
		_lay_clusters(layout.size())


## The node a layout entry lies as: a familiar's bottle, a sky page (which falls), or a ground page.
static func _node_for(entry: Dictionary, sky: bool) -> PagePickup:
	if entry.has("bottle"):
		var bottle := FamiliarBottle.new()
		bottle.school = entry["bottle"]
		return bottle
	return FallingPage.new() if sky else PagePickup.new()


## The kind of sealed spot a layout entry is, and the page it holds: a copy or a stack draws one of
## every spell the world can use, a unique page in a locked room draws from the locked bag, and any
## other unique page from the open bag.
static func _kind_of(entry: Dictionary) -> String:
	if entry.get("stack", false):
		return "stack"
	if entry.get("copy", false):
		return "copy"
	return "open"


## The bag a unique page of a layout entry goes into (see `lay`).
func _bag_of_entry(entry: Dictionary) -> Array[String]:
	if _is_locked(entry):
		return locked_bag
	return open_bag


## True when a layout entry lies in a locked room (a room behind a lock), not out in the open.
func _is_locked(entry: Dictionary) -> bool:
	if not entry.has("room"):
		return false
	var rooms: Array = world.graph.rooms
	var id: int = entry["room"]
	if id < 0 or id >= rooms.size():
		return false
	return int(rooms[id]["lock"]) != -1


## Seals a pickup to its layout entry: it keeps no page name of its own. A stack holds three copies
## and lies fanned; the rest are one page.
func _seal(pickup: PagePickup, entry: Dictionary) -> void:
	if entry.has("bottle"):
		return  # a bottle is not a page: it is bonded, not read (see FamiliarBottle)
	pickup.sealed = _kind_of(entry)
	if pickup.sealed == "open" and _is_locked(entry):
		pickup.sealed = "locked"
	if pickup.sealed == "stack":
		pickup.count = Pages.STACK_SIZE
		pickup.fan = true
	else:
		pickup.count = 1


## The sky's pages: each starts somewhere in the air and rises through the falling wizards, round
## and round (FallingPage).
func _lay_sky(layout: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + 7933
	var box := world.fly_box()
	for index in layout.size():
		var pickup := _node_for(layout[index], true) as FallingPage
		# the same on every machine
		pickup.name = ("Bottle%d" if layout[index].has("bottle") else "Page%d") % index
		_seal(pickup, layout[index])
		pickup.rate = rng.randf_range(FallingPage.RATE_LEAST, FallingPage.RATE_MOST)
		var shown_at := rng.randf_range(box.position.y + 120.0, box.end.y - 120.0)
		pickup.home = Vector2(rng.randf_range(box.position.x + 600.0, box.end.x - 600.0),
			shown_at + PagePickup.FLOAT)
		pickup.box = box
		world.scenery.timed.append(pickup)
		world.add_child(pickup)


## In the first world, the pages each wizard would have started with lie together by their spawn,
## fanned out like cards, a short walk away on level
## ground, so nobody needs a spell to reach them. `first` numbers the pages after the ones the map
## already has. Each pile is sealed: which pages it holds is drawn when it is read (see `draw`).
func _lay_clusters(first: int) -> void:
	var places := world.places()
	var index := first
	_fill_start_bags()
	for seat in World.WIZARDS:
		if world.flies():
			var floating := FallingPage.new()  # in the sky they hang by the place, and do not drift
			floating.name = "Page%d" % index
			index += 1
			_seal_start(floating)
			floating.home = places[seat] + Vector2(180.0, PagePickup.FLOAT - 40.0)
			floating.rate = 0.0
			floating.box = world.fly_box()
			world.scenery.timed.append(floating)
			world.add_child(floating)
			continue
		# all of a wizard's first pages lie together, fanned out like cards, and one read takes them all
		var pickup := PagePickup.new()
		pickup.name = "Page%d" % index  # the same on every machine, so the host can say which was read
		index += 1
		_seal_start(pickup)
		pickup.position = _cluster_spots(places[seat], 1, CLUSTER_GAP - 1, false, true)[0]
		world.add_child(pickup)


## A starting pile is sealed "start" and lies fanned; it holds one starter of each kind, the chants,
## and in a dark first world a light (see `draw`).
func _seal_start(pickup: PagePickup) -> void:
	pickup.sealed = "start"
	pickup.fan = true
	pickup.count = Pages.EACH.size() + Pages.CHANTS.size()
	if Pages.DARK_START.has(world.state.biome_of(0)):
		pickup.count += 1


## Fills the starting bags from the starting decks of the match (the ones `Pages.starting_deal`
## gave the seats): each kind's bag holds the starter each seat was dealt of that kind, and the
## light
## bag holds the lights dealt on top of those.
func _fill_start_bags() -> void:
	var kinds := [Pages.RANGED, Pages.MOVES, Pages.DEFENCES, Pages.HEALS]
	start_bags = [[], [], [], []]
	light_bag = []
	for ledger: Ledger in Pages.starting_deal(world.state.seed_base, World.WIZARDS,
			world.state.biome_of(0)):
		for page: String in ledger.pages:
			var kind := -1
			for k in kinds.size():
				if kinds[k].has(page):
					kind = k
			if kind >= 0:
				(start_bags[kind] as Array).append(page)
			elif Pages.LIGHT_MAKERS.has(page) and not light_bag.has(page):
				light_bag.append(page)


## The pages a sealed pickup holds, drawn now by the host (`Arena.read_page`), and taken out of
## their
## bag. The dice are keyed by the match, the world's stage and the pickup, so the same read draws
## the same page on any run of the same seed. `ledger` is the reader's: a familiar leans the draw
## toward its school (see `choose`).
func draw(pickup: PagePickup, ledger: Ledger) -> Array[String]:
	var dice := Dice.at(world).of(["draw", world.state.stage, String(pickup.name)])
	var school := ledger.familiar
	var out: Array[String] = []
	match pickup.sealed:
		"open":
			out.append(_take_from(open_bag, school, dice, "open bag"))
		"locked":
			out.append(_take_from(locked_bag, school, dice, "locked bag"))
		"copy":
			out.append(_spell_for_copy(school, dice))
		"stack":
			var one := _spell_for_copy(school, dice)
			for _copy in pickup.count:
				out.append(one)
		"start":
			var starters: Array[String] = []
			for kind in start_bags.size():
				starters.append(_take_from(start_bags[kind], school, dice, "starter bag %d" % kind))
			out.append_array(starters)
			out.append_array(Pages.CHANTS)
			# a dark first world's pile needs a light, but only when none of its starters is one (33: "if
			# none of the four is in LIGHT_MAKERS")
			var has_light := starters.any(func(page: String) -> bool: return Pages.LIGHT_MAKERS.has(page))
			if Pages.DARK_START.has(_biome()) and not has_light:
				out.append(_light_for_start(school, dice))
		_:
			push_error("A sealed pickup with no kind: %s" % pickup.name)
	out.erase("")  # a bag that ran out gives nothing (reported above)
	return out


## One spell of every spell this world can use, one drawn (no page taken out: a copy is never used
## up).
func _spell_for_copy(school: String, dice: RandomNumberGenerator) -> String:
	var banned := Pages.unusable_in(_biome())
	var usable: Array[String] = []
	for name: String in SpellData.spells.keys():
		if not banned.has(name):
			usable.append(name)
	usable.sort()
	return choose(usable, school, dice.randf(), dice.randf())


## The biome this world is running. `plan()` is the one that honors a forced first biome (an AI
## tool's); `current_biome()` reads the seed alone.
func _biome() -> String:
	return world.state.plan()["biome"]


## The light a dark first world's starting pile gets when none of its starters is a light: one of
## the
## lights dealt on top of the starters, else any light this world can use.
func _light_for_start(school: String, dice: RandomNumberGenerator) -> String:
	if not light_bag.is_empty():
		return _take_from(light_bag, school, dice, "light bag")
	var banned := Pages.unusable_in(_biome())
	var usable: Array[String] = []
	for name in Pages.LIGHT_MAKERS:
		if not banned.has(name):
			usable.append(name)
	return choose(usable, school, dice.randf(), dice.randf())


## Takes one page out of a bag (by the familiar's lean) and gives it back as the draw.
func _take_from(bag: Array, school: String, dice: RandomNumberGenerator, what: String) -> String:
	var pick := choose(bag, school, dice.randf(), dice.randf())
	if pick == "":
		push_warning("%s ran out of pages in %s" % [what, world.name])
		return ""
	bag.erase(pick)
	return pick


## Picks one page from the candidates. With a familiar of `school`, a roll under Pages.FAMILIAR_ODDS
## takes one of that school's pages when the candidates have any, and any other roll takes one of
## the rest; if one side is empty the other is used. `roll` and `pick` are the dice (0 to 1), passed
## in so the lean can be tested at any roll. "" when there are no candidates.
static func choose(options: Array, school: String, roll: float, pick: float) -> String:
	if options.is_empty():
		return ""
	var own: Array = []
	var rest: Array = []
	for each: String in options:
		if school != "" and _school_of(each) == school:
			own.append(each)
		else:
			rest.append(each)
	var side: Array = rest
	if not own.is_empty() and not rest.is_empty():
		side = own if roll < Pages.FAMILIAR_ODDS else rest
	elif not own.is_empty():
		side = own
	var index := clampi(floori(pick * side.size()), 0, side.size() - 1)
	return side[index]


## The school of a spell by its name, or "" for a chant or anything with no school.
static func _school_of(page: String) -> String:
	return SpellData.spells[page].school if SpellData.spells.has(page) else ""


## Where `count` pages may lie by a spawn: on the ground a wizard can walk to without a jump,
## nearest first, a few tiles apart. A spawn with
## too little room round it gets the rest set down on the last spot, a little to one side of each
## other.
func _cluster_spots(origin: Vector2, count: int, apart := CLUSTER_GAP - 1,
		clear_of_pages := false, clear_of_bottles := false) -> Array[Vector2]:
	var feet := world.floor_under(origin - Vector2(0.0, 8.0))
	var column := floori(origin.x / World.TILE)
	var reachable: Array[Vector2] = []  # the floor at each column a wizard can walk to, nearest first
	for side in [1, -1]:
		var last := feet
		for step in range(1, CLUSTER_REACH):
			var at: int = column + step * side
			var floor_at := world.floor_under(Vector2((at + 0.5) * World.TILE, last.y - 8.0))
			if absf(floor_at.y - last.y) > World.TILE or absf(floor_at.y - feet.y) > World.TILE * 3.0:
				break  # a step too high, or a drop, ends the walk
			if world.in_rock(Vector2(floor_at.x, floor_at.y - 24.0)) or world.in_rock(Vector2(floor_at.x,
				floor_at.y - 56.0)):
				break  # a wall, or a low ceiling
			var floors: Array = world.graph.surface["floor"]
			if (
				absf(floor_at.y - floors[clampi(at, 0, floors.size() - 1)] * float(World.TILE))
				< World.TILE * 2.5
				and Pages.in_the_way(world.graph, at)
			):
				break  # a pool, a pit of mud or a thicket
			last = floor_at
			reachable.append(floor_at)
	reachable.sort_custom(func(a: Vector2,
		b: Vector2) -> bool: return absf(a.x - origin.x) < absf(b.x - origin.x))
	var out: Array[Vector2] = []
	for spot in reachable:
		var gap_ok := true
		for other in out:
			gap_ok = gap_ok and absf(other.x - spot.x) >= CLUSTER_GAP * World.TILE - 1.0
		# a familiar's bottle lies away from every page too (33_familiars.md), not only from its book; a
		# pickup of a seat does not (its spot is unchanged)
		if gap_ok and absf(spot.x - origin.x) >= apart * World.TILE \
				and (not clear_of_pages or _clear_of_pages(spot)) \
				and (not clear_of_bottles or _clear_of_bottles(spot)):
			out.append(spot)
		if out.size() == count:
			break
	# no room: the rest lie on the spots there are, or on the spawn's own floor. A bottle takes the
	# next reachable spot that is clear of pages (the search above checked each one's floor, walls and
	# pools); if there is none, the old offset is used.
	while out.size() < count:
		var found := false
		if clear_of_pages:
			for spot in reachable:
				if not out.has(spot) and absf(spot.x - origin.x) >= apart * World.TILE \
						and _clear_of_pages(spot):
					out.append(spot)
					found = true
					break
		if found:
			continue
		var base := out[out.size() % maxi(out.size(), 1)] if not out.is_empty() else feet
		out.append(base + Vector2((out.size() % 3 - 1) * 48.0, 0.0))
	return out


## True when no page of this world lies within CLUSTER_GAP tiles of `point`.
func _clear_of_pages(point: Vector2) -> bool:
	for pickup: Node in world.get_tree().get_nodes_in_group("pages"):
		if pickup.get_parent() == world and is_instance_valid(pickup) \
				and (pickup as Node2D).global_position.distance_to(point) < CLUSTER_GAP * World.TILE:
			return false
	return true


## True when no familiar bottle of this world lies within CLUSTER_GAP tiles of `point`.
func _clear_of_bottles(point: Vector2) -> bool:
	for bottle: Node in world.get_tree().get_nodes_in_group("bottles"):
		if bottle.get_parent() == world and is_instance_valid(bottle) \
				and (bottle as Node2D).global_position.distance_to(point) < CLUSTER_GAP * World.TILE:
			return false
	return true


func drop(wizard: Wizard) -> void:
	# every copy goes, so the pile raises the next reader's levels by as many as the fallen one had
	var held: Array[String] = []
	for each: String in wizard.ledger.pages:
		for _copy in wizard.ledger.copies(each):
			held.append(each)
	# on a ridge, the book lies on it; in the sky it hangs where they fell
	var spot := wizard.global_position + Vector2(0.0,
		40.0) if world.flies() else MountainRidges.on_ridge(world.get_tree(), wizard.global_position,
		world.floor_under(wizard.global_position))
	var name := "Spoils" + String(wizard.name)
	if not held.is_empty():
		lay_spoils(name, held, spot)
		Net.send(world, &"_lay_spoils", [name, held, spot])
	# the familiar's bottle lies apart from the book, so a player can take it or leave it
	# (33_familiars.md)
	var school: String = wizard.ledger.familiar
	if school != "":
		var at: Vector2
		if world.flies():
			at = spot + Vector2(FallingPage.SWAY * 3.0, 0.0)  # hung apart in the sky
		else:
			# on the floor a wizard can walk to, 3 tiles or more off, and off every page
			at = _cluster_spots(spot, 1, 3, true)[0]
		var bottle_name := "Bottle" + String(wizard.name) + "_fallen"
		MatchRecorder.event(world, "familiar", {"id": wizard.get_instance_id(), "school": "",
			"from": school,
			"x": int(at.x), "y": int(at.y)})
		lay_bottle(bottle_name, school, at, String(wizard.name))
		Net.send(world, &"_lay_bottle", [bottle_name, school, at, String(wizard.name)])


## The host says every few seconds which pages still lie, because a page read while a machine was
## still loading the world is never heard of
## there, and would lie on its screen for ever, out of reach. A machine takes off the ground any
## page that is not on the list.
func tell_left(delta: float) -> void:
	_told += delta
	if _told < PAGES_TOLD_EVERY or not Net.online():
		return
	_told = 0.0
	var names: Array[String] = []
	for pickup: PagePickup in world.get_tree().get_nodes_in_group("pages"):
		if not pickup is Mirage and not pickup.is_queued_for_deletion():
			names.append(String(pickup.name))
	Net.send(world, &"_pages_left", [names])


## The large jungle tree that stands at this column, or an empty dictionary.
func _tree_at(column: int) -> Dictionary:
	for tree: Dictionary in world.graph.surface["trees"]:
		if tree["column"] == column and tree["size"] >= 2:
			return tree
	return {}


func left(names: Array) -> void:
	for pickup: PagePickup in world.get_tree().get_nodes_in_group("pages"):
		if not pickup is Mirage and not names.has(String(pickup.name)):
			pickup.queue_free()



## A fallen wizard's familiar lies in a bottle (see drop). The fallen wizard, on every machine, has
## no
## familiar after this: its bond went with it.
func lay_bottle(bottle_name: String, school: String, spot: Vector2, wizard_name: String) -> void:
	var bottle := FamiliarBottle.new()
	bottle.school = school
	bottle.name = bottle_name
	bottle.home = spot  # it lies there (a sky bottle hangs there too: no drift)
	bottle.rate = 0.0
	bottle.position = spot
	world.add_child(bottle)
	var fallen := world.get_node_or_null(NodePath(wizard_name)) as Wizard
	if fallen != null:
		fallen.ledger.set_familiar("")
		# (this runs on every machine, so the book a client shows is refreshed too: its levels went down)
		if fallen == world.player:
			world.spellbook.refresh()


## A fallen wizard's book lies where it fell.
func lay_spoils(pickup_name: String, held: Array, spot: Vector2) -> void:
	var pickup := PagePickup.new()
	pickup.name = pickup_name
	pickup.page = held[0]
	pickup.spoils.assign(held)
	pickup.position = spot
	world.add_child(pickup)
