extends GdUnitTestSuite
## What stamina is worth to the AI (`StaminaValue`): what the same stamina could bring at a later chance. Nothing is held back by rule.


class Body:
	var stamina := 0.0
	var max_stamina := Wizard.MAX_STAMINA
	var infinite_time := 0.0


func _worked(stamina: float) -> StaminaValue:
	var body := Body.new()
	body.stamina = stamina
	var value := StaminaValue.new(body)
	for i in 12:
		value.note([[20.0, 10.0]])
		value.note([[60.0, 80.0]])  # a dear chance that brings far more
	for i in 20:
		value.update(0.8)
	return value


func test_more_stamina_is_never_worth_less() -> void:
	var value := _worked(100.0)
	var last := -1.0
	for s in range(0, 201, 10):
		assert_float(value.value(s)).is_greater_equal(last - 0.001)
		last = value.value(s)


func test_a_cost_has_a_higher_price_the_less_it_has() -> void:
	assert_float(_worked(60.0).price(60.0)).is_greater(_worked(200.0).price(60.0))


func test_nothing_costs_nothing() -> void:
	assert_float(_worked(100.0).price(0.0)).is_equal(0.0)
