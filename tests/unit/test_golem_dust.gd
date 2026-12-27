extends GutTest

## The color of a golem's dust is worked out once for each rock and kept: each rock has its own.


func _rock(color: Color) -> ImageTexture:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func test_each_rock_has_its_own_dust_and_keeps_it() -> void:
	var red := _rock(Color(0.5, 0.0, 0.0))
	var blue := _rock(Color(0.0, 0.0, 0.5))
	var first := GolemForm.dust_of(red)
	assert_gt(first.r, first.b, "the red rock's")
	var second := GolemForm.dust_of(blue)
	assert_gt(second.b, second.r, "not the first rock's")
	assert_eq(GolemForm.dust_of(red), first, "asked again")
