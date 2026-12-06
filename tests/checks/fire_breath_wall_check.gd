extends Check

## Fire Breath stops at a wall: at three distances the flame is drawn only as far as the wall, and no puff gets past it.
## The lab's wall is a plain block set on the ground layer for this check alone.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/fire_breath_wall_check.tscn
## It prints PASS or FAIL for each check and exits with code 1 if any failed.


func _ready() -> void:
	var lab: Node = load("res://scenes/lab.tscn").instantiate()
	lab.state = state
	add_child(lab)
	for k in 30:
		await get_tree().physics_frame
	var player: Wizard = lab.player
	for distance in [60.0, 120.0, 180.0]:
		var mouth := player.mouth()
		var wall := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		(shape.shape as RectangleShape2D).size = Vector2(16.0, 200.0)
		wall.add_child(shape)
		wall.position = Vector2(mouth.x + distance, mouth.y)
		lab.add_child(wall)
		await get_tree().physics_frame
		var face := wall.global_position.x - 8.0
		var expected := face - mouth.x
		lab.casting.by("Fire Breath", "cone", player.global_position, 0.0, {"accuracy": 0.9, "reach": 230.0, "spread": 0.45}, player)
		var breath: FireBreath = null
		for node in get_tree().get_nodes_in_group("fires"):
			if node is FireBreath and node.caster == player:
				breath = node
		_verdict(breath != null, "a breath is cast toward a wall %d px away" % distance)
		if breath == null:
			continue
		for k in 40:
			await get_tree().physics_frame
		var drawn := breath.drawn_length()
		_verdict(absf(drawn - expected) < 2.0, "the flame is drawn to the wall at %d px (drawn %.1f, wall at %.1f)" % [distance, drawn, expected])
		var past := false
		for point in breath.flame_points():
			if point.x > face + 1.0:
				past = true
		_verdict(not past, "and no puff gets past the wall")
		while is_instance_valid(breath):
			await get_tree().physics_frame
		wall.queue_free()
		await get_tree().physics_frame
	print("the breath stops at walls" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)
