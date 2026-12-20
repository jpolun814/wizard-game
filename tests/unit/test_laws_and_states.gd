extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")


func _make_wizard() -> Wizard:
	var body: Wizard = WIZARD_SCENE.instantiate()
	add_child(body)
	return body


func test_damage_laws_shock_wet_and_heat_ignites() -> void:
	var body := _make_wizard()
	body.wet_time = 3.0
	var shocked := Damage.laws(body, 20, Damage.LIGHTNING)
	assert_eq(shocked, roundi(20 * Substances.SHOCK))
	body.wet_time = 0.0

	var burned := Damage.laws(body, 10, Damage.HEAT)
	assert_eq(burned, 10)
	assert_gt(body.burning_time, 0.0)

	assert_true(Damage.shatters(Damage.FORCE))
	assert_false(Damage.shatters(Damage.HEAT))
	assert_eq(Damage.kind_of("Fire"), Damage.HEAT)
	assert_eq(Damage.kind_of("Water"), Damage.COLD)
	body.free()


func test_substances_oil_burn_soak_wash_and_freeze() -> void:
	var body := _make_wizard()
	Substances.oil(body, 10.0)
	assert_gt(body.oiled_time, 0.0)
	Substances.ignite(body, 5.0)
	assert_almost_eq(body.burning_time, 5.0 * Substances.OILED_BURN, 0.05)

	Substances.soak(body, 6.0)
	assert_eq(body.burning_time, 0.0)
	assert_gt(body.wet_time, 0.0)
	assert_almost_eq(Substances.frozen_for(body, 2.0), 2.0 * Substances.FREEZE_WET, 0.01)

	Substances.oil(body, 4.0)
	Substances.wash(body)
	assert_eq(body.oiled_time, 0.0)
	assert_eq(body.burning_time, 0.0)
	body.free()


func test_body_states_and_mending_lines() -> void:
	for state: String in BodyStates.TABLE:
		var pace := BodyStates.pace(state)
		var fall := BodyStates.fall(state)
		var _jumps := BodyStates.jumps(state)
		assert_gt(pace, 0.0, "State %s pace must be > 0" % state)
		assert_gt(fall, 0.0, "State %s fall speed must be > 0" % state)

	for chant_id: String in Mending.CHANTS:
		assert_ne(Mending.line_of(chant_id), "", "Empty Mending.line_of for %s" % chant_id)
