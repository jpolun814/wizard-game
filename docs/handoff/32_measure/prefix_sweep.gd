extends SceneTree

## Prefix sweep (charging, 2026-12-18): does a PAUSE in the middle of a stroke read as a different
## chargeable spell? Each spell's picture (GestureTemplates.preview_points) is cut at its corners and
## at its middle. Each cut is read the way the game reads a stroke (StrokeReader, with the game's
## tolerance). A cut that reads as another chargeable spell would start a charge of the wrong spell
## if the player held still there. A cut of a chargeable spell that reads as itself is listed apart:
## the charge would start, but at a smaller size.
##
## Run (from the project folder; needs no autoloads, reads the spell .tres files directly):
##   "$GODOT" --headless --path . -s docs/handoff/32_measure/prefix_sweep.gd
## It is measured on the pictures in the book, not on real strokes: a player's shape is wobblier.

const CHARGES := [
	"Barbs", "Blizzard", "Bramble", "Earthquake", "Eldritch Blast", "Fire Breath", "Firewall",
	"Flaming Sphere", "Frostbolt", "Geyser", "Gust", "Hailstorm", "Icicles", "Ignite",
	"Insect Plague", "Jolt", "Pebble", "Push", "Rocket Jump", "Scythe", "Spark", "Spore Puff",
	"Stalagmite", "Stonefall", "Thorn Whip", "Thunderclap", "Tide Surf", "Tornado", "Updraft",
	"Water Jet",
]
# the game's own numbers (Caster.TOLERANCE, Caster.MIN_POINTS, Caster.MIN_STROKE_LENGTH)
const TOLERANCE := 0.20
const MIN_POINTS := 6
const MIN_STROKE_LENGTH := 20.0
# SpellData.SCHOOL_BUTTONS
const SCHOOL_BUTTONS := {"Fire": 1, "Water": 2, "Air": 4, "Earth": 3, "Flora": 5, "Shadow": 6, "Blood": 7}


func _field(text: String, key: String, fallback: String) -> String:
	for raw in text.split("\n"):
		var line := raw.strip_edges()  # the files have Windows line endings
		if line.begins_with(key + " = "):
			return line.substr(key.length() + 3).trim_prefix("\"").trim_suffix("\"")
	return fallback


func _init() -> void:
	var spells := []  # [name, gesture, school, buttons, targeting]
	var dir := DirAccess.open("res://data/spells")
	for file in dir.get_files():
		var f := file.trim_suffix(".remap")
		if not f.ends_with(".tres"):
			continue
		var text := FileAccess.get_file_as_string("res://data/spells/" + f)
		var spell_name := _field(text, "spell_name", "")
		var school := _field(text, "school", "Fire")
		spells.append([spell_name, _field(text, "gesture", ""), school, SCHOOL_BUTTONS[school],
			_field(text, "targeting", "positional")])
	var options_by_mask := {}
	for s in spells:
		if not options_by_mask.has(s[3]):
			options_by_mask[s[3]] = {}
		options_by_mask[s[3]][s[1]] = {"spell": s[0], "targeting": s[4]}
	var charge := {}
	for n in CHARGES:
		charge[n] = true
	spells.sort_custom(func(a, b) -> bool: return a[0] < b[0])

	# wrong: the chargeable spell a pause reads as -> {"count", "best", "from": {spell: best score}}
	var wrong := {}
	var same := []  # chargeable spells whose pause reads as themselves (a smaller charge)
	var checked := 0
	for s in spells:
		var spell_name: String = s[0]
		var options: Dictionary = options_by_mask.get(s[3], {})
		var picture := GestureTemplates.preview_points(s[1])
		if picture.size() < 2:
			print("SKIP no picture: %s" % spell_name)
			continue
		var full := PackedVector2Array()
		for p in picture:
			full.append(p - picture[0])
		var box := GestureTemplates.bounds(full)
		var cut_at := {}
		for c in StrokeMeasure.corners(full, box.size.length() * StrokeReader.CORNER_SHARE):
			cut_at[int(c)] = true
		cut_at[int(full.size() / 2)] = true
		for k: int in cut_at.keys():
			if k < 1 or k >= full.size() - 1:
				continue
			var prefix := full.slice(0, k + 1)
			if prefix.size() < MIN_POINTS or StrokeMeasure.length(prefix) < MIN_STROKE_LENGTH:
				continue
			checked += 1
			var reader := StrokeReader.new()
			var reading := reader.read(prefix, picture[0], options)
			reader.settle(reading, prefix, options, prefix, Vector2.ZERO, Callable())
			var entry = options.get(reading.gesture)
			if entry == null or reading.score < TOLERANCE:
				continue
			if entry.spell == spell_name:
				if charge.has(spell_name):
					same.append("%s at point %d of %d (score %.2f)" % [spell_name, k, full.size(),
						reading.score])
				continue
			if not charge.has(entry.spell):
				continue
			if not wrong.has(entry.spell):
				wrong[entry.spell] = {"count": 0, "best": 0.0, "from": {}}
			var row: Dictionary = wrong[entry.spell]
			row["count"] += 1
			row["best"] = maxf(row["best"], reading.score)
			row["from"][spell_name] = maxf(row["from"].get(spell_name, 0.0), reading.score)

	print("CHECKED %d pauses (cut points) across %d spells" % [checked, spells.size()])
	print("")
	print("A PAUSE READ AS ANOTHER CHARGEABLE SPELL (the pause starts that spell's charge)")
	var targets := wrong.keys()
	targets.sort_custom(func(a, b) -> bool: return wrong[a]["count"] > wrong[b]["count"])
	for t in targets:
		var row: Dictionary = wrong[t]
		var sources: Array = row["from"].keys()
		sources.sort()
		var parts := []
		for src in sources:
			parts.append("%s %.2f" % [src, row["from"][src]])
		print("  %-16s %3d pauses, best %.2f  <- drawn as: %s" % [t, row["count"], row["best"],
			", ".join(parts)])
	print("")
	print("CHARGEABLE SPELLS WHOSE PAUSE READS AS ITSELF (the charge starts, at a smaller size)")
	for line in same:
		print("  " + line)
	quit(0)
