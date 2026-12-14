extends Node
## Tool, not a test: the F1 panel sets Blizzard to level 30 ("Set mine"), and the lab casts it over a mob that stands in the storm's
## place. A window screenshot is taken half a second after the cast, so the freeze shows on the mob (docs/handoff/32b_levels_build.md
## step 9). Saves to out=DIR; prints the mob's frozen time, read from the mob's own state.
## Run:  godot --path . --audio-driver Dummy res://tests/tools/blizzard_level_shot.tscn -- out=DIR

func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	run(out)


func run(out: String) -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, 60)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of(["Blizzard"])
	arena.debug_panel.set_level("Blizzard", 30, true)
	var kind := ""
	for name: String in Mob.kinds:
		if Mob.kinds[name].role != "wizard":
			kind = name
			break
	var origin := wizard.center() + Vector2(60.0, 0.0)
	var ground := SpellTargets.solid_below(arena.get_world_2d(), origin + Vector2(0.0, -4.0 * ArenaGen.TILE))
	var mob := ArenaSpawns.add_mob(arena, kind, ground)
	var spell: Spell = SpellData.spells["Blizzard"]
	var stroke := PackedVector2Array([origin + Vector2(-40.0, 0.0), origin + Vector2(40.0, 0.0)])
	arena.spawn_spell("Blizzard", spell.targeting, origin, 0.0, {"line": stroke}, wizard)
	await SuiteRoom.frames(self, 30)
	get_viewport().get_texture().get_image().save_png("%s/blizzard_L30_mob.png" % out)
	print("SHOT mob %s frozen for %s s, chill to freeze %s s" % [kind, str(mob.get("_frozen_time")),
		str(wizard.made["Blizzard"][0].get("chill_to_freeze"))])
	get_tree().quit()
