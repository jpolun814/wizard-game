extends GutTest


func test_all_nine_biomes_generate_deterministically() -> void:
	var problems: Array[String] = []
	var size := Vector2i(220, MatchState.HEIGHT)
	for biome: String in SurfaceGen.BIOMES:
		var caves := SurfaceGen.has_halls(biome)
		var rng_a := RandomNumberGenerator.new()
		rng_a.seed = 4242
		var a := WorldBuilder.make(rng_a, biome, caves, size)
		var rng_b := RandomNumberGenerator.new()
		rng_b.seed = 4242
		var b := WorldBuilder.make(rng_b, biome, caves, size)

		if a["size"] != b["size"]:
			problems.append("%s: size mismatch %s vs %s" % [biome, a["size"], b["size"]])
			continue
		if a["markers"] != b["markers"]:
			problems.append("%s: markers mismatch" % biome)
		if (a["ponds"] as Array).size() != (b["ponds"] as Array).size():
			problems.append("%s: ponds count mismatch" % biome)
		if (a["gates"] as Array).size() != (b["gates"] as Array).size():
			problems.append("%s: gates count mismatch" % biome)
		if (a["markers"] as Dictionary).is_empty():
			problems.append("%s: no markers generated" % biome)
		var cells_a: TileGrid = a["cells"]
		var cells_b: TileGrid = b["cells"]
		if cells_a.data != cells_b.data:
			problems.append("%s: TileGrid cell data differs" % biome)
	assert_eq(problems.size(), 0, "World determinism failures:\n%s" % "\n".join(problems))


func test_eyes_and_brains_run_cleanly_in_lab() -> void:
	var lights := [[Vector2(100.0, 100.0), 80.0, 6400.0]]
	assert_true(Eyes.lit_by(lights, Vector2(150.0, 100.0)))
	assert_false(Eyes.lit_by(lights, Vector2(220.0, 100.0)))

	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var bot := lab.player
	bot.human = false
	WizardHand.ensure_caster(bot)
	bot.eyes.snap()
	var view := bot.eyes.rect()
	assert_gt(view.size.x, 0.0)
	assert_true(bot.eyes.on_screen(view.get_center()))
	assert_false(bot.eyes.on_screen(view.position - Vector2(500.0, 500.0)))

	bot.brain = WizardBrain.new(bot)
	bot.brain.think(1.0 / 60.0)
	bot.brain = SkyBrain.new(bot)
	bot.brain.think(1.0 / 60.0)
	assert_true(bot.global_position.is_finite())
	TestStage.close(lab)
