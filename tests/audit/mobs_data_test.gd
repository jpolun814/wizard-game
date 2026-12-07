extends GdUnitTestSuite
## Layer: audit (a loop over every file of a kind: every creature in data/mobs/, so one added later is covered the day it is added).
## Here: each creature file loads as a MobKind, has the keys every creature has, and the scene the game puts it in exists.
## Keys every file has: id, display_name, role. (art is not one of them: dark_wizard.tres leaves it to the default, which the MobKind script gives.)
## Rules, not numbers: nothing pins a creature's health or damage.

const MOB_SCENE := "res://scenes/mob.tscn"
const REQUIRED := ["id", "display_name", "role"]
const ROLES := ["melee", "ranged", "wizard"]


## The keys written in one data file: every `name = ` line of its [resource] section.
func _keys_written(path: String) -> PackedStringArray:
	var keys := PackedStringArray()
	var regex := RegEx.new()
	regex.compile("^([a-z_]+) = ")
	var text := FileAccess.get_file_as_string(path)
	var in_resource := false
	for line in text.split("\n"):
		if line.begins_with("["):
			in_resource = line.begins_with("[resource]")
			continue
		if not in_resource:
			continue
		var found := regex.search(line)
		if found != null:
			keys.append(found.get_string(1))
	return keys


func _files() -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/mobs"):
		if file.ends_with(".tres"):
			found.append("res://data/mobs/" + file)
	found.sort()
	return found


func test_there_are_creatures() -> void:
	assert_int(_files().size()).override_failure_message("data/mobs/ holds no creature files").is_greater(0)


func test_every_creature_file_loads_as_a_creature_kind() -> void:
	var problems := PackedStringArray()
	for path in _files():
		var kind = load(path)
		if not kind is MobKind:
			problems.append("%s does not load as a MobKind" % path.get_file())
	assert_array(problems).override_failure_message("%d creature files do not load:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_creature_has_the_keys_every_creature_has() -> void:
	# The keys are worked out from the files themselves, so a key none of them has is not required of any.
	var everywhere: Array = []
	for path in _files():
		var written := _keys_written(path)
		if everywhere.is_empty():
			everywhere = Array(written)
		else:
			everywhere = everywhere.filter(func(key: String) -> bool: return written.has(key))
	var problems := PackedStringArray()
	for path in _files():
		var written := _keys_written(path)
		for key in REQUIRED:
			if not written.has(key):
				problems.append("%s has no '%s' line" % [path.get_file(), key])
	assert_array(problems).override_failure_message("%d creature files lack a required key:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
	for key in REQUIRED:
		assert_bool(everywhere.has(key)).override_failure_message("'%s' is not in every creature file, so it is not a common key" % key).is_true()


func test_every_creature_is_named_as_its_file_says() -> void:
	var problems := PackedStringArray()
	for path in _files():
		var kind: MobKind = load(path)
		if kind == null:
			continue
		if kind.id != path.get_file().get_basename():
			problems.append("%s calls itself '%s'" % [path.get_file(), kind.id])
		if kind.display_name.strip_edges() == "":
			problems.append("%s has no display name" % path.get_file())
	assert_array(problems).override_failure_message("%d creatures are misnamed:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_creature_has_a_known_role_and_a_picture_folder() -> void:
	var problems := PackedStringArray()
	for path in _files():
		var kind: MobKind = load(path)
		if kind == null:
			continue
		if not ROLES.has(kind.role):
			problems.append("%s: role '%s' is not one of %s" % [kind.id, kind.role, ROLES])
		if kind.art.strip_edges() == "":
			problems.append("%s has no picture folder (art)" % kind.id)
	assert_array(problems).override_failure_message("%d creatures are incomplete:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_the_creature_scene_exists() -> void:
	assert_bool(ResourceLoader.exists(MOB_SCENE)).override_failure_message("the creature scene %s does not exist" % MOB_SCENE).is_true()
