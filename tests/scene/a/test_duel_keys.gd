extends GutTest

const DUEL_SCENE := preload("res://scenes/duel.tscn")


func test_a_duel_hears_the_double_click_and_f1() -> void:
	var host := MatchHost.new()
	add_child(host)
	var duel: Duel = DUEL_SCENE.instantiate()
	duel.host = host
	duel.state = host.state
	host.current = duel
	host.add_child(duel)
	await wait_physics_frames(3)
	duel.player.ledger = Ledger.of(["Stone Wall"])
	await wait_seconds(2.0)  # the camera settles, and with it where the pointer is in the world
	var wall := StoneWall.new()
	wall.wall_length = 120.0
	wall.wall_texture = duel.earth_texture()
	duel.add_child(wall)
	var at := duel.get_global_mouse_position()
	wall.setup("Stone Wall", at + Vector2(0.0, 60.0), -PI * 0.5)
	await wait_seconds(1.0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = true
	duel._input(click)
	await wait_seconds(1.0)
	assert_false(is_instance_valid(wall) and wall.holds(at), "the wall is down")
	var f1 := InputEventAction.new()
	f1.action = &"debug_menu"
	f1.pressed = true
	var shown := duel.debug_panel.visible
	duel._input(f1)
	assert_ne(duel.debug_panel.visible, shown, "F1")
	duel.debug_panel.visible = false
	remove_child(host)
	host.free()
