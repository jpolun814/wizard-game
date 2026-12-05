extends Node

## Starts a real match whose first world is the jungle, so the performance recorder can be read in the place where the game stutters.
## It is a real match (the game's own world scene, not under tests/), so it is recorded like one a person plays: the match log, and the
## performance log in the game's perf_logs folder. Nothing is played for the person: the wizard stands where it is spawned.
## It is a scene, not a script run with -s, because a script run that way cannot see the autoloads (Sfx).
##   godot --path . tools/start_jungle_match.tscn --audio-driver Dummy -- seed=N biome=NAME   (defaults: 11, jungle; biomes: graveyard mountains jungle ashlands castle underground portals ocean sky)


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	var seed_value := 11
	var biome := "jungle"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			seed_value = int(arg.split("=")[1])
		if arg.begins_with("biome="):
			biome = arg.split("=")[1]
	var host := MatchHost.new()
	host.state.first_biome = biome
	host.state.next_seed = seed_value
	get_tree().root.add_child.call_deferred(host)
	host.go("res://scenes/world.tscn")
