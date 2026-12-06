extends Node

## The F1 panel can go to a world of any biome, whatever the match's seed deals: a world is built, then each biome is jumped to in turn.

var _failed := false


var _host := MatchHost.new()

func _ready() -> void:
	_host.state.hurry = 1.0
	_host.state.random_start = false
	_host.state.arrive_by_portal = false
	_host.state.next_seed = 3
	_host.state.begin(3)
	reparent(get_tree().root)
	get_tree().root.add_child.call_deferred(_host)  # the host shows the scenes, and this check stays where it is
	_host.go("res://scenes/world.tscn")
	_run()


func _run() -> void:
	for biome: String in SurfaceGen.BIOMES:
		var world: World = await _ready_world()
		world.go_to_biome(biome)
		await _next_world(world)
		var got: String = _host.state.plan()["biome"]
		_check(got == biome, "the jump to %s builds %s" % [biome, got])
	CheckEnd.quit(self, 1 if _failed else 0)


func _ready_world() -> World:
	while true:
		await get_tree().process_frame
		var scene := _host.current
		if scene is World and scene.player != null and scene.nav != null:
			return scene
	return null


func _next_world(old: World) -> World:
	while true:
		await get_tree().process_frame
		var scene := _host.current
		if scene is World and scene != old and scene.player != null and scene.nav != null:
			return scene
	return null


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	_failed = _failed or not ok
