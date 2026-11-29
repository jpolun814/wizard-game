extends SceneTree

## Makes the recognizer's examples ready ahead of time (GestureLibrary.bake), so the game does not spend its first seconds doing it. Run it after changing
## a shape's picture (GestureTemplates), a drawing in data/gestures or how examples are made:
##     godot --headless --path . -s tools/bake_gestures.gd


func _initialize() -> void:
	GestureLibrary.bake(GestureLibrary.all_gestures())
	print("wrote ", GestureLibrary.BAKED)
	quit()
