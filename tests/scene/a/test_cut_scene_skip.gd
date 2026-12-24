extends GutTest


class Scene:
	extends CutScene

	func _ready() -> void:
		_build_overlay()

	func _process(delta: float) -> void:
		_run_cues(delta)


func test_mashing_keys_does_not_put_the_skip_off() -> void:
	var scene := Scene.new()
	add_child_autofree(scene)
	watch_signals(scene)
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	for press in 5:  # a press every 0.2 s, closer than the 0.3 s of the fade
		scene._unhandled_input(key)
		await wait_seconds(0.2)
	assert_signal_emit_count(scene, "finished", 1)
