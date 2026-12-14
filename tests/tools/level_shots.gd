extends Node
## Tool, not a test: casts each size-step spell at levels 1, 10 and 20 in a lab, saves a picture of each, and prints how
## many pixels wide the spell's picture is on screen (texture width x sprite scale x the spell's own scale). The level 1
## pictures must match the old 1x art: 48 px for Ignite and Frostbolt, 12 px for the Pebble, 32 px for the Flaming Sphere.
## Run as a scene with a window, out=DIR set:
##   godot --path . --audio-driver Dummy res://tests/tools/level_shots.tscn -- out=DIR

const SPELLS := ["Ignite", "Frostbolt", "Pebble", "Flaming Sphere", "Stonefall"]
const LEVELS := [1, 10, 20]


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	run(out)


func run(out: String) -> void:
	for level in LEVELS:
		for spell_name in SPELLS:
			var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
			await SuiteRoom.frames(self, 60)
			var arena: Arena = host.current
			var wizard: Wizard = arena.player
			wizard.ledger = Ledger.of([spell_name])
			wizard.ledger.set_test_level(spell_name, level)
			var spell: Spell = SpellData.spells[spell_name]
			var origin := wizard.center() + Vector2(120.0, -20.0)
			var stroke := PackedVector2Array([origin + Vector2(-40.0, 0.0), origin + Vector2(40.0, 0.0)])
			arena.spawn_spell(spell_name, spell.targeting, origin, 0.0, {"line": stroke}, wizard)
			var made: Array = wizard.made.get(spell_name, [])
			for node in made:
				if node is Node2D:
					print("LEVEL %d %s %s on screen %s" % [level, spell_name, node.get_class(), _on_screen(node)])
			await RenderingServer.frame_post_draw
			if out != "":
				var image := get_viewport().get_texture().get_image()
				image.save_png("%s/%s_level%d.png" % [out, spell_name.replace(" ", "_").to_lower(), level])
			host.queue_free()
			await SuiteRoom.frames(self, 2)
	print("LEVEL SHOTS DONE")
	get_tree().quit()


## The picture's width on screen: the texture's width times every scale above it (the spell's own, and the sprite's).
func _on_screen(node: Node2D) -> String:
	for child in node.get_children():
		if child is Sprite2D and child.texture != null:
			return "%.1f px (sprite %s, node %s)" % [child.texture.get_width() * child.scale.x * node.scale.x, child.scale, node.scale]
		if child is AnimatedSprite2D and child.sprite_frames != null:
			var frame: Texture2D = child.sprite_frames.get_frame_texture(child.animation, 0)
			return "%.1f px (frame %d, sprite %s, node %s)" % [frame.get_width() * child.scale.x * node.scale.x, frame.get_width(), child.scale, node.scale]
	return "no picture child (node %s)" % node.scale
