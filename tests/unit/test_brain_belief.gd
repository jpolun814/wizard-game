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


# --- a spell with no record is not one that is never cast (#209) ---


func test_every_attack_has_a_chance_before_any_is_seen() -> void:
	var chances := BrainBelief.chances({}, 0)
	for name: String in SpellData.that_strike():
		assert_gt(chances.get(name, 0.0), 0.0, name)


func test_an_unrecorded_page_seen_taken_is_expected() -> void:
	for name: String in ["Slam", "Lodestone", "Fireworks", "Bat Swarm"]:
		var unseen: float = BrainBelief.chances({}, 0)[name]
		assert_gt(BrainBelief.chances({}, 0, {name: true})[name], unseen, name)


func test_an_unrecorded_spell_is_taken_to_be_cast_as_often_as_spells_are() -> void:
	var shares: Dictionary = BrainPriors.data()["spell_share"]
	var total := 0.0
	var recorded := 0
	for name: String in SpellData.spells:
		if shares.has(name):
			total += float(shares[name])
			recorded += 1
			assert_eq(BrainPriors.spell_share(name), float(shares[name]), name)
	for name: String in SpellData.spells:
		if not shares.has(name):
			assert_almost_eq(BrainPriors.spell_share(name), total / recorded, 0.000001, name)
