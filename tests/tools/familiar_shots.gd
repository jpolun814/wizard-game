extends Node
## Tool, not a test: pictures of the familiars for the owner to look at (docs/handoff/33b_familiars_build.md step 9).
## `lab` mode: the seven bottles in their row in the spell lab. `world` mode: the person's wizard bonded with school=
## (Fire, Water, Air, Earth, Flora, Shadow or Blood) in biome=  (default underground), and the familiar beside it.
## Saves a window screenshot to out=DIR. Needs a window: no --headless.
## Run:  godot --path . --audio-driver Dummy res://tests/tools/familiar_shots.tscn -- out=DIR mode=lab
##       godot --path . --audio-driver Dummy res://tests/tools/familiar_shots.tscn -- out=DIR mode=world school=Air biome=underground

func _ready() -> void:
	var args := {"out": "", "mode": "lab", "school": "Fire", "biome": "underground"}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() == 2 and args.has(parts[0]):
			args[parts[0]] = parts[1]
	run(args)


func run(args: Dictionary) -> void:
	if args["mode"] == "lab":
		await _lab(args["out"])
	else:
		await _world(args["out"], args["school"], args["biome"])
	get_tree().quit()


func _lab(out: String) -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, 30)
	var arena: Arena = host.current
	# stand the wizard just left of the row of bottles, so the row and the wizard are in the picture
	var row := Vector2.ZERO
	var count := 0
	for node: Node in get_tree().get_nodes_in_group("bottles"):
		if node.get_parent() == arena:
			row += (node as Node2D).global_position
			count += 1
	if count > 0:
		arena.player.global_position = row / count + Vector2(-220.0, 0.0)
	await SuiteRoom.frames(self, 90)
	get_viewport().get_texture().get_image().save_png("%s/lab_bottles.png" % out)
	print("SHOT lab bottles (%d)" % count)


func _world(out: String, school: String, biome: String) -> void:
	var state := MatchState.new()
	state.first_biome = biome
	state.next_seed = 1
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := host.current as World
	var wizard: Wizard = world.player
	wizard.ledger.set_familiar(school)
	Familiar.keep(wizard)
	await SuiteRoom.frames(self, 90)
	get_viewport().get_texture().get_image().save_png("%s/familiar_%s_%s.png" % [out, school, biome])
	print("SHOT familiar %s in %s" % [school, biome])
