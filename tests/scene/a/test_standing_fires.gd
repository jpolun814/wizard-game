extends CreatureStage

## A fire is a fire while it burns, and only where it burns: a hanging Supernova melts and lights
## what is near, and a Firewall is nothing but its foot until it is lit.


## A sun high over the floor, its age set by hand.
func _sun(age: float) -> Supernova:
	var sun := Supernova.new()
	sun.position = _spot + Vector2(0.0, -600.0)
	_lab.add_child(sun)
	sun.set_physics_process(false)
	sun._age = age
	return sun


## Whether snow lying by the sun has begun to melt.
func _melts(sun: Supernova) -> bool:
	await wait_physics_frames(2)
	var drift := SnowDrift.new()
	drift.position = sun.position + Vector2(90.0, 0.0)
	_lab.add_child(drift)
	drift.set_physics_process(false)
	drift._age = SnowDrift.SETTLE + 1.0
	drift._physics_process(1.0 / 60.0)
	var melting := drift._age >= SnowDrift.LIFE - 2.0
	drift.free()
	return melting


func test_a_supernova_is_a_fire_while_it_hangs() -> void:
	var sun := _sun(Supernova.RISE * 0.5)
	assert_false(await _melts(sun), "still swelling")
	sun._age = Supernova.RISE + 1.0
	assert_true(await _melts(sun), "hanging")
	assert_false(Elements.burning(get_tree()).has(sun), "nothing puts a sun out")
	assert_false(SpellTargets.lit_near(get_tree(), sun.position, 0.0, null),
		"not one of the lights the dark is lit by")
	sun._explode()
	assert_false(await _melts(sun), "gone")
	sun.free()


func test_a_firewall_burns_only_at_its_foot_until_it_is_lit() -> void:
	var cast := SpellCast.new(_lab, "Firewall", "shape", _spot, 0.0,
		{"line": PackedVector2Array([_spot + Vector2(-12.0, 0.0), _spot + Vector2(12.0, 0.0),
			_spot + Vector2(12.0, -1.0)])}, _lab.player)
	PlacedSpells.new(_lab)._firewall(cast)
	var wall: Firewall = _lab.get_children().filter(
		func(node: Node) -> bool: return node is Firewall)[0]
	var top := wall.global_position - Vector2(0.0, Firewall.HEIGHT * 0.5)
	var box := Rect2(top - Vector2(8.0, 8.0), Vector2(16.0, 16.0))
	var plant := FloraSpell.new()
	_lab.add_child(plant)
	await wait_physics_frames(3)
	plant._burn(1.0 / 60.0, box)
	assert_false(plant.is_burning(), "the unlit top")
	assert_eq(Elements.points_of(wall).size(), 1, "only the foot can be put out")
	assert_true(FireQueries.fire_touching(get_tree(),
		Rect2(wall.global_position + Vector2(-4.0, Firewall.HEIGHT * 0.5 - 8.0), Vector2(8.0, 8.0))),
		"the foot is a fire already")
	await wait_seconds(Firewall.WARN + 0.2)
	plant._burn(1.0 / 60.0, box)
	assert_true(plant.is_burning(), "lit")
	plant.free()
	wall.free()
