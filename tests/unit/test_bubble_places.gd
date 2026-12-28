extends GutTest

## Where a status bubble sits is worked out once for each place and kept.


func test_every_place_has_its_own_spot_and_keeps_it() -> void:
	var bubbles := StatusBubbles.new(null)
	var spots := {}
	for k in StatusBubbles.ORDER.size():
		var at := bubbles.place_of(k)
		assert_false(spots.has(at), "place %d is its own" % k)
		spots[at] = k
	for at: Vector2 in spots:
		assert_eq(StatusBubbles.new(null).place_of(spots[at]), at)
