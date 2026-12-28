extends TouchRows

## What is not a body (a shot, a rock, a snail) is met by an area as a body is: its own hitbox
## against the area, not its middle (#366). Each is stood 2 px into the area by its edge, its middle
## outside, and 2 px clear of it. So is a body by a golem's shaking of the ground.

const BIG := 6.0  # the radius of the thing stood there


## A thing with a hitbox of its own that notes what is done to it.
class Thing extends Area2D:
	var met := false
	var going := Vector2.ZERO

	func velocity() -> Vector2:
		return going

	func heading() -> Vector2:
		return going

	func reflect(_way: Vector2) -> void:
		met = true

	func push(_impulse: Vector2) -> void:
		met = true

	func hinder(_pace: float) -> void:
		met = true


func _thing(group: String, at: Vector2) -> Thing:
	var thing := Thing.new()
	var circle := CircleShape2D.new()
	circle.radius = BIG
	var holder := CollisionShape2D.new()
	holder.shape = circle
	thing.add_child(holder)
	thing.collision_layer = 0
	thing.collision_mask = 0
	thing.add_to_group(group)
	_still(thing)
	thing.global_position = at
	return thing


## Whether what `strike` does, from an area of this radius round `_spot` + UP, meets a thing of the
## group whose middle is `out` past the area's edge.
func _met(group: String, radius: float, strike: Callable, out: float) -> bool:
	var middle := _spot + Vector2(0.0, -900.0)
	var thing := _thing(group, middle + Vector2(radius + out, 0.0))
	strike.call(middle)
	var met := thing.met
	thing.free()
	return met


func _ask_group(what: String, group: String, radius: float, strike: Callable) -> void:
	assert_true(_met(group, radius, strike, BIG - 2.0), "%s: a %s 2 px into it" % [what, group])
	assert_false(_met(group, radius, strike, BIG + 2.0), "%s: a %s 2 px clear" % [what, group])


func test_push() -> void:
	var strike := func(middle: Vector2) -> void:
		var zone := PushZone.new()
		zone.position = middle
		_still(zone)
		zone.setup("Push", middle, 0.0)
		zone._push_everything()
		zone.free()
	for group: String in ["shots", "rocks", "snails"]:
		_ask_group("Push", group, 40.0, strike)


func test_headwind() -> void:
	var strike := func(middle: Vector2) -> void:
		var wind := Headwind.new()
		_still(wind)
		wind.global_position = middle
		wind._physics_process(1.0 / 60.0)
		wind.free()
	_ask_group("Headwind", "shots", Headwind.RADIUS, strike)


func test_an_octopus() -> void:
	var by := _wizard(Vector2.ZERO)
	# (coming at it: the octopus reads which way a thing goes)
	var middle := _spot + Vector2(0.0, -900.0)
	for row: Array in [[BIG - 2.0, true], [BIG + 2.0, false]]:
		var thing := _thing("shots", middle + Vector2(Octopus.REACH + row[0], 0.0))
		thing.going = Vector2(-100.0, 0.0)
		var octopus := Octopus.new()
		octopus.caster = by
		_still(octopus)
		octopus.global_position = middle
		octopus._swat_shots()
		# (a shot that cannot take a knock is put out)
		assert_eq(thing.is_queued_for_deletion(), row[1], "Octopus: %s px past its reach" % row[0])
		octopus.free()
		thing.free()
	by.free()


func test_a_supernova_bursting() -> void:
	var strike := func(middle: Vector2) -> void:
		var sun := Supernova.new()
		_still(sun)
		sun.global_position = middle
		sun._explode()
		sun.free()
	_ask_group("Supernova", "shots", Supernova.EXPLODE_RADIUS, strike)


func test_a_golem_shaking_the_ground() -> void:
	var golem := _wizard(Vector2.ZERO)
	for row: Array in [[-2.0, true], [2.0, false]]:
		var who := _wizard(Vector2(GolemForm.QUAKE_REACH + HALF_WIDE + row[0], 0.0))
		who.set_physics_process(true)
		await wait_physics_frames(20)  # (it stands: the ground's shaking is felt by the feet)
		who.set_physics_process(false)
		var had := who.stamina
		golem.golem._quake(golem.global_position, 1.0)
		assert_eq(who.stamina < had, row[1], "%s px past its reach" % row[0])
		who.free()
	golem.free()
