extends GutTest

const LIBRARY_SCENE := preload("res://scenes/library.tscn")

var _size: Vector2i


func before_all() -> void:
	_size = get_window().size


func after_each() -> void:
	get_window().size = _size


## Makes the window this shape and says how large the view of the game is then.
func _shape(w: int, h: int) -> Vector2:
	get_window().size = Vector2i(w, h)
	await wait_process_frames(3)
	return get_viewport().get_visible_rect().size


func test_the_chant_box_follows_the_window() -> void:
	await _shape(1280, 1024)
	var chant := RitualInput.new()
	add_child_autofree(chant)
	chant.open()
	for shape: Vector2i in [Vector2i(1280, 1024), Vector2i(1280, 720), Vector2i(1900, 720)]:
		var view := await _shape(shape.x, shape.y)
		var box: Control = chant.get_child(0)
		var rect := box.get_global_rect()
		assert_true(Rect2(Vector2.ZERO, view).encloses(rect), "%s in %s" % [rect, view])
		assert_almost_eq(rect.get_center().x, view.x * 0.5, 16.0, "in the middle of %s" % view)


func test_the_library_follows_the_window() -> void:
	await _shape(1280, 720)
	var library: LibraryScreen = LIBRARY_SCENE.instantiate()
	add_child_autofree(library)
	await wait_process_frames(2)
	# where the named tomes are, from the middle of the screen
	var aside := func(view: Vector2) -> float:
		var left := INF
		var right := -INF
		for tome: Button in library.find_children("Tome_*", "Button", true, false):
			left = minf(left, tome.global_position.x)
			right = maxf(right, tome.global_position.x + tome.size.x)
		return (left + right - view.x) * 0.5
	var shelved: float = aside.call(get_viewport().get_visible_rect().size)
	for shape: Vector2i in [Vector2i(1900, 720), Vector2i(1280, 1024)]:
		var view := await _shape(shape.x, shape.y)
		assert_almost_eq(aside.call(view), shelved, 2.0, "the shelf in %s" % view)
		library.open_tome("Fire")
		await wait_process_frames(2)
		var book: BookArt = library.find_children("*", "BookArt", true, false)[0]
		var middle := book.global_position + Spellbook.OPEN_MIDDLE * Spellbook.SCALE
		assert_almost_eq(middle.x, view.x * 0.5, 2.0, "the book across %s" % view)
		assert_almost_eq(middle.y, view.y * 0.5, 2.0, "the book down %s" % view)
		for ribbon: Button in library.find_children("Ribbon_*", "Button", true, false):
			assert_true(Rect2(Vector2.ZERO, view).encloses(ribbon.get_global_rect()),
				"%s in %s" % [ribbon.name, view])
		library.close_tome()
