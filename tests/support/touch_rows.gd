class_name TouchRows
extends CreatureStage

## Rows of "a blow lands where the picture meets the body's hitbox" (#366): each says how far its
## picture reaches from a middle, how it is put there and how it strikes. A wizard is stood with its
## head, its feet and its side 2 px into the picture, where the blow lands, and 2 px clear of it,
## where it does not.

const INTO := 2.0
# the wizard's hitbox, as scenes/wizard_hitbox.tscn has it
const HALF_WIDE := 12.0
const TALL := 74.0
# the heights above the feet that the AI asks a danger at (BrainThreat.hazard_at, lava_beyond)
const ASKED := [10.0, 6.0]

var _extras: Array[Node] = []


## Sends a row's effect to a middle and lets it strike `who`; true when the blow landed.
## `reach` is the picture's: left, right, up and down from the middle.
func _struck(row: Dictionary, middle: Vector2, who: Wizard) -> bool:
	var effect: Variant = (row["make"] as Callable).call(middle, who)
	var lost := who.max_stamina + who.stamina
	(row["strike"] as Callable).call(effect, middle, who)
	var landed: bool = (who.dead or who.max_stamina + who.stamina < lost
		or (row.get("pushes", false) and who.shove != Vector2.ZERO))
	if row.has("landed"):  # (what it does is no harm: the row says how it is seen)
		landed = (row["landed"] as Callable).call(effect, who)
	if landed and row.get("danger", false):
		# (what would touch a standing wizard is danger to the AI, asked where it asks)
		for up: float in ASKED:
			assert_true(effect.danger_at(who.global_position + Vector2(0.0, -up)),
				"%s: danger %d px over the feet of one it touches, %s from its middle"
					% [row["name"], up, who.global_position - middle])
	if effect is Node and is_instance_valid(effect):
		(effect as Node).free()
	for extra: Node in _extras:  # (a striker, a caster)
		extra.free()
	_extras.clear()
	return landed


## The wizards a row's effect is struck by: freed with it.
func _striker(at_feet: Vector2) -> Wizard:
	var striker := _wizard(Vector2.ZERO)
	striker.global_position = at_feet
	_extras.append(striker)
	return striker


## Where a wizard stands whose head, feet or side is `gap` clear of a picture's pixels (into it,
## where `gap` is below zero), from the pixels' middle: under its lowest one, over its highest, and
## beside the farthest to each side.
static func _by_pixels(pixels: PackedVector2Array, gap: float) -> Dictionary:
	var low := pixels[0]
	var high := pixels[0]
	var right := pixels[0]
	var left := pixels[0]
	for pixel in pixels:  # (each is a pixel's top-left corner)
		low = pixel if pixel.y > low.y else low
		high = pixel if pixel.y < high.y else high
		right = pixel if pixel.x > right.x else right
		left = pixel if pixel.x < left.x else left
	return {
		"head": Vector2(low.x + 0.5, low.y + 1.0 + TALL + gap),
		"feet": Vector2(high.x + 0.5, high.y - gap),
		"right side": Vector2(right.x + 1.0 + HALF_WIDE + gap, right.y + 0.5 + TALL * 0.5),
		"left side": Vector2(left.x - HALF_WIDE - gap, left.y + 0.5 + TALL * 0.5),
	}


## The same from the box a picture fills.
static func _by_reach(reach: Rect2, gap: float) -> Dictionary:
	return {
		"head": Vector2(0.0, reach.end.y + TALL + gap),
		"feet": Vector2(0.0, reach.position.y - gap),
		"right side": Vector2(reach.end.x + HALF_WIDE + gap, TALL * 0.5),
		"left side": Vector2(reach.position.x - HALF_WIDE - gap, TALL * 0.5),
	}


## The solid pixels of pictures drawn over one another, their frames' top-left at `corner`, as the
## pictures themselves have them (not as they are traced): the top-left corner of each.
static func _pixels(pictures: Array, corner: Vector2, facing := 1.0,
	ahead_only := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	for picture: Texture2D in pictures:
		var image := picture.get_image()
		var at := corner
		if picture is AtlasTexture:
			at += (picture as AtlasTexture).margin.position
		for y in image.get_height():
			for x in image.get_width():
				var pixel := at + Vector2(x, y)
				if image.get_pixel(x, y).a <= 0.1 or (ahead_only and pixel.x < 0.0):
					continue
				if facing < 0.0:
					pixel.x = -pixel.x - 1.0
				out.append(pixel)
	return out


## Every row, at the head, the feet and the side.
func _ask(row: Dictionary) -> void:
	var middle := _spot + Vector2(0.0, -400.0)
	for gap: float in [-INTO, INTO]:
		var feet: Dictionary = ((row["places"] as Callable).call(gap) if row.has("places")
			else _by_pixels(row["pixels"], gap) if row.has("pixels")
			else _by_reach(row["reach"], gap))
		for place: String in feet:
			if place in row.get("not", []):
				continue
			var who := _wizard(Vector2.ZERO)
			who.global_position = middle + (feet[place] as Vector2)
			assert_eq(_struck(row, middle, who), gap < 0.0, "%s: %s %d px %s" % [row["name"], place,
				int(INTO), "into the picture" if gap < 0.0 else "clear of it"])
			who.free()


func _asked(rows: Array[Dictionary]) -> void:
	for row in rows:
		_ask(row)
		await wait_physics_frames(1)


static func _box(half_wide: float, up: float, down := -1.0, right := -1.0) -> Rect2:
	var below := up if down < 0.0 else down
	var past := half_wide if right < 0.0 else right
	return Rect2(-half_wide, -up, half_wide + past, up + below)


## A node of a spell, in the world and standing still.
func _still(node: Node) -> Node:
	_lab.add_child(node)
	node.set_physics_process(false)
	return node
