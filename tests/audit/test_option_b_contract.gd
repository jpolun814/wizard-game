extends GutTest

## Static audit for the Option B spell-replication & atomic NetSnapshot contract (#475 Phase C).
## 1. WizardNet no longer attaches a MultiplayerSynchronizer to wizards.
## 2. Every script in scripts/spells/, scripts/scenery/, and scripts/terrain/ that joins a
##    CATCHING_UP group ("touchers", "pullers", "timed") declares how it behaves on late-join
##    (StandingCasts / `func state`) and/or replay (Rewind / `func snapshot`).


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
				var src := FileAccess.get_file_as_string(path)
				var in_catchup := false
				for group: String in CastSpawn.CATCHING_UP:
					if (src.contains('add_to_group("%s")' % group)
							or src.contains('add_to_group(&"%s")' % group)):
						in_catchup = true
						break
				if in_catchup:
					var has_contract := (src.contains("StandingCasts")
						or src.contains("Rewind")
						or src.contains("func snapshot(")
						or src.contains("func restore(")
						or src.contains("func state("))
					if not has_contract:
						missing.append(path)
			fname = dir.get_next()
		dir.list_dir_end()
	assert_eq(missing, [],
		"Scripts in CATCHING_UP groups must declare StandingCasts/Rewind handling: %s"
		% ", ".join(PackedStringArray(missing)))


func test_interest_screen_excludes_margin() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/arena/reveal_net.gd")
	assert_true(src.contains("screen_of(arena, asker)"),
		"RevealNet.facts_for must check un-grown visible screen rect, not +margin view_of")
