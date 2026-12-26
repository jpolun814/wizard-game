extends GutTest

## The wizard on the home screen hovers by the clock, not by the number of frames (#389).

const MENU_SCENE := preload("res://scenes/menu.tscn")

var _host: MatchHost
var _menu: Menu


func before_each() -> void:
	_host = MatchHost.new()
	add_child(_host)
	_menu = MENU_SCENE.instantiate()
	_menu.host = _host
	_host.current = _menu
	_host.add_child(_menu)
	_menu.set_process(false)
	await wait_process_frames(2)  # (the menu hands a button the keyboard at the end of its first frame)


func after_each() -> void:
	_host.free()


## How far below where it was laid out the wizard is, after `seconds` in `steps` frames.
func _height_after(seconds: float, steps: int) -> float:
	_menu._clock = 0.0
	_menu._lay_out()
	var laid_out := _menu._wizard.position.y
	for i in steps:
		_menu._process(seconds / steps)
	return _menu._wizard.position.y - laid_out


func test_the_same_second_ends_at_the_same_height_at_any_frame_rate() -> void:
	assert_almost_eq(_height_after(1.0, 30), _height_after(1.0, 240), 0.01)


func test_it_moves_over_nine_pixels() -> void:
	assert_almost_eq(_height_after(PI / 2.0, 100), 9.0, 0.01, "the far end")
	assert_almost_eq(_height_after(PI, 100), 0.0, 0.01, "and back")
