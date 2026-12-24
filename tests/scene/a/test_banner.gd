extends GutTest

const HUD_SCENE := preload("res://scenes/hud.tscn")


func test_a_second_banner_has_its_whole_time() -> void:
	var hud: Node = HUD_SCENE.instantiate()
	add_child_autofree(hud)
	hud.banner("One")
	await wait_seconds(1.5)
	hud.banner("Two", "Three")
	await wait_seconds(1.2)  # by now the first one's fade would be over
	for label: Label in hud.find_children("*", "Label", true, false):
		if label.text in ["Two", "Three"]:
			assert_eq(label.modulate.a, 1.0, label.text)
