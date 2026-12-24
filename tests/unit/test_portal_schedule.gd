extends GutTest

## What opens in a portal world, and when, over many seeds.

const SEEDS := 60
const LAST := 60.0  # seconds of the world's age stepped through
const CLOSED := 220.0  # by this age the walls of a last world have long been at their narrowest
const WIDTH := 240  # columns of a last world


func test_a_portal_opens_when_it_is_born_and_keeps_its_partner() -> void:
	var late := 0
	var changed := 0
	var crowded := 0
	for seed_value in SEEDS:
		var field := _field(seed_value)
		var seen := {}
		for step in int(LAST * 4.0):
			var age := step * 0.25
			var open := field.schedule(age)
			for portal in open:
				var id: int = portal["id"]
				if not seen.has(id):
					seen[id] = portal["partner"]
					late += 1 if age - portal["born"] > 0.25 else 0
				elif seen[id] != portal["partner"]:
					seen[id] = portal["partner"]
					changed += 1
			crowded += _crowded(open)
		field.free()
	assert_eq(late, 0, "portals that appeared part way through their life")
	assert_eq(changed, 0, "open portals whose partner changed")
	assert_eq(crowded, 0, "open portals too near an older one")


func test_a_machine_that_joins_late_sees_the_same_portals() -> void:
	for seed_value in SEEDS:
		var stepped := _field(seed_value)
		for step in 200:
			stepped.schedule(step * 0.25)
		var fresh := _field(seed_value)
		assert_eq(fresh.schedule(49.75), stepped.schedule(49.75), "seed %d" % seed_value)
		stepped.free()
		fresh.free()


func test_no_portal_is_past_a_closing_wall_while_it_is_open() -> void:
	var walls := _walls()
	var past := {}  # [seed, portal id] -> true
	for seed_value in SEEDS:
		var field := _field(seed_value, walls)
		# the walls only close, so a portal is nearest them at the moment it shuts
		for wave in int(CLOSED / PortalField.INTERVAL):
			for portal in field.schedule(wave * PortalField.INTERVAL):
				walls.set("_age", portal["born"] + PortalField.LIFETIME)
				if (portal["x"] < walls.safe_left() + ClosingWalls.MARGIN
						or portal["x"] > walls.safe_right() - ClosingWalls.MARGIN):
					past[[seed_value, portal["id"]]] = true
		field.free()
	assert_eq(past.size(), 0, "portals open past a wall")


func test_the_walls_change_nothing_before_they_move() -> void:
	var walls := _walls()
	for seed_value in SEEDS:
		var walled := _field(seed_value, walls)
		var free := _field(seed_value)
		# every wave that has closed by the time the walls move
		var last_wave := int((ClosingWalls.GRACE - PortalField.LIFETIME) / PortalField.INTERVAL)
		for wave in last_wave + 1:
			var age := wave * PortalField.INTERVAL
			assert_eq(walled.schedule(age), free.schedule(age), "seed %d" % seed_value)
		walled.free()
		free.free()


func test_portals_still_open_in_pairs_between_the_narrowest_walls() -> void:
	var walls := _walls()
	var opened := 0
	var mutual := 0
	for seed_value in SEEDS:
		var field := _field(seed_value, walls)
		for step in 40:
			var open := field.schedule(CLOSED + step * PortalField.INTERVAL)
			opened += open.size()
			var by_id := {}
			for portal in open:
				by_id[portal["id"]] = portal
			for portal in open:
				if portal["partner"] >= 0:
					assert_true(by_id.has(portal["partner"]), "the partner is not open")
					mutual += 1 if by_id[portal["partner"]]["partner"] == portal["id"] else 0
		field.free()
	assert_gt(opened, SEEDS * 40 * 2, "hardly any portals open between the walls")
	assert_gt(mutual, opened / 2, "hardly any lead both ways")


## The walls of a last world, on their own: no world is built.
func _walls() -> ClosingWalls:
	var world: World = autofree(World.new())
	# (the nodes an arena makes for itself wait to be added until it is in the tree)
	for property in world.get_property_list():
		var held: Variant = world.get(property["name"])
		if held is Node and (held as Node).get_parent() == null:
			autofree(held)
	world.gen.world_size = Vector2i(WIDTH, MatchState.HEIGHT)
	var walls := ClosingWalls.new()
	walls.state = MatchState.new()
	world.add_child(walls)
	return walls


func _field(seed_value: int, walls: ClosingWalls = null) -> PortalField:
	var field := PortalField.new()
	field.seed_value = seed_value
	field.floors.resize(WIDTH)
	field.margin = SurfaceGen.MARGIN + 12
	field.set("walls", walls)
	return field


func _crowded(open: Array[Dictionary]) -> int:
	var count := 0
	for a in open:
		for b in open:
			if a["wave"] > 0 and b["wave"] < a["wave"] and absf(a["x"] - b["x"]) < PortalField.SPACING:
				count += 1
	return count
