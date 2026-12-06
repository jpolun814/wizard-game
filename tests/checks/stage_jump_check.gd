extends Check
## The F1 panel's way to a world of the match: from the first world, jumps to the third, then back to the first, and checks each lands in
## the world of that stage with its biome.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/stage_jump_check.tscn

var _jumps := [2, 0]
var _arrived := 0
var _last: World
var _clock := 0.0


var _host := MatchHost.new()

func _ready() -> void:
	_host.state.hurry = 0.0001  # no collapse of its own
	_host.state.random_start = false
	_host.state.arrive_by_portal = false
	_host.state.next_seed = 11
	call_deferred("_start")


func _start() -> void:
	reparent(get_tree().root)
	get_tree().root.add_child(_host)  # the host shows the scenes, and this check stays where it is
	_host.go("res://scenes/world.tscn")


func _process(delta: float) -> void:
	_clock += delta
	var scene := _host.current
	if scene is World and scene != _last and scene.player != null and scene.ledgers.size() > 0 and scene.nav != null:
		_last = scene
		if _arrived > 0:
			var want: int = _jumps[_arrived - 1]
			_verdict(_host.state.stage == want, "landed in stage %d (%d)" % [want, _host.state.stage])
			_verdict(scene.graph.surface["biomes"][0]["name"] == _host.state.biome_of(want), "in its biome (%s)" % scene.graph.surface["biomes"][0]["name"])
		if _arrived == _jumps.size():
			_finish()
		else:
			scene.go_to_stage(_jumps[_arrived])
			_arrived += 1
	if _clock > 90.0:
		_verdict(false, "stuck")
		_finish()


func _finish() -> void:
	print("jumps between worlds work" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)
