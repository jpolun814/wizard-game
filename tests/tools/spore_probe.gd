extends Node

## Fires many Spore Puff casts from the player's wizard in a world, with random aims, spreads and reaches, and drops some
## of them into the wind halfway (Elements calls `dissipate` on a cloud a wind blows at). It reports whether the diagnostic
## in SporePuff._move_puffs ever has to speak (a puff whose position or velocity is not finite).
##   godot --path . tests/tools/spore_probe.tscn -- seed=11 biome=jungle
## Seeded, so the same casts happen every run.

var _arena: Node
var _t := 0.0
var _casts := 0
var _rng := RandomNumberGenerator.new()
var _spores: Array[SporePuff] = []


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	_rng.seed = 2026
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			state.next_seed = int(arg.split("=")[1])
		if arg.begins_with("biome="):
			state.first_biome = arg.split("=")[1]
	_arena = load("res://scenes/world.tscn").instantiate()
	_arena.state = state
	add_child(_arena)
	print("spore probe built, biome %s" % state.plan()["biome"])


func _process(delta: float) -> void:
	_t += delta
	if _t < 1.5:
		return
	if _casts < 40 and _t >= 1.5 + 0.25 * _casts:
		var spores := SporePuff.new()
		spores.dice = _arena.state.dice.branch()
		spores.caster = _arena.player
		spores.aim = _rng.randf_range(-PI, PI)
		spores.spread = _rng.randf_range(0.45, 1.3)
		spores.reach = _rng.randf_range(110.0, 230.0)
		_arena.add_child(spores)
		_spores.append(spores)
		_casts += 1
	if _casts % 3 == 0 and _casts > 0 and _rng.randi_range(0, 9) == 0 and not _spores.is_empty():
		var one := _spores[_rng.randi_range(0, _spores.size() - 1)]
		if is_instance_valid(one):
			one.dissipate()  # wind: it thins away
	if _t > 14.0:
		print("spore probe done: %d casts" % _casts)
		get_tree().quit()
