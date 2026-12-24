extends "res://tests/support/brain_test.gd"

## What an AI wizard thinks a rival may cast, before and after it has seen them pick up a page.


# --- a rival may hold what it holds itself: pages come in copies (#205) ---


func test_a_spell_it_holds_itself_may_come_from_a_rival_too() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	_me.ledger = Ledger.of([])
	var unheld: float = _brain.belief.spells_of(_rival)["Ignite"]
	_me.ledger = Ledger.of(["Ignite"])
	assert_eq(_brain.belief.spells_of(_rival).get("Ignite", 0.0), unheld,
		"its own book says nothing of theirs")


func test_a_page_it_saw_a_rival_pick_up_is_expected_though_it_holds_one() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	_me.ledger = Ledger.of(["Ignite"])
	var before: float = _brain.belief.spells_of(_rival).get("Ignite", 0.0)
	_brain.belief._page_taken_by(_rival, ["Ignite"])
	assert_true(_brain.belief.record(_rival)["holds"].has("Ignite"), "it saw them take it")
	assert_gt(_brain.belief.spells_of(_rival).get("Ignite", 0.0), before)
