extends Node

## Fire Breath at a wall, at three distances, in the waiting room: a picture for each. The wall is a plain block for the picture only.
## `-- out=DIR` (needs a window; pass --audio-driver Dummy).

func _ready() -> void:
	var out := "user://breath_wall"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	var lab: Node = load("res://scenes/lab.tscn").instantiate()
	add_child(lab)
	for k in 30:
		await get_tree().process_frame
	var player: Wizard = lab.player
	player.ledger.learn_all()
	player.facing = 1.0
	for distance in [60.0, 120.0, 180.0]:
		var mouth := WizardShow.mouth(player)
		var wall := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		(shape.shape as RectangleShape2D).size = Vector2(16.0, 200.0)
		wall.add_child(shape)
		var block := ColorRect.new()  # (a picture-only stand-in for the wall)
		block.color = Color(0.35, 0.3, 0.3)
		block.size = Vector2(16.0, 200.0)
		block.position = Vector2(-8.0, -100.0)
		wall.add_child(block)
		wall.position = Vector2(mouth.x + distance, mouth.y)
		lab.add_child(wall)
		lab.casting.by("Fire Breath", "cone", player.global_position, 0.0, {"accuracy": 0.9, "reach": 230.0, "spread": 0.45}, player)
		for k in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out + "/breath_%d.png" % int(distance))
		for k in 150:
			await get_tree().process_frame
		wall.queue_free()
		await get_tree().process_frame
	get_tree().quit()
