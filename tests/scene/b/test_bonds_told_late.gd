extends GutTest

## A machine that comes into a room late is told the bonds made in it: its books and bells end as
## everyone else's, without the sound of each one.

var _lab: Lab


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_lab.player.ledger = Ledger.of([])


func after_each() -> void:
	TestStage.close(_lab)


## Three bonds of the player's wizard, the first at a bell and each later one at the bell the one
## before left behind.
func _bonds() -> Array:
	var bell := FamiliarBell.new()
	bell.school = "Water"
	bell.name = "Bell"
	_lab.add_child(bell)
	var at := TestStage.floor_spot(_lab, -10)
	var made := []
	var bell_name := "Bell"
	for school: String in ["Water", "Fire", "Air"]:
		made.append({"id": "bond%d" % (made.size() + 1), "bell": bell_name,
			"wizard": String(_lab.player.name), "school": school, "at": at})
		bell_name += "_old"
	return made


func _left_bells() -> Array:
	return get_tree().get_nodes_in_group("bells").filter(func(bell: FamiliarBell) -> bool:
		return not bell.endless and not bell.is_queued_for_deletion()).map(
		func(bell: FamiliarBell) -> String: return bell.school)


func test_a_bond_seen_as_it_happens_is_heard() -> void:
	var made := _bonds()
	var before := Sfx.get_child_count()
	var one: Dictionary = made[0]
	_lab._bonded(one["id"], one["bell"], one["wizard"], one["school"], one["at"])
	assert_eq(Sfx.get_child_count(), before + 1)


func test_past_bonds_are_taken_in_silently() -> void:
	var made := _bonds()
	var before := Sfx.get_child_count()
	_lab._bonds_gone(made)
	assert_eq(Sfx.get_child_count(), before, "no sound of what is past")
	assert_eq(_lab.player.ledger.familiar, "Air")
	await wait_physics_frames(2)
	var late := _left_bells()

	TestStage.close(_lab)
	await before_each()
	for one: Dictionary in _bonds():
		_lab._bonded(one["id"], one["bell"], one["wizard"], one["school"], one["at"])
	await wait_physics_frames(2)
	assert_eq(_lab.player.ledger.familiar, "Air")
	assert_eq(late, _left_bells(), "and the same bells stand")
