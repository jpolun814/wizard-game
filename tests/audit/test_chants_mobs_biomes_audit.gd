extends GutTest


func test_all_chants_valid_and_unique() -> void:
	var problems: Array[String] = []
	var seen_texts := {}
	for id: String in RitualInput.RITUALS:
		var data: Dictionary = RitualInput.RITUALS[id]
		var chant_name := String(data.get("name", ""))
		var text := String(data.get("text", ""))
		var kind := String(data.get("kind", ""))
		if chant_name == "":
			problems.append("chant %s: empty name" % id)
		if text == "":
			problems.append("chant %s: empty text" % id)
		elif seen_texts.has(text):
			problems.append("chant %s duplicates text of %s" % [id, seen_texts[text]])
		else:
			seen_texts[text] = id
		if kind != "ritual" and kind != "toggle":
			problems.append("chant %s: invalid kind '%s'" % [id, kind])
	for mend_id: String in Mending.CHANTS:
		if not RitualInput.RITUALS.has(mend_id):
			problems.append("Mending.CHANTS entry '%s' missing from RITUALS" % mend_id)
	assert_eq(RitualInput.LEVEL_WORDS.size(), 9)
	var lvl_set := {}
	for word: String in RitualInput.LEVEL_WORDS:
		if lvl_set.has(word):
			problems.append("duplicate LEVEL_WORDS entry '%s'" % word)
		lvl_set[word] = true
	assert_eq(problems.size(), 0, "Chant audit failed:\n%s" % "\n".join(problems))


func test_all_mobs_valid() -> void:
	var mob_dir := "res://data/mobs"
	var files := DirAccess.get_files_at(mob_dir)
	var count := 0
	var problems: Array[String] = []
	for file in files:
		if not file.ends_with(".tres"):
			continue
		count += 1
		var path := mob_dir.path_join(file)
		var mob: MobKind = ResourceLoader.load(path) as MobKind
		if mob == null:
			problems.append("%s: failed to load as MobKind" % path)
			continue
		if mob.id == "":
			problems.append("%s: empty id" % path)
		if mob.display_name == "":
			problems.append("%s: empty display_name" % path)
		if mob.role == "":
			problems.append("%s: empty role" % path)
		if mob.hp <= 0:
			problems.append("%s: hp must be > 0 (got %d)" % [path, mob.hp])
	assert_gt(count, 0, "Expected mob definitions in data/mobs")
	assert_eq(problems.size(), 0, "Mob audit failed:\n%s" % "\n".join(problems))


func test_all_biomes_and_backdrops_valid() -> void:
	assert_eq(SurfaceGen.BIOMES.size(), 9)
	var problems: Array[String] = []
	for biome: String in SurfaceGen.BIOMES:
		if not SurfaceGen.LOOKS.has(biome):
			problems.append("biome %s missing from SurfaceGen.LOOKS" % biome)
			continue
		var look: Dictionary = SurfaceGen.LOOKS[biome]
		for field: String in ["title", "tiles", "backdrop"]:
			if String(look.get(field, "")) == "":
				problems.append("biome %s missing look.%s" % [biome, field])
		var backdrop := String(look.get("backdrop", ""))
		if backdrop != "" and not Backdrop.PLACES.has(backdrop):
			problems.append("biome %s backdrop '%s' missing from Backdrop.PLACES" % [
				biome, backdrop
			])
	assert_eq(problems.size(), 0, "Biome audit failed:\n%s" % "\n".join(problems))


func test_status_bubbles_and_familiars_complete() -> void:
	var problems: Array[String] = []
	for status: String in StatusBubbles.ORDER:
		if not StatusBubbles.NAMES.has(status):
			problems.append("status '%s' missing NAMES entry" % status)
		if not StatusBubbles.TIPS.has(status):
			problems.append("status '%s' missing TIPS entry" % status)
		else:
			var tip := String(StatusBubbles.TIPS[status])
			if tip.ends_with("."):
				problems.append("status '%s' tooltip ends with period: '%s'" % [status, tip])
	for school: String in SpellData.SCHOOL_COLORS:
		if not Familiar.PICTURE.has(school):
			problems.append("school '%s' missing Familiar.PICTURE entry" % school)
	assert_eq(problems.size(), 0, "Status/familiar audit failed:\n%s" % "\n".join(problems))
