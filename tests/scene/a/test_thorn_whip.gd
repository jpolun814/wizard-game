extends CreatureStage

## Thorn Whip holds what its lash takes hold of: not what ice holds, and only while its caster is
## there to hold it.


## Ice holds whoever is in it where they are: the whip does not drag a frozen wizard.
func test_thorn_whip_does_not_drag_the_frozen() -> void:
	var caster := _wizard(Vector2.ZERO)
	var victim := _wizard(Vector2(200.0, 0.0))
	victim.freeze(3.0)
	await wait_physics_frames(2)
	_lab.spawn_spell("Thorn Whip", "directional", caster.center(), 0.0,
		{"gem": caster.center() + Vector2(20.0, 0.0)}, caster)
	await wait_physics_frames(45)
	assert_eq(victim.shove, Vector2.ZERO, "not yanked")
	assert_eq(victim.velocity, Vector2.ZERO, "not dragged")
	caster.free()
	victim.free()


## The whip is held by whoever cast it: it lets go when they die or are gone, whatever it was doing.
func test_thorn_whip_lets_go_when_its_caster_dies_or_is_gone() -> void:
	for how: String in ["dies in the lash", "dies", "is gone"]:
		var caster := _wizard(Vector2.ZERO)
		var victim := _wizard(Vector2(300.0, 0.0))
		await wait_physics_frames(2)
		var stamina := victim.stamina
		_whip(caster)
		await wait_physics_frames(2 if how == "dies in the lash" else 12)
		if how == "is gone":
			caster.free()
		else:
			caster.dead = true
		var shoved := victim.shove
		var dragged := victim.velocity
		await wait_physics_frames(20)
		if how == "dies in the lash":
			assert_eq(victim.stamina, stamina, how + ": not bitten")
		else:
			assert_ne(shoved, Vector2.ZERO, how + ": it was being dragged")
		assert_eq(victim.shove, shoved, how + ": not yanked after")
		assert_eq(victim.velocity, dragged, how + ": not dragged after")
		if is_instance_valid(caster):
			caster.free()
		victim.free()


func test_thorn_whip_drops_a_page_when_its_caster_dies() -> void:
	var caster := _wizard(Vector2.ZERO)
	var page := PagePickup.new()
	page.page = "Ignite"
	page.position = _spot + Vector2(300.0, 0.0)
	_lab.add_child(page)
	await wait_physics_frames(2)
	_whip(caster)
	await wait_physics_frames(12)
	var at := page.position
	assert_lt(at.x, _spot.x + 300.0, "it was being dragged")
	caster.dead = true
	await wait_physics_frames(20)
	assert_eq(page.position.x, at.x, "left where it had got to")
	page.free()
	caster.free()


func _whip(caster: Wizard) -> void:
	_lab.spawn_spell("Thorn Whip", "directional", caster.center(), 0.0,
		{"gem": caster.center() + Vector2(20.0, 0.0)}, caster)
