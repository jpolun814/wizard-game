extends CreatureStage

## A spell that leaves the staff's gem finds someone who stands closer than the gem, and does not
## start beyond a wall the gem is through.

const GEM := Vector2(56.0, -8.0)  # a long staff's gem, from the middle of the body
const FROM_THE_GEM := ["Jolt", "Eldritch Blast", "Thorn Whip", "Ignite", "Lodestone", "Bat Swarm",
	"Water Jet"]


func _cast(spell: String, by: Wizard) -> void:
	_lab.spawn_spell(spell, "directional", by.center(), 0.0,
		{"gem": by.center() + GEM, "spread": 0.2, "reach": 300.0, "length": 100.0}, by)


func _clear_spells(caster: Wizard) -> void:
	for spell: String in caster.made:
		for node: Variant in caster.made[spell]:
			if is_instance_valid(node):
				(node as Node).free()
	caster.made.clear()


func test_strikes_whoever_is_closer_than_the_gem() -> void:
	var caster := _wizard(Vector2.ZERO)
	caster.facing = 1.0
	WizardShow.animate(caster, 0.0)
	for spell: String in FROM_THE_GEM:
		for gap: float in [10.0, 20.0, 30.0, 50.0]:
			var rival := _wizard(Vector2(gap, 0.0))
			await wait_physics_frames(2)
			_cast(spell, caster)
			await wait_physics_frames(16)
			assert_true(_lost(rival) > 0 or rival.shove != Vector2.ZERO or rival.is_burning(),
				"%s at %d" % [spell, gap])
			_clear_spells(caster)
			rival.free()
	caster.free()


## Someone at the caster's back is not in the way: nothing starts from the body for their sake.
func test_spares_whoever_is_behind() -> void:
	var caster := _wizard(Vector2.ZERO)
	caster.facing = 1.0
	for spell: String in FROM_THE_GEM + ["Frostbolt", "Pebble", "Barbs"]:
		for gap: float in [-10.0, -20.0]:
			var behind := _wizard(Vector2(gap, 0.0))
			await wait_physics_frames(2)
			_cast(spell, caster)
			await wait_physics_frames(12)
			assert_true(_lost(behind) == 0 and behind.shove == Vector2.ZERO, "%s at %d" % [spell, gap])
			_clear_spells(caster)
			behind.free()
	caster.free()


func test_starts_on_its_own_side_of_a_wall() -> void:
	var caster := _wizard(Vector2.ZERO)
	caster.facing = 1.0
	_wall(Vector2(34.0, 0.0))
	var beyond := _wizard(Vector2(90.0, 0.0))
	await wait_physics_frames(30)
	for spell: String in FROM_THE_GEM:
		TestStage.reset_wizard(beyond, _spot + Vector2(90.0, 0.0))
		beyond.shove = Vector2.ZERO
		_cast(spell, caster)
		await wait_physics_frames(12)
		assert_true(_lost(beyond) == 0 and beyond.shove == Vector2.ZERO, spell)
		_clear_spells(caster)
	_lab.spawn_spell("Fireworks", "shape", _spot + Vector2(400.0, -40.0), 0.0,
		{"gem": caster.center() + GEM}, caster)
	await wait_physics_frames(8)
	for shot: Node in get_tree().get_nodes_in_group("shots"):
		assert_lt((shot as Node2D).global_position.x, _spot.x + 40.0, "Fireworks")
	caster.free()
	beyond.free()


## How much of their stamina a wizard has lost.
func _lost(wizard: Wizard) -> int:
	return roundi(Wizard.MAX_STAMINA - wizard.max_stamina)


## The sphere is conjured at the gem as other spells are: whoever is nearer than that, or a wall in
## between, is not passed by, and it does not burn its caster while still inside them.
func test_flaming_sphere_starts_where_it_finds_whoever_is_close() -> void:
	for node: Node in get_tree().get_nodes_in_group("fires"):
		if node is FireworkSparks:
			node.free()  # (still raining from the test before)
	var caster := _wizard(Vector2.ZERO)
	caster.facing = 1.0
	WizardShow.animate(caster, 0.0)
	for gap: float in [10.0, 20.0, 30.0]:
		var rival := _wizard(Vector2(gap, 0.0))
		caster.max_stamina = Wizard.MAX_STAMINA
		await wait_physics_frames(2)
		_cast("Flaming Sphere", caster)
		await wait_physics_frames(40)
		assert_gt(_lost(rival), 0, "rival at %d" % gap)
		assert_eq(_lost(caster), 0, "caster, rival at %d" % gap)
		_clear_spells(caster)
		rival.free()
	_wall(Vector2(34.0, 0.0))
	var beyond := _wizard(Vector2(90.0, 0.0))
	await wait_physics_frames(30)
	caster.max_stamina = Wizard.MAX_STAMINA
	_cast("Flaming Sphere", caster)
	await wait_physics_frames(2)
	for ball: Node in caster.made["Flaming Sphere"]:
		assert_lt((ball as Node2D).global_position.x, _spot.x + 34.0, "on its own side of the wall")
	_clear_spells(caster)
	beyond.free()
	caster.free()


## It rolls out of its caster and on; from then on it burns them as it does anyone.
func test_flaming_sphere_burns_its_caster_once_clear_of_them() -> void:
	var caster := _wizard(Vector2.ZERO)
	var ball := FlamingSphere.new()
	ball.caster = caster
	ball.position = caster.center()
	_lab.add_child(ball)
	await wait_physics_frames(20)
	assert_eq(_lost(caster), 0, "not while it is leaving them")
	ball.direction = -1.0
	await wait_physics_frames(40)
	assert_gt(_lost(caster), 0, "but when it comes back")
	ball.free()
	caster.free()


## A Gust reaches from the caster's body on: whoever is pressed against them is blown, and neither
## they nor anyone behind them is.
func test_gust_blows_whoever_is_pressed_against_the_caster() -> void:
	var caster := _wizard(Vector2.ZERO)
	WizardShow.animate(caster, 0.0)
	for side: float in [1.0, -1.0]:
		caster.facing = side
		for gap: float in [0.0, 10.0, 20.0, -10.0, -20.0]:
			var rival := _wizard(Vector2(gap * side, 0.0))
			caster.shove = Vector2.ZERO
			await wait_physics_frames(2)
			_lab.spawn_spell("Gust", "directional", caster.center(), 0.0 if side > 0.0 else PI,
				{"gem": caster.center() + Vector2(GEM.x * side, GEM.y)}, caster)
			await wait_physics_frames(8)
			var what := "%d px, facing %d" % [gap, side]
			if gap >= 0.0:
				assert_ne(rival.shove, Vector2.ZERO, "in the way at " + what)
				assert_eq(caster.shove, Vector2.ZERO, "the caster, " + what)
			else:
				assert_eq(rival.shove, Vector2.ZERO, "behind at " + what)
			_clear_spells(caster)
			rival.free()
	caster.free()
