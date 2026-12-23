extends GutTest

## What opens in a portal world, and when, over many seeds.

const SEEDS := 60
const LAST := 60.0  # seconds of the world's age stepped through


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


func _field(seed_value: int) -> PortalField:
	var field := PortalField.new()
	field.seed_value = seed_value
	field.floors.resize(240)
	return field


func _crowded(open: Array[Dictionary]) -> int:
	var count := 0
	for a in open:
		for b in open:
			if a["wave"] > 0 and b["wave"] < a["wave"] and absf(a["x"] - b["x"]) < PortalField.SPACING:
				count += 1
	return count
