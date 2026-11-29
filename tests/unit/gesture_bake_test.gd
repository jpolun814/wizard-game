extends GdUnitTestSuite
## The examples saved ahead of time (data/gesture_clouds.bin) were made from the strokes the game would make them from now. When this fails, run:
##     godot --headless --path . -s tools/bake_gestures.gd


func test_the_saved_examples_are_up_to_date() -> void:
	GestureLibrary._load_baked()
	assert_int(GestureLibrary.baked_from).is_equal(GestureLibrary.inputs(GestureLibrary.all_gestures()))
