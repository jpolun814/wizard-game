extends GutTest


func test_autoloads_loaded() -> void:
	assert_not_null(get_node_or_null("/root/Sfx"), "Sfx autoload missing")
	assert_not_null(get_node_or_null("/root/Net"), "Net autoload missing")
	assert_not_null(get_node_or_null("/root/Music"), "Music autoload missing")


func test_all_scripts_load_without_error() -> void:
	var paths: Array[String] = []
	_collect_files("res://scripts", ".gd", paths)
	assert_gt(paths.size(), 100, "Expected project scripts to be enumerated")
	_collect_files("res://ai_tools", ".gd", paths)
	var broken: Array[String] = []
	for path in paths:
		# (a script that does not compile still loads, as one nothing can be made of)
		var script := ResourceLoader.load(path) as GDScript
		if script == null or not script.can_instantiate():
			broken.append(path)
	assert_eq(broken.size(), 0, "Scripts failed to load: %s" % ", ".join(broken))


func test_all_scenes_load_without_error() -> void:
	var paths: Array[String] = []
	_collect_files("res://scenes", ".tscn", paths)
	assert_gt(paths.size(), 3, "Expected project scenes to be enumerated")
	_collect_files("res://ai_tools", ".tscn", paths)
	var broken: Array[String] = []
	for path in paths:
		var res := ResourceLoader.load(path)
		if res == null:
			broken.append(path)
	assert_eq(broken.size(), 0, "Scenes failed to load: %s" % ", ".join(broken))


## Everything that joins the group "fires" says where it burns (FireQueries.fire_points asks
## `fire_profile()`), or it lights, burns and melts nothing without a word.
func test_every_fire_says_where_it_burns() -> void:
	var paths: Array[String] = []
	_collect_files("res://scripts", ".gd", paths)
	# (joins it by name, or as one of a list of groups it joins in a loop)
	var by_name := "add_to_group\\(&?\"fires\"\\)"
	var in_a_loop := "for \\w+(: *\\w+)? in \\[[^\\]]*\"fires\"[^\\]]*\\]:\\s+add_to_group\\("
	var joins := RegEx.create_from_string(by_name + "|" + in_a_loop)
	var fires := 0
	var silent: Array[String] = []
	for path in paths:
		var script: GDScript = load(path)
		if joins.search(script.source_code) == null:
			continue
		fires += 1
		if not script.get_script_method_list().any(func(method: Dictionary) -> bool:
				return method["name"] == "fire_profile"):
			silent.append(path)
	assert_gt(fires, 12, "the fires are found")
	assert_eq(silent, [] as Array[String])


func _collect_files(folder: String, suffix: String, out: Array[String]) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(suffix):
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		_collect_files(folder.path_join(sub), suffix, out)
