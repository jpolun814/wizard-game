extends TouchRows

## Water puts a fire out wherever it meets the flames as they are drawn, and passes them by where
## it does not (#366): every kind of fire, asked with a bar of water laid across it off its middle,
## and every kind of water, asked with a small flame by the edge of it. How far a fire's picture
## goes is read here from its own pixels.


## Water that is one bar, for asking the fires with.
class Bar extends Node:
	var rect := Rect2()

	func wets(point: Vector2) -> bool:
		return rect.has_point(point)

	func washes(flame: Touching) -> bool:
		return flame.meets_box(rect)


## A fire that nothing puts out.
class Lasting extends Node2D:
	var at := Vector2.ZERO

	func fire_profile() -> Array:
		return [{"at": at, "heat": 1.0, "size": 8.0, "shot": false}]


const UP := Vector2(0.0, -500.0)  # well over the lab's floor and water


func _placed(node: Node2D, at: Vector2) -> Node2D:
	_still(node)
	node.global_position = at
	return node


## The solid pixels of a sprite's frames, all of them together, where the sprite is.
func _solid(sprite: AnimatedSprite2D) -> PackedVector2Array:
	var out := PackedVector2Array()
	var frames := sprite.sprite_frames
	for k in frames.get_frame_count(sprite.animation):
		var picture := frames.get_frame_texture(sprite.animation, k)
		var image := picture.get_image()
		var from := Vector2.ZERO
		if picture is AtlasTexture:
			from = (picture as AtlasTexture).margin.position
		var corner := sprite.offset - picture.get_size() * 0.5 + from
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x, y).a <= 0.1:
					continue
				var local := corner + Vector2(x + 0.5, y + 0.5)
				if sprite.flip_h:
					local.x = 2.0 * sprite.offset.x - local.x
				out.append(sprite.global_transform * local)
	return out


