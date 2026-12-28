extends TouchRows

## A page, a book, a bell, a bush, a Glowcap, a vine and a rope ladder are reached when the wizard's
## hitbox touches what is drawn (#409), and not by a distance: each is asked with the wizard's head,
## feet and sides 2 px into the solid pixels of its picture, and 2 px clear of them.


## The solid pixels of every frame of a strip, as a centered sprite at `middle` draws them.
func _solid(picture: Texture2D, middle: Vector2, frames := 1) -> PackedVector2Array:
	var size := Vector2(picture.get_width() / frames, picture.get_height())
	var cut := []
	for k in frames:
		var frame := AtlasTexture.new()
		frame.atlas = picture
		frame.region = Rect2(Vector2(k * size.x, 0.0), size)
		cut.append(frame)
	return _pixels(cut, middle - size * 0.5)


## Stands a wizard at each side of the pixels of a thing at `origin` and asks whether it is
## reached. `skip` names the places that are not asked (under the ground it stands on).
func _ask_reach(named: String, origin: Vector2, pixels: PackedVector2Array, reached: Callable,
	skip: Array = []) -> void:
	for gap: float in [-INTO, INTO]:
		var places := _by_pixels(pixels, gap)
		for place: String in places:
			if place in skip:
				continue
			var who := _wizard(Vector2.ZERO)
			who.global_position = origin + (places[place] as Vector2)
			assert_eq(reached.call(who), gap < 0.0, "%s: %s %d px %s" % [named, place, int(INTO),
				"into it" if gap < 0.0 else "clear of it"])
			who.free()


func _still(node: Node) -> Node:
	_lab.add_child(node)
	node.set_physics_process(false)
	return node


func test_a_page_a_book_and_a_bell() -> void:
	var origin := _spot + Vector2(0.0, -300.0)
	var page := PagePickup.new()
	page.page = "Ignite"
	page.position = origin
	_still(page)
	_ask_reach("a page", origin, _solid(PagePickup.FLUTTER, Vector2(0.0, -PagePickup.FLOAT),
		PagePickup.FLUTTER_FRAMES), page.is_under)
	var book := PagePickup.new()
	book.page = "Ignite"
	book.spoils.assign(["Ignite", "Gust"])
	book.position = origin
	_still(book)
	_ask_reach("a book", origin, _solid(PagePickup.BOOK, Vector2(0.0, -PagePickup.FLOAT)),
		book.is_under)
	var bell := FamiliarBell.new()
	bell.school = "Water"
	bell.position = origin
	_still(bell)
	_ask_reach("a bell", origin, _solid(FamiliarBell.PICTURE["Water"],
		Vector2(0.0, -PagePickup.FLOAT)), bell.is_under)
	for node: Node in [page, book, bell]:
		node.free()


## A page on the ground is read standing: it hangs low enough for a head to meet it. (The jungle's
## floor is mud from end to end, and nobody jumps out of mud.)
func test_each_is_touched_standing() -> void:
	var page := PagePickup.new()
	page.page = "Ignite"
	var book := PagePickup.new()
	book.page = "Ignite"
	book.spoils.assign(["Ignite", "Gust"])
	var fan := PagePickup.new()
	fan.page = "Ignite"
	fan.spoils.assign(["Ignite", "Gust", "Ignite"])
	fan.fan = true
	var things: Array[PagePickup] = [page, book, fan]
	for school: String in FamiliarBell.PICTURE:
		var bell := FamiliarBell.new()
		bell.school = school
		things.append(bell)
	var who := _wizard(Vector2.ZERO)
	for thing: PagePickup in things:
		thing.position = _spot
		_still(thing)
		assert_true(thing.is_under(who), thing.get_script().get_global_name())
		thing.free()
	who.free()


func test_a_bush_and_a_glowcap() -> void:
	var origin := _spot
	var bush := BerryBush.new()
	bush.position = origin
	_still(bush)
	_ask_reach("a bush", origin, _solid(BerryBush.ART[BerryBush.BERRIES],
		Vector2(0.0, -BerryBush.ART[0].get_height() * 0.5 + 1.0)), bush.is_under, ["head"])
	bush.free()
	var cap := Glowcap.new()
	cap.position = origin
	_still(cap)
	_ask_reach("a glowcap", origin, _solid(Glowcap.CAP,
		Vector2(0.0, -Glowcap.CAP.get_height() * 0.5 + 1.0)),
		func(who: Wizard) -> bool: return cap._hitbox.touched_by(Touching.of(who)), ["head"])
	cap.free()


