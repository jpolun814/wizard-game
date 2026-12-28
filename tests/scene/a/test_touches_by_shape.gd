extends CreatureStage

## Touches that were worked out from a distance or a point are asked of the shapes (#409): each
## counts where they overlap by 2 px and not where they are 2 px clear.


func _still(node: Node) -> void:
	_lab.add_child(node)
	node.set_physics_process(false)


## A shot that is a circle of a size, at a place.
func _shot(at: Vector2, radius: float) -> Area2D:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var shot := ShapeView.area(shape)
	shot.add_to_group("shots")
	shot.position = at
	_lab.add_child(shot)
	return shot


func test_a_black_hole_swallows_a_shot_that_reaches_into_it() -> void:
	var hole := BlackHole.new()
	_still(hole)
	hole.global_position = _spot + Vector2(0.0, -400.0)
	var rim := BlackHole.SWALLOW_RADIUS
	var into := _shot(hole.global_position + Vector2(rim + 8.0, 0.0), 10.0)
	var clear := _shot(hole.global_position + Vector2(-rim - 12.0, 0.0), 10.0)
	hole._swallow_shots()
	assert_true(into.is_queued_for_deletion(), "2 px into it")
	assert_false(clear.is_queued_for_deletion(), "2 px clear of it")
	hole.free()


func test_a_blow_wears_a_boulder_and_a_wall_it_reaches_into() -> void:
	var boulder := Boulder.new()
	boulder.position = _spot + Vector2(0.0, -400.0)
	_lab.add_child(boulder)
	boulder.freeze = true
	var wall := _wall(Vector2(200.0, 0.0))
	await wait_physics_frames(40)
	var foot := Touching.box(Vector2(20.0, 20.0))
	var at := boulder.global_position + Vector2(boulder.radius + 12.0, 0.0)
	assert_false(boulder.take_blow(foot, Transform2D(0.0, at), 1.0), "2 px clear of the boulder")
	at.x -= 4.0
	assert_true(boulder.take_blow(foot, Transform2D(0.0, at), 1.0), "2 px into it")
	var face := wall.global_position + Vector2(StoneWall.thickness * 0.5, -60.0)
	at = face + Vector2(12.0, 0.0)
	assert_false(wall.take_blow(foot, Transform2D(0.0, at), 1.0), "2 px clear of the wall")
	at.x -= 4.0
	assert_true(wall.take_blow(foot, Transform2D(0.0, at), 1.0), "2 px into it")
	boulder.free()


func test_stone_before_a_blow_takes_nothing_from_what_is_drawn_behind() -> void:
	var feet := _spot + Vector2(0.0, -400.0)
	var stone := RectangleShape2D.new()
	stone.size = Vector2(10.0, 200.0)
	var holder := CollisionShape2D.new()
	holder.shape = stone
	var wall := StaticBody2D.new()
	wall.add_child(holder)
	wall.position = feet + Vector2(25.0, -40.0)
	_lab.add_child(wall)
	await wait_physics_frames(2)
	var blow := Drawn.new([PackedVector2Array([Vector2(-60.0, -40.0), Vector2(60.0, -40.0),
		Vector2(60.0, -30.0), Vector2(-60.0, -30.0)])])
	var world := _lab.get_world_2d()
	var behind := SupposedWizard.wizard_at(feet + Vector2(-60.0, 0.0))
	var past_it := SupposedWizard.wizard_at(feet + Vector2(60.0, 0.0))
	assert_true(Fist.meets(world, feet, 1.0, blow, behind), "behind the striker")
	assert_false(Fist.meets(world, feet, 1.0, blow, past_it), "beyond the stone")
	wall.free()


func test_a_shot_breaks_up_insects_when_it_meets_one() -> void:
	var swarm := InsectPlague.new()
	swarm.caster = _lab.player
	_still(swarm)
	swarm.setup("Insect Plague", _spot + Vector2(0.0, -370.0), 0.0)
	var one: Rect2 = swarm.insect_box(0, swarm._age)
	var right := -INF
	for k in swarm.insects:
		right = maxf(right, swarm.insect_box(k, swarm._age).end.x)
		one = swarm.insect_box(k, swarm._age) if swarm.insect_box(k, swarm._age).end.x >= right else one
	var at := swarm.global_position + Vector2(right, one.get_center().y)
	var shot := _shot(at + Vector2(8.0, 0.0), 6.0)
	assert_false(swarm._struck(), "2 px clear of every insect")
	shot.position.x -= 5.0
	assert_true(swarm._struck(), "into one")
	swarm.free()
