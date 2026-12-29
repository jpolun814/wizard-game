extends GutTest

## Static audit for the Option B spell-replication & atomic NetSnapshot contract (#475 Phase C).
## 1. WizardNet no longer attaches a MultiplayerSynchronizer to wizards.
## 2. Every script in scripts/spells/, scripts/scenery/, and scripts/terrain/ that joins a
##    CATCHING_UP group ("touchers", "pullers", "timed") declares how it behaves on late-join
##    (StandingCasts / `func state`) and/or replay (Rewind / `func snapshot`).


const WORLD_DETERMINISTIC := [
	"res://scripts/scenery/avalanche.gd",
	"res://scripts/scenery/kelp_patch.gd",
	"res://scripts/terrain/pond.gd",
]
const CONTRACT_METHODS := ["rewind_state", "rewind_to", "catch_up", "standing"]


func test_no_wizard_multiplayer_synchronizer() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/wizard/wizard_net.gd")
	assert_false(src.contains("MultiplayerSynchronizer.new()"),
		"WizardNet must not attach a MultiplayerSynchronizer to wizards (#475 Phase C)")


func test_catching_up_spells_declare_replication_contract() -> void:
	var missing: Array[String] = []
	for folder: String in ["res://scripts/spells", "res://scripts/scenery", "res://scripts/terrain"]:
		var dir := DirAccess.open(folder)
		assert_not_null(dir)
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".gd"):
				var path := folder + "/" + fname
				if WORLD_DETERMINISTIC.has(path):
					fname = dir.get_next()
					continue
				var src := FileAccess.get_file_as_string(path)
				var in_catchup := false
				for group: String in CastSpawn.CATCHING_UP:
					if (src.contains('add_to_group("%s")' % group)
							or src.contains('add_to_group(&"%s")' % group)):
						in_catchup = true
						break
				if in_catchup and not _declares_contract(path):
					missing.append(path)
			fname = dir.get_next()
		dir.list_dir_end()
	assert_eq(missing, [],
		"Scripts in CATCHING_UP groups must implement rewind_state/rewind_to/catch_up/standing: %s"
		% ", ".join(PackedStringArray(missing)))


func _declares_contract(path: String) -> bool:
	var script := load(path) as Script
	while script != null:
		for method: Dictionary in script.get_script_method_list():
			if CONTRACT_METHODS.has(String(method["name"])):
				return true
		script = script.get_base_script()
	return false


func test_interest_screen_excludes_margin() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/arena/reveal_net.gd")
	assert_true(src.contains("screen_of(arena, asker)"),
		"RevealNet.facts_for must check un-grown visible screen rect, not +margin view_of")
