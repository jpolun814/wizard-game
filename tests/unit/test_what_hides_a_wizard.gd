extends "res://tests/support/brain_test.gd"

## What hides a wizard hides nobody whom the screen of the one looking shows plainly (#308): on
## a dedicated server whoever is hidden is not drawn at all.

const FAR := 370.0  # past what a cloud, the kelp and an eclipse leave in sight, and on the screen

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	super()


func test_an_eclipse_hides_nobody_before_its_dark_has_fallen() -> void:
	var eclipse := _eclipse_aged(0.5)
	assert_false(_hidden(_me.center() + Vector2(FAR, 0.0)), "the screen is still light")
	eclipse._age = Eclipse.DEEPEN
	await wait_physics_frames(1)
	assert_true(_hidden(_me.center() + Vector2(FAR, 0.0)), "it is dark")


func test_an_eclipse_hides_nobody_who_stands_in_a_light() -> void:
	_eclipse_aged(Eclipse.DEEPEN)
	var there := _me.center() + Vector2(Flare.LIGHT_RADIUS + 150.0, 0.0)
	assert_true(_hidden(there), "it is dark there")
	_flare_at(there)
	await wait_physics_frames(1)
	assert_false(_hidden(there), "the light shows whoever is in it")


func test_a_light_at_your_own_feet_shows_nobody_past_its_reach() -> void:
	_eclipse_aged(Eclipse.DEEPEN)
	_flare_at(_me.center())
	await wait_physics_frames(1)
	assert_true(_hidden(_me.center() + Vector2(Flare.LIGHT_RADIUS + 50.0, 0.0)))


func test_whoever_looks_out_of_a_cloud_sees_the_open_sky() -> void:
	var cloud := SkyCloud.new()
	cloud.span = Rect2(_me.center(), Vector2.ZERO).grow(2000.0)
	cloud.home = _me.center()
	_lab.add_child(cloud)
	_made.append(cloud)
	cloud.set_physics_process(false)
	cloud.global_position = _me.center()
	_only_hides_what_is_inside()


func test_whoever_looks_out_of_the_kelp_sees_the_open_water() -> void:
	var kelp := KelpPatch.new()
	kelp.bases.append(_me.global_position + Vector2(0.0, 10.0))
	_lab.add_child(kelp)
	_made.append(kelp)
	_only_hides_what_is_inside()


func _only_hides_what_is_inside() -> void:
	var out := _me.center() + Vector2(FAR, 0.0)
	assert_false(_hidden(out), "seen from inside")
	assert_true(SpellTargets.sight_blocked(_lab.get_tree(), out, _me.center(), null),
		"hidden from outside")


func _hidden(point: Vector2) -> bool:
	return SpellTargets.sight_blocked(_lab.get_tree(), _me.center(), point, _me)


func _eclipse_aged(age: float) -> Eclipse:
	var eclipse := Eclipse.new()
	_lab.add_child(eclipse)
	eclipse._age = age
	_made.append(eclipse)
	return eclipse


func _flare_at(point: Vector2) -> void:
	var flare := Flare.new()
	flare.caster = _me
	_lab.add_child(flare)
	flare.global_position = point
	_made.append(flare)
