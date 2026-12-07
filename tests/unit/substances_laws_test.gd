extends GdUnitTestSuite
## Layer: unit (rules, no world). CLAUDE.md rule 3: the world has laws, and they act on what a thing IS (wet, burning, oiled), never on which spell made it.
## Here: the laws of `Substances` and `Damage`, on a stand-in body (`SuiteBody`), so that no spell is named. Rules, not numbers: "twice as long" is
## read from the constants, never written here as 10.


func _body() -> SuiteBody:
	var body := SuiteBody.new()
	add_child(auto_free(body))
	return body


func test_water_puts_a_flame_out_and_leaves_the_body_wet() -> void:
	var body := _body()
	body.burning_time = 5.0
	Substances.soak(body)
	assert_bool(body.is_burning()).override_failure_message("water did not put the flame out").is_false()
	assert_bool(body.is_wet()).override_failure_message("water did not leave the body wet").is_true()


func test_a_wet_body_cannot_be_set_alight() -> void:
	var body := _body()
	Substances.soak(body)
	Substances.ignite(body)
	assert_bool(body.is_burning()).override_failure_message("a wet body was set alight").is_false()


func test_a_dry_body_is_set_alight() -> void:
	var body := _body()
	Substances.ignite(body)
	assert_bool(body.is_burning()).override_failure_message("fire did not set a dry body alight").is_true()


func test_oil_makes_a_fire_last_longer_and_burns_away() -> void:
	var plain := _body()
	var oiled := _body()
	Substances.oil(oiled)
	Substances.ignite(plain)
	Substances.ignite(oiled)
	assert_float(oiled.burning_time) \
		.override_failure_message("an oiled body burns %.1f s and a plain one %.1f s: oil did not lengthen the fire" % [oiled.burning_time, plain.burning_time]) \
		.is_greater(plain.burning_time)
	assert_bool(oiled.is_oiled()).override_failure_message("the oil did not burn away").is_false()


func test_lightning_strikes_a_wet_body_harder() -> void:
	var dry := _body()
	var wet := _body()
	Substances.soak(wet)
	assert_int(Substances.shocked(wet, 10)) \
		.override_failure_message("a wet body took no more lightning than a dry one") \
		.is_greater(Substances.shocked(dry, 10))


func test_ice_holds_a_wet_body_longer() -> void:
	var dry := _body()
	var wet := _body()
	Substances.soak(wet)
	assert_float(Substances.frozen_for(wet, 4.0)) \
		.override_failure_message("ice held a wet body no longer than a dry one") \
		.is_greater(Substances.frozen_for(dry, 4.0))


func test_washing_takes_a_flame_and_oil_off() -> void:
	var body := _body()
	body.burning_time = 5.0
	body.oiled_time = 5.0
	Substances.wash(body)
	assert_bool(body.is_burning() or body.is_oiled()).override_failure_message("washing left a flame or oil on the body").is_false()


func test_a_blow_of_heat_sets_a_dry_body_alight_and_one_of_lightning_does_not() -> void:
	var hot := _body()
	var shocked := _body()
	Damage.laws(hot, 5, Damage.HEAT)
	Damage.laws(shocked, 5, Damage.LIGHTNING)
	assert_bool(hot.is_burning()).override_failure_message("a blow of heat did not set the body alight").is_true()
	assert_bool(shocked.is_burning()).override_failure_message("a blow of lightning set the body alight").is_false()


func test_force_breaks_ice_and_cold_does_not() -> void:
	assert_bool(Damage.shatters(Damage.FORCE)).override_failure_message("force does not shatter ice").is_true()
	assert_bool(Damage.shatters(Damage.COLD)).override_failure_message("cold shatters ice").is_false()
