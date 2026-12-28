extends CreatureStage

## The ring of status bubbles lies outside whichever body is shown (#445).

const FormPictures := preload("res://tests/form_pictures.gd")


func test_the_rings_kept_are_the_ones_the_art_asks_for() -> void:
	for form: String in ["bear", "golem"]:
		var asked := FormPictures.ring(form)
		var kept := StatusBubbles.ring_round(form)
		assert_almost_eq(kept.position, asked.position, Vector2.ONE * 0.01, form)
		assert_almost_eq(kept.size, asked.size, Vector2.ONE * 0.01, form)


func test_no_bubble_covers_any_of_a_body_whatever_it_does() -> void:
	for form: String in ["bear", "golem"]:
		var wizard := _wizard(Vector2.ZERO)
		if form == "bear":
			wizard.bear.follow(true)
		else:
			wizard.golem.follow(true)
		var drawn := FormPictures.outline(form)
		for k in StatusBubbles.ORDER.size():
			var at: Vector2 = wizard.bubbles.place_of(k)
			var gap := INF
			for point in drawn:
				for way: float in [1.0, -1.0]:
					gap = minf(gap, at.distance_to(Vector2(point.x * way, point.y)))
			assert_gt(gap, StatusBubbles.RADIUS, "%s, bubble %d" % [form, k])
		wizard.free()


func test_each_body_has_its_own_ring_and_a_wizards_is_as_it_was() -> void:
	var wizard := _wizard(Vector2.ZERO)
	var plain: Vector2 = wizard.bubbles.place_of(0)
	assert_eq(plain, Vector2(0.0, -80.0), "over a wizard's head")
	wizard.golem.follow(true)
	assert_lt(wizard.bubbles.place_of(0).y, -110.0, "over the golem's")
	wizard.golem.follow(false)
	assert_eq(wizard.bubbles.place_of(0), plain)
	wizard.free()
