extends Node
## Tool, not a test: rolls a Flaming Sphere over the mountains' hills at level 1 and at level 20, and prints how many physics
## frames it is on the floor and how far it rolls in ten seconds. Used to decide whether its floor snap (14 px) must follow
## its grown radius. Run:  godot --path . --audio-driver Dummy res://tests/tools/sphere_floor_probe.tscn

const SECONDS := 10.0


func _ready() -> void:
	run()


func run() -> void:
	for level in [1, 20]:
		var state := MatchState.new()
		state.first_biome = "mountains"
		var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
		await SuiteRoom.frames(self, 60)
		var world: World = get_tree().get_first_node_in_group(&"world") as World
		var arena: Arena = host.current
		var wizard: Wizard = arena.player
		wizard.ledger = Ledger.of(["Flaming Sphere"])
		wizard.ledger.set_test_level("Flaming Sphere", level)
		var spot := wizard.global_position + Vector2(90.0, 0.0)
		var spell: Spell = SpellData.spells["Flaming Sphere"]
		arena.spawn_spell("Flaming Sphere", spell.targeting, world.ground_below(spot + Vector2(0.0, -40.0)), 0.0, {}, wizard)
		var ball: Node2D = null
		for node in wizard.made.get("Flaming Sphere", []):
			if node is FlamingSphere:
				ball = node
		await get_tree().physics_frame
		var start_x: float = ball.global_position.x if ball != null else 0.0
		var on_floor := 0
		var frames := 0
		var lowest_gap := 0.0
		var steps := int(SECONDS * 60.0)
		for i in steps:
			await get_tree().physics_frame
			if ball == null or not is_instance_valid(ball):
				break
			frames += 1
			if ball.is_on_floor():
				on_floor += 1
		var moved := absf((ball.global_position.x if ball != null and is_instance_valid(ball) else start_x) - start_x)
		print("PROBE level %d: on the floor %d of %d frames (%.1f%%), rolled %.0f px in %.0f s, radius %.1f" % [
			level, on_floor, frames, 100.0 * on_floor / maxf(1.0, frames), moved, SECONDS, ball.radius if ball != null else -1.0])
		host.queue_free()
		await SuiteRoom.frames(self, 4)
	print("PROBE DONE")
	get_tree().quit()