func _pixels_of(nodes: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for node: Node in nodes:
		if node is AnimatedSprite2D and (node as AnimatedSprite2D).visible:
			out.append_array(_solid(node))
	return out


static func _box_of(points: PackedVector2Array) -> Rect2:
	var out := Rect2(points[0], Vector2.ZERO)
	for point in points:
		out = out.expand(point)
	return out


## Whether a fire still burns after this water has lain there for a few ticks.
func _burns_on(fire: Node2D, bar: Bar) -> bool:
	_lab.add_child(bar)
	bar.add_to_group("waters")
	await wait_physics_frames(3)
	bar.free()
	if not is_instance_valid(fire) or fire.is_queued_for_deletion():
		return false
	if fire is FloraSpell:
		return fire.is_burning()
	if fire is FlamingSphere:
		return fire._fading < 0.0
	if fire is FireBreath:
		return not fire._puffs.is_empty()
	if fire is FireworkSparks:
		return not fire._sparks.is_empty()
	return true


## A bar of water 4 px thick across the fire at a quarter of its height from the top, one over it,
## and one at its side: `drawn` is the box round what is drawn of it.
func _ask_fire(kind: String, make: Callable, drawn_of: Callable) -> void:
	var spots := {"across it, high up": [], "clear over it": [], "clear beside it": [],
		"into its side": []}
	for spot: String in spots:
		var fire: Node2D = make.call()
		await wait_physics_frames(1)
		var drawn: Rect2 = drawn_of.call(fire)
		var bar := Bar.new()
		var high := drawn.position.y + drawn.size.y * 0.25
		match spot:
			"across it, high up":
				bar.rect = Rect2(drawn.position.x - 20.0, high, drawn.size.x + 40.0, 4.0)
			"clear over it":
				bar.rect = Rect2(drawn.position.x - 20.0, drawn.position.y - 8.0, drawn.size.x + 40.0, 4.0)
			"clear beside it":
				bar.rect = Rect2(drawn.end.x + 6.0, drawn.position.y, 4.0, drawn.size.y)
			"into its side":
				bar.rect = Rect2(drawn.end.x - 6.0, drawn.position.y, 20.0, drawn.size.y)
		var out := not spot.begins_with("clear")
		assert_eq(await _burns_on(fire, bar), not out, "%s: water %s" % [kind, spot])
		if is_instance_valid(fire):
			fire.free()
		for child: Node in _lab.get_children():
			if child is Hazard or child is Flare:
				child.free()


func _round(node: Node2D, radius: float) -> Rect2:
	return Rect2(node.global_position, Vector2.ZERO).grow(radius)


func test_a_wall_of_fire() -> void:
	await _ask_fire("Firewall", func() -> Node2D:
		var wall := Firewall.new()
		_lab.add_child(wall)
		wall.setup("Firewall", _spot, 0.0)
		wall.set_physics_process(false)
		wall._age = Firewall.WARN
		wall._act(0.0)  # it is lit
		return wall,
		func(wall: Node2D) -> Rect2: return _box_of(_pixels_of(wall.get_children())))


func test_burning_ground() -> void:
	await _ask_fire("burning ground", func() -> Node2D:
		var patch := Hazard.lay(_spot, 40.0, 30.0)
		_lab.add_child(patch)
		return _still(patch) if patch.get_parent() == null else patch,
		func(patch: Node2D) -> Rect2:
			patch.set_physics_process(false)
			return _box_of(_pixels_of(patch._flames.get_children())))


func test_a_burning_plant() -> void:
	await _ask_fire("a burning plant", func() -> Node2D:
		var plant := FloraSpell.new()
		plant.position = _spot + UP
		_lab.add_child(plant)
		plant._ignite(Rect2(_spot + UP + Vector2(-30.0, -60.0), Vector2(60.0, 60.0)))
		return plant,
		func(plant: Node2D) -> Rect2: return _box_of(_pixels_of(plant._fire.get_children())))


func test_a_flare() -> void:
	await _ask_fire("a flare", func() -> Node2D:
		var flare := Flare.new()
		flare.position = _spot + UP
		_lab.add_child(flare)
		flare.set_physics_process(false)
		return flare,
		func(flare: Node2D) -> Rect2: return _box_of(_pixels_of(flare.get_children())))


func test_a_flaming_sphere() -> void:
	await _ask_fire("a flaming sphere", func() -> Node2D:
		var sun := FlamingSphere.new()
		sun.position = _spot + UP
		_lab.add_child(sun)
		sun.set_physics_process(false)
		return sun,
		func(sun: Node2D) -> Rect2: return _round(sun, sun.radius))


func test_breathed_fire() -> void:
	await _ask_fire("a breath of fire", func() -> Node2D:
		var breath := FireBreath.new()
		breath.caster = _lab.player
		_lab.add_child(breath)
		breath.set_physics_process(false)
		# one puff, full grown: as big as `_radius` burns with
		breath._puffs.append({"pos": _spot + UP, "vel": Vector2.ZERO, "age": 1.0, "life": 1.0,
			"size": 1.0})
		return breath,
		func(breath: Node2D) -> Rect2:
			return Rect2(_spot + UP, Vector2.ZERO).grow(breath._radius(breath._puffs[0]) - 1.0))


func test_sparks() -> void:
	await _ask_fire("sparks", func() -> Node2D:
		var sparks := FireworkSparks.new()
		sparks.position = _spot + UP
		_lab.add_child(sparks)
		sparks.set_physics_process(false)
		sparks._sparks.append({"pos": _spot + UP, "vel": Vector2.ZERO, "age": 0.0, "cool": 0})
		return sparks,
		func(_sparks: Node2D) -> Rect2:
			return Rect2(_spot + UP, Vector2.ZERO).grow(FireworkSparks.COOLED[0]))


## With fire by it and water where its flames would stand (only their tips, over the plant's own
## box), a plant does not catch, and so is not lit and put out again every tick.
func test_a_plant_under_water_does_not_keep_catching() -> void:
	var plant := FloraSpell.new()
	_lab.add_child(plant)
	var box := Rect2(_spot + UP + Vector2(-30.0, -20.0), Vector2(60.0, 20.0))
	var lasting := Lasting.new()
	lasting.at = box.get_center()
	lasting.add_to_group("fires")
	_lab.add_child(lasting)
	plant._lay_flames(box)
	var tips := plant.flame_shape().bounds
	assert_lt(tips.position.y, box.position.y - 4.0, "they stand over its box")
	var bar := Bar.new()
	bar.rect = Rect2(tips.position.x, tips.position.y, tips.size.x, 3.0)
	bar.add_to_group("waters")
	_lab.add_child(bar)
	for tick in 30:
		plant._burn(1.0 / 60.0, box)
		assert_false(plant.is_burning(), "tick %d" % tick)
	bar.free()
	plant._burn(1.0 / 60.0, box)
	assert_true(plant.is_burning(), "without the water it catches")
	for node: Node in [plant, lasting]:
		node.free()


## A plant that floats is alight over the water it floats on, and burns there; water thrown on it
## puts it out all the same (the plant above).
func test_lily_pads_burn_over_their_pond() -> void:
	var pond := Pond.new()
	pond.width = 160.0
	pond.depth = 40.0
	pond.position = _spot + UP
	_lab.add_child(pond)
	await wait_physics_frames(3)
	var pads := LilyPads.new()
	var surface := pond.global_position.y
	pads.line = PackedVector2Array([Vector2(_spot.x + 20.0, surface),
		Vector2(_spot.x + 140.0, surface)])
	_lab.add_child(pads)
	await wait_physics_frames(30)
	pads._ignite(pads._box)
	await wait_physics_frames(3)
	assert_true(pads.is_burning())
	for flame in Flames.tongues(pads._fire):
		var on := pads._pads.filter(func(pad: Node2D) -> bool:
			return absf(pad.position.x - flame.position.x) <= pads.pad_width * 0.5 + 0.1)
		assert_false(on.is_empty(), "a flame stands on a leaf")
		var foot := Drawn.of_sprite(flame).foot(flame.global_transform)
		assert_almost_eq(foot, surface, 2.0, "its foot at the leaf, not over it")
	pads.free()
	pond.free()


## Whether this water washes a small flame put at a place from it.
func _washed(water: Node, at: Vector2) -> bool:
	var flame := Pieces.new()
	flame.add_circle(at, 2.0)
	return water.washes(flame)


func test_a_geysers_column() -> void:
	var jet := _placed(Geyser.new(), _spot + UP) as Geyser
	jet._burst = true
	jet._age = jet.warning + Geyser.RISE + 0.01
	var high: float = jet._height()
	var half := WaterPixels.column_width(jet.width, jet.narrows, 0.9) * 0.5
	var at := jet.global_position + Vector2(0.0, -high * 0.9)
	assert_true(_washed(jet, at + Vector2(half - 2.0, 0.0)), "inside, high up")
	assert_false(_washed(jet, at + Vector2(half + 8.0, 0.0)), "clear of the narrow top")
	jet.free()


func test_a_wave() -> void:
	var by := _wizard(Vector2.ZERO)
	var wave := TideSurf.new()
	wave.caster = by
	wave.direction = 1.0
	wave.seconds = 4.0
	_still(wave)
	wave.global_position = _spot
	wave._age = 1.0
	assert_true(_washed(wave, _spot + Vector2(30.0, -5.0)), "its front")
	assert_true(_washed(wave, _spot + Vector2(-60.0, -3.0)), "its long back")
	assert_false(_washed(wave, _spot + Vector2(10.0, -60.0)), "over it")
	assert_false(_washed(wave, _spot + Vector2(48.0, -3.0)), "ahead of it")
	wave.free()
	by.free()


func test_a_stream() -> void:
	var jet := _placed(WaterJet.new(), _spot + UP) as WaterJet
	jet._centers = PackedVector2Array([_spot + UP, _spot + UP + Vector2(100.0, 0.0)])
	jet._widths = PackedFloat32Array([8.0, 8.0])
	var half := WaterPixels.tile_width(8.0) * 0.5
	assert_true(_washed(jet, _spot + UP + Vector2(70.0, half - 1.0)))
	assert_false(_washed(jet, _spot + UP + Vector2(70.0, half + 6.0)))
	jet.free()


func test_a_spring() -> void:
	var spring := _placed(HealingSpring.new(), _spot + UP) as HealingSpring
	assert_true(_washed(spring, _spot + UP + Vector2(32.0, -60.0)))
	assert_false(_washed(spring, _spot + UP + Vector2(40.0, -20.0)))
	spring.free()


func test_the_water_of_an_octopus() -> void:
	var by := _wizard(Vector2.ZERO)
	var octopus := Octopus.new()
	octopus.caster = by
	_still(octopus)
	octopus._foot = by.global_position
	var half := WaterTentacles.pool_half()
	assert_true(_washed(octopus, octopus._foot + Vector2(half - 1.0, -2.0)), "its pool")
	assert_false(_washed(octopus, octopus._foot + Vector2(half + 8.0, -2.0)))
	assert_true(_washed(octopus, by.center() + Vector2(-Octopus.WET_RADIUS + 1.0, 0.0)), "round it")
	assert_false(_washed(octopus, by.center() + Vector2(-Octopus.WET_RADIUS - 8.0, 0.0)))
	octopus.free()
	by.free()


func test_falling_snow() -> void:
	var snow := Blizzard.new()
	snow.polygon = PackedVector2Array([Vector2.ZERO, Vector2(0.0, -40.0), Vector2(60.0, -40.0),
		Vector2(60.0, 0.0)])
	snow._floors = PackedFloat32Array()
	snow._floors.resize(10)
	snow._floors.fill(100.0)
	snow.position = _spot + UP
	assert_true(_washed(snow, snow.position + Vector2(59.0, 50.0)))
	assert_false(_washed(snow, snow.position + Vector2(68.0, 50.0)))
	snow.free()


func test_a_pond() -> void:
	var pond := Pond.new()
	pond.width = 100.0
	pond.depth = 40.0
	pond.position = _spot + UP
	_lab.add_child(pond)
	await wait_physics_frames(3)
	var flame := Pieces.new()
	flame.add_circle(pond.position + Vector2(50.0, -10.0), 13.0)  # it reaches 3 px into the water
	assert_true(PondQueries.washes(pond, flame), "a flame that reaches into it")
	var over := Pieces.new()
	over.add_circle(pond.position + Vector2(50.0, -10.0), 2.0)
	assert_false(PondQueries.washes(pond, over), "one over it")
	assert_true(pond.freeze_span(pond.position.x, pond.position.x + pond.width, 30.0))
	assert_false(PondQueries.washes(pond, flame), "on the ice: the water under it is shut off")
	pond.free()
