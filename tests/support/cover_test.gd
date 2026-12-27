extends "res://tests/support/brain_test.gd"

## What the tests of what covers a wizard put in the waiting room, and take out again.

const FAR := 370.0  # past what an eclipse leaves in sight, and on the screen
const NEAR := 150.0  # close by

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	super()


## Another wizard, gone with the test.
func _other_at(feet: Vector2) -> Wizard:
	var there := _wizard_at(feet)
	_made.append(there)
	return there


func _assert_hidden(there: Wizard, why: String) -> void:
	assert_false(_me.eyes.sees_wizard(there), "eyes: " + why)
	assert_false(_told(there), "server: " + why)


func _assert_shown(there: Wizard, why: String) -> void:
	assert_true(_me.eyes.sees_wizard(there), "eyes: " + why)
	assert_true(_told(there), "server: " + why)


func _told(there: Wizard) -> bool:
	var everywhere := Rect2(_me.center(), Vector2.ZERO).grow(4000.0)
	return Interest.new().shows(_me, _me.eyes, everywhere, there)


func _cloud_over(point: Vector2, storm: bool) -> SkyCloud:
	var cloud := SkyCloud.new()
	cloud.storm = storm
	cloud.span = Rect2(point, Vector2.ZERO).grow(2000.0)
	cloud.home = point
	_lab.add_child(cloud)
	_made.append(cloud)
	return cloud


func _kelp_at(foot: Vector2) -> void:
	var kelp := KelpPatch.new()
	kelp.bases.append(foot)
	_lab.add_child(kelp)
	_made.append(kelp)


## A bank of smoke drawn upward through a point, fully grown.
func _smoke_screen(middle: Vector2) -> SmokeScreen:
	var smoke := SmokeScreen.new()
	for k in 25:
		smoke.line.append(middle + Vector2(sin(k * 0.5) * 8.0, 120.0 - k * 10.0))
	_lab.add_child(smoke)
	_made.append(smoke)
	smoke.set_physics_process(false)
	smoke._age = SmokeScreen.THICKEN
	return smoke
