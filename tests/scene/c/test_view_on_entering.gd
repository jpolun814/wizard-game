extends GutTest

## The view is on the wizard from the first frames of a room or a world: it does not travel there,
## which would drag a stroke begun meanwhile across the world (#431).

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_the_waiting_room_opens_on_its_wizard() -> void:
	_host.go("res://scenes/lab.tscn")
	await wait_physics_frames(1)
	await _assert_view_is_there(_host.current as Arena, "the waiting room")


func test_a_duel_opens_on_its_wizard() -> void:
	_host.go("res://scenes/duel.tscn")
	await wait_physics_frames(1)
	await _assert_view_is_there(_host.current as Arena, "a duel")


func test_a_world_opens_on_its_wizard_who_falls_into_it() -> void:
	_host.state.arrive_by_portal = true
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	await _assert_view_is_there(world, "a world")


## Where the view is after two frames is where it is once everything has come to rest.
func _assert_view_is_there(arena: Arena, what: String) -> void:
	var camera: Camera2D = arena.player.get_node("Camera2D")
	await wait_process_frames(2)
	var at_once := camera.get_screen_center_position().x
	await wait_seconds(2.0)
	assert_almost_eq(at_once, camera.get_screen_center_position().x, 8.0, what)
