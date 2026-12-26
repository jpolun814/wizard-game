extends CreatureStage

## A Sinkhole stays on the map for good, so it is never dug deeper than a wizard's jump clears,
## whatever its level (#407).

const TOP_LEVEL := 30


## Keys that only jump, when told to.
class JumpKey extends PersonInput:
	var wanted := false

	func record(tick: int) -> InputRecord:
		var made := InputRecord.new()
		made.tick = tick
		made.jump = wanted
		wanted = false
		return made


## The deepest pit a cast at this level can dig: a straight-sided U drawn far deeper than any limit.
func _fit(level: int) -> Dictionary:
	var drawn := PackedVector2Array()
	for point: Vector2 in [Vector2(-60.0, 0.0), Vector2(-60.0, 600.0), Vector2(60.0, 600.0),
			Vector2(60.0, 0.0)]:
		for k in 12:
			drawn.append(_spot + point.lerp(Vector2(point.x, 600.0), float(k) / 12.0))
	return Sinkhole.fit(_lab.get_world_2d(), drawn, Motion.of_level("Sinkhole", "pit", level))


## How high above where it stood a wizard's feet get in one full jump.
func _leap(wizard: Wizard) -> float:
	var keys := JumpKey.new(wizard)
	wizard.keys = keys
	wizard.set_physics_process(true)
	await wait_physics_frames(30)
	var from := wizard.global_position.y
	var highest := from
	keys.wanted = true
	for tick in 60:
		await wait_physics_frames(1)
		highest = minf(highest, wizard.global_position.y)
	return from - highest


func test_no_level_digs_deeper_than_a_jump_clears() -> void:
	var wizard := _wizard(Vector2(-200.0, 0.0))
	var height: float = await _leap(wizard)
	assert_gt(height, 100.0, "it jumped")
	for level in range(1, TOP_LEVEL + 1):
		assert_lt(float(_fit(level)["depth"]), height, "level %d" % level)
	wizard.free()


## The level still grows the pit, up to what can be jumped out of.
func test_a_level_still_deepens_the_pit() -> void:
	assert_eq(float(_fit(1)["depth"]), 120.0)
	assert_gt(float(_fit(2)["depth"]), 120.0)


## The seal promises no more depth than is dug: its lines for the least and for the most depth.
func test_the_seal_promises_the_depth_that_is_dug() -> void:
	var spell: Spell = SpellData.spells["Sinkhole"]
	for level: int in [2, 5, TOP_LEVEL]:
		var lines := spell.level_lines(level)
		var most := lines[2].to_float()  # "+5% deep"
		assert_almost_eq(120.0 * (1.0 + most / 100.0), float(_fit(level)["depth"]), 0.1, lines[2])
		var least := lines[1].to_float()
		assert_lt(56.0 * (1.0 + least / 100.0), float(_fit(level)["depth"]) + 0.1, lines[1])


func test_a_wizard_jumps_out_of_the_deepest_pit() -> void:
	var fit := _fit(TOP_LEVEL)
	var rim := _spot.y
	assert_true(_lab.terrain().dig(fit["spot"], fit["half_width"], fit["depth"], fit["profile"]))
	await wait_physics_frames(3)
	var wizard := _wizard(Vector2(0.0, float(fit["depth"]) - 2.0))
	var height: float = await _leap(wizard)
	assert_almost_eq(wizard.global_position.y, rim + float(fit["depth"]), 6.0, "from its floor")
	assert_gt(height, float(fit["depth"]), "its feet come above the rim")
	wizard.free()
