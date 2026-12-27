extends GutTest

## The tutorial's dark tunnel hides its spikes by being dark, and nothing else: they are always
## drawn. Without a light or Darkvision no light of any kind reaches them on this screen; with
## Darkvision the person's sight does.

const TUNNEL_COL := 160  # the middle strip of spikes

var _tutorial: Tutorial


func before_all() -> void:
	var host := MatchHost.new()
	add_child(host)
	_tutorial = preload("res://scenes/tutorial.tscn").instantiate()
	_tutorial.host = host
	_tutorial.state = host.state
	host.current = _tutorial
	host.add_child(_tutorial)
	await wait_physics_frames(3)
	_tutorial.player.grace = 100000.0  # (it stands on the spikes)
	_tutorial.player.global_position = Vector2(ArenaGen.column_x(TUNNEL_COL),
		ArenaGen.GROUND_Y - 20.0)
	await wait_seconds(0.5)  # (the dark settles in as the wizard goes under)


func after_all() -> void:
	_tutorial.get_parent().free()


func test_the_spikes_are_seen_by_darkvision_and_not_without_it() -> void:
	var spikes := _spikes_near(_tutorial.player.global_position)
	assert_gt(spikes.size(), 0, "there are spikes here")
	for spike: Sprite2D in spikes:
		assert_true(spike.is_visible_in_tree() and spike.modulate.a == 1.0, "drawn in full")
	var dark := get_tree().get_first_node_in_group("darkness") as CanvasModulate
	assert_true(dark.visible and dark.color.get_luminance() < 0.01, "the tunnel is pitch dark")
	assert_eq(_lit(spikes), 0, "nothing lights them")

	var rival := ArenaSpawns.add_wizard(_tutorial, "hooded", _tutorial.player.global_position)
	_tutorial.rituals.give_sight(rival)
	await wait_physics_frames(2)
	assert_eq(_lit(spikes), 0, "another wizard's sight lights nothing on this screen")
	rival.free()

	_tutorial.rituals.give_sight(_tutorial.player)
	await wait_physics_frames(2)
	assert_eq(_lit(spikes), spikes.size(), "the person's own sight shows them")


func _spikes_near(at: Vector2) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for bed: SpikeBed in _tutorial.find_children("*", "Area2D", false, false).filter(
			func(node: Node) -> bool: return node is SpikeBed):
		for sprite: Node in bed.get_children():
			if sprite is Sprite2D and absf(sprite.global_position.x - at.x) < 3 * ArenaGen.TILE:
				out.append(sprite)
	return out


## How many of these are within the reach of a light that is on.
func _lit(spikes: Array[Sprite2D]) -> int:
	var lights := _tutorial.get_parent().find_children("*", "PointLight2D", true, false).filter(
		func(light: PointLight2D) -> bool: return light.enabled and light.is_visible_in_tree())
	return spikes.filter(func(spike: Sprite2D) -> bool:
		return lights.any(func(light: PointLight2D) -> bool:
			var reach := light.texture.get_width() * 0.5 * light.texture_scale
			return light.global_position.distance_to(spike.global_position) < reach)).size()