func test_a_rope_ladder_is_taken_where_it_hangs() -> void:
	var ladder := RopeLadder.new()
	ladder.texture = preload("res://art/props/jungle_vine.png")
	ladder.height = 200.0
	ladder.position = _spot
	_still(ladder)
	var half := ladder.texture.get_width() * 0.5
	for side: float in [-1.0, 1.0]:
		var who := _wizard(Vector2.ZERO)
		who.global_position = _spot + Vector2(side * (half + HALF_WIDE - INTO), -50.0)
		assert_true(ladder.can_grab(Touching.of(who), who.global_position + Vector2(0.0, -20.0)))
		who.global_position.x = _spot.x + side * (half + HALF_WIDE + INTO)
		assert_false(ladder.can_grab(Touching.of(who), who.global_position + Vector2(0.0, -20.0)))
		who.free()
	ladder.free()


func test_a_liana_is_taken_where_it_grows() -> void:
	var vine := Liana.new()
	vine.line = PackedVector2Array([_spot, _spot + Vector2(0.0, -200.0)])
	_still(vine)
	var half: float = preload("res://art/props/dusk_vine.png").get_height() * 0.5
	var foot := Vector2(vine.vine_x(), vine.bottom_y())
	for side: float in [-1.0, 1.0]:
		var who := _wizard(Vector2.ZERO)
		who.global_position = foot + Vector2(side * (half + HALF_WIDE - INTO), -50.0)
		assert_true(vine.can_grab(Touching.of(who), who.global_position + Vector2(0.0, -20.0)))
		who.global_position.x = foot.x + side * (half + HALF_WIDE + INTO)
		assert_false(vine.can_grab(Touching.of(who), who.global_position + Vector2(0.0, -20.0)))
		who.free()
	vine.free()


## What an AI wizard keeps of a page answers as the page does.
func test_what_the_ai_saw_is_touched_as_the_thing_is() -> void:
	var page := PagePickup.new()
	page.page = "Ignite"
	page.position = _spot
	_still(page)
	var seen := SeenPage.new()
	seen.look(page)
	for up: float in [0.0, 20.0, 30.0, 60.0, 90.0, 110.0]:
		for across: float in [0.0, 20.0, 30.0]:
			var feet := _spot + Vector2(across, -up)
			assert_eq(seen.touches(SupposedWizard.wizard_at(feet)),
				page.touches(SupposedWizard.wizard_at(feet)),
				"%s up %s across" % [up, across])
	page.free()


## A falling page rocks and moves, and a carried page follows its carrier: their hitbox moves and
## turns with what is drawn.
func test_a_falling_and_carried_page_turn_and_move_with_their_box() -> void:
	var origin := _spot + Vector2(0.0, -300.0)
	var falling := FallingPage.new()
	falling.page = "Ignite"
	falling.home = origin
	falling.rate = -80.0
	falling.seconds = 0.0
	_still(falling)
	falling.seconds = 0.8
	falling._physics_body(0.0)
	assert_ne(falling.rotation, 0.0, "the falling page has rocked")
	var box_rect := Drawn.solid_box(PagePickup.FLUTTER, PagePickup.FLUTTER_FRAMES)
	var center := Vector2(0.0, -PagePickup.FLOAT) + box_rect.get_center()
	var half := box_rect.size * 0.5
	var corners := PackedVector2Array([
		center + Vector2(-half.x, -half.y),
		center + Vector2(half.x, -half.y),
		center + Vector2(half.x, half.y),
		center + Vector2(-half.x, half.y),
	])
	var turned := PackedVector2Array()
	for p: Vector2 in corners:
		turned.append(falling.global_transform * p)
	var who := _wizard(Vector2.ZERO)
	for gap: float in [-INTO, INTO]:
		var places := _by_pixels(turned, gap)
		who.global_position = places["left side"]
		assert_eq(falling.is_under(who), gap < 0.0,
			"falling page: 2 px %s rotated box" % ("into" if gap < 0.0 else "clear of"))
	falling.free()
	var carried := PagePickup.new()
	carried.page = "Ignite"
	carried.position = origin + Vector2(180.0, -40.0)
	_still(carried)
	var moved_seen := SeenPage.new()
	moved_seen.look(carried)
	who.global_position = carried.global_position + Vector2(0.0, 0.0)
	assert_eq(moved_seen.touches(Touching.of(who)), carried.is_under(who),
		"carried page matches its remembered box")
	carried.free()
	who.free()
