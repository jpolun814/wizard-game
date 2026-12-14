extends GdUnitTestSuite
## Layer: scene (a real world is run frame by frame, from the seed).
## Here: an AI wizard knows of a thing in the world only as it last saw it (docs/handoff/29_authoritative_server.md, Stage 5,
## `BrainNotice.known` and `Sighting`). A person who looks away does not see a page taken or a ring fade: the page is still
## there to them until they look at the place again. And a rival's chant or death is learned by seeing it.
## Each test names the bug it guards; the control in each is the same thing in plain sight, so a blind probe cannot pass.
## One world serves the file, opened once in before() (docs/handoff/32_faster_tests.md, step 5). Two wizards keep their
## brains; every other wizard's brain is turned off.

const SETTLE_FRAMES := 30
const MOB_RISE_FRAMES := 120  # a creature takes no blow while it rises
const AWAY := 2600.0  # farther than any screen shows (the view is about 850 px across)

var world: World = null
var first: Wizard = null
var second: Wizard = null


func before_test() -> void:
	Net.dedicated = true  # (set back in after_test: the autoload outlives the test)


func after_test() -> void:
	Net.dedicated = false


func before() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	world = host.current as World
	var brained: Array[Wizard] = []
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard.brain != null and wizard.nav != null:
			brained.append(wizard)
	if brained.size() >= 2:
		first = brained[0]
		second = brained[1]
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != first and wizard != second:
			wizard.brain = null


## A point in this wizard's sight, near it; Vector2.INF when it sees none.
func _in_sight(wizard: Wizard) -> Vector2:
	for offset: Vector2 in [Vector2(60, 0), Vector2(-60, 0), Vector2(0, -60), Vector2(120, 0), Vector2(-120, 0)]:
		if wizard.eyes.sees_point(wizard.center() + offset):
			return wizard.center() + offset
	return Vector2.INF


## The record the AI keeps of this page, or null when it has none (the world has pages of its own).
func _record_of(wizard: Wizard, id: int) -> SeenPage:
	for row: SeenPage in wizard.brain.notice.known(&"pages"):
		if row.node_id == id:
			return row
	return null


func _page_at(spot: Vector2) -> PagePickup:
	var page := PagePickup.new()
	page.page = SpellData.spells.keys()[0]
	world.add_child(page)
	page.global_position = spot
	return page


func test_a_page_taken_while_it_looked_away_is_still_there_to_the_ai_until_it_sees_the_place() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard with a brain and a map of ways").is_not_null()
	if first == null:
		return
	var spot := _in_sight(first)
	assert_bool(spot != Vector2.INF).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
	if spot == Vector2.INF:
		return
	var home := first.global_position
	var page := _page_at(spot)
	await SuiteRoom.frames(self, 2)
	var id := page.get_instance_id()
	var record := _record_of(first, id)
	assert_object(record).override_failure_message("a page in plain sight is not known to the AI: the probe is blind").is_not_null()
	if record == null:
		return
	assert_bool(record.gives(first.ledger)).override_failure_message("the AI sees a page it has not read and is told there is nothing on it").is_true()
	# it looks away, and the page is taken
	first.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	assert_bool(first.eyes.sees_point(spot)).override_failure_message("the page is still in the AI's sight: the test did not look away").is_false()
	page.queue_free()
	await SuiteRoom.frames(self, 2)
	assert_object(_record_of(first, id)) \
		.override_failure_message("the AI knows a page was taken from a place it was not looking at (it should still believe in it)").is_not_null()
	assert_bool(record.believed).override_failure_message("the record of the page was dropped before the AI saw the place").is_true()
	# it looks again
	first.global_position = home
	await SuiteRoom.frames(self, 2)
	assert_object(_record_of(first, id)) \
		.override_failure_message("the AI has looked at the place and still believes in a page that is gone").is_null()
	assert_bool(record.believed).override_failure_message("a page seen gone is still believed").is_false()


func test_a_page_that_stays_is_seen_where_it_is_when_the_ai_looks_again() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard with a brain").is_not_null()
	if second == null:
		return
	var spot := _in_sight(second)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := second.global_position
	var page := _page_at(spot)
	await SuiteRoom.frames(self, 2)
	var record := _record_of(second, page.get_instance_id())
	assert_object(record).override_failure_message("a page in plain sight is not known to the AI: the probe is blind").is_not_null()
	if record == null:
		return
	var first_place := record.global_position
	second.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	page.global_position = spot + Vector2(0.0, -300.0)  # it moves while unseen
	await SuiteRoom.frames(self, 2)
	assert_vector(record.global_position) \
		.override_failure_message("the AI knows where a page is now, though it has not looked since it moved").is_equal(first_place)
	second.global_position = home
	page.global_position = spot
	await SuiteRoom.frames(self, 2)
	var again := _record_of(second, page.get_instance_id())
	assert_object(again).override_failure_message("the AI lost a page it looked at again").is_not_null()
	if again != null:
		assert_vector(again.global_position) \
			.override_failure_message("the AI looked at the page again and does not know where it is now").is_equal(spot)
	page.queue_free()
	await SuiteRoom.frames(self, 2)


func test_a_rivals_words_are_not_read_by_an_ai_that_cannot_see_them() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var other: Wizard = null
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != first and not first.eyes.sees_wizard(wizard):
			other = wizard
			break
	assert_object(other).override_failure_message("every other wizard is in the AI's sight: the test has nobody to look away from").is_not_null()
	if other == null:
		return
	other.shown_words = "ig"
	var heard: bool = first.brain.belief.chanting(other)
	other.shown_words = ""
	assert_bool(heard).override_failure_message("the AI reads the words over the head of a rival it cannot see").is_false()


func test_a_rival_in_sight_who_is_chanting_is_read() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if first == null or second == null:
		return
	var spot := _in_sight(first)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := second.global_position
	second.global_position = spot
	await SuiteRoom.frames(self, 2)
	assert_bool(first.eyes.sees_wizard(second)).override_failure_message("the rival put beside the AI is not in its sight").is_true()
	second.shown_words = "ig"
	var heard: bool = first.brain.belief.chanting(second)
	second.shown_words = ""
	second.global_position = home
	assert_bool(heard).override_failure_message("the AI cannot read the words over a rival's head in plain sight: the probe is blind").is_true()


func test_how_a_rival_moves_is_what_the_ai_saw_and_is_not_known_unseen() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if first == null or second == null:
		return
	var spot := _in_sight(first)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := second.global_position
	var step := 1.0 / float(Engine.physics_ticks_per_second)
	# a rival in plain sight that moves 5 px between two looks is seen to go 5 px a tick
	second.global_position = spot
	first.brain.sight.look_about(step)
	second.global_position = spot + Vector2(5.0, 0.0)
	first.brain.sight.look_about(step)
	var seen_pace: Vector2 = first.brain.sight.seen_velocity(second)
	assert_float(seen_pace.x).override_failure_message("the AI does not see a rival move between two looks: the probe is blind").is_equal_approx(5.0 / step, 1.0)
	# one it cannot see, whatever it is really doing, is not known to be moving
	second.global_position = home
	second.velocity = Vector2(900.0, 0.0)
	var unseen := first.eyes.sees_wizard(second)
	first.brain.sight.look_about(step)
	var guess: Vector2 = first.brain.sight.seen_velocity(second)
	second.velocity = Vector2.ZERO
	assert_bool(unseen).override_failure_message("the rival is still in the AI's sight: the test did not look away").is_false()
	assert_float(guess.x).override_failure_message("the AI knows how fast a rival it cannot see is going").is_equal_approx(seen_pace.x, 1.0)


func test_a_ring_of_silence_taken_while_the_ai_looked_away_is_still_believed_in() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var spot := _in_sight(second)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := second.global_position
	var ring := Silence.new()
	world.add_child(ring)
	ring.global_position = spot
	await SuiteRoom.frames(self, 2)
	var id := ring.get_instance_id()
	var seen := false
	for row: Sighting in second.brain.notice.known(&"silences"):
		seen = seen or row.node_id == id
	assert_bool(seen).override_failure_message("a ring in plain sight is not known to the AI: the probe is blind").is_true()
	second.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	ring.queue_free()
	await SuiteRoom.frames(self, 2)
	var believed := false
	for row: Sighting in second.brain.notice.known(&"silences"):
		believed = believed or row.node_id == id
	second.global_position = home
	await SuiteRoom.frames(self, 2)
	var after := false
	for row: Sighting in second.brain.notice.known(&"silences"):
		after = after or row.node_id == id
	assert_bool(believed).override_failure_message("the AI knows a ring faded in a place it was not looking at").is_true()
	assert_bool(after).override_failure_message("the AI looked at the place and still believes in a ring that is gone").is_false()


func test_the_scent_of_a_hunters_mark_gives_the_ai_a_way_and_not_a_place() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var hunted: Wizard = null
	var arrow: Dictionary = HuntersMark.arrow(get_tree(), first)
	if not arrow.is_empty():
		hunted = arrow["wizard"]
	assert_object(hunted).override_failure_message("the mark points at nobody: the probe is blind").is_not_null()
	if hunted == null:
		return
	var home := hunted.global_position
	hunted.global_position = first.global_position + Vector2(AWAY, 300.0)
	await SuiteRoom.frames(self, 2)
	var out_of_sight := not first.eyes.sees_wizard(hunted)
	first.brain.scent = 5.0
	first.brain.sight.look_about(0.016)
	var thought: Vector2 = first.brain.sight.seen_feet(hunted)
	var truth: Vector2 = hunted.global_position
	var way: Vector2 = (truth - first.center()).normalized()
	var guess_way: Vector2 = (thought + WizardShow.center_offset() - first.eyes.center()).normalized()
	var on_screen: bool = first.eyes.rect().grow(2.0).has_point(thought + WizardShow.center_offset())
	first.brain.picture.refresh()
	var shown_seen := false
	for foe: Dictionary in first.brain.picture.foes:
		if foe["w"] == hunted:
			shown_seen = bool(foe["seen"])
	first.brain.scent = 0.0
	hunted.global_position = home
	assert_bool(shown_seen).override_failure_message("the AI takes a rival it only has an arrow to for one it sees (and reads its state)").is_false()
	assert_bool(out_of_sight).override_failure_message("the hunted wizard is still in the AI's sight: the test did not put them away").is_true()
	assert_bool(thought.distance_to(truth) > 500.0).override_failure_message("the scent gave the AI where a rival stands, not only the way to them").is_true()
	assert_bool(on_screen).override_failure_message("the scent put the rival somewhere but where the arrow is, at the edge of the screen").is_true()
	assert_float(way.dot(guess_way)).override_failure_message("the AI was not pointed the way the rival lies").is_greater(0.95)


func _creature_in_sight(wizard: Wizard) -> Mob:
	var spot := _in_sight(wizard)
	if spot == Vector2.INF:
		return null
	return ArenaSpawns.add_mob(wizard.get_parent() as Arena, "basic", spot) as Mob


func test_how_tough_a_creature_is_learned_from_the_blows_the_ai_sees_it_take() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	# The AI under test must not fight the creature while it rises (it did, at seed 2: a spell of its own
	# took the creature from 30 to -15 hit points before the test's blow). Its brain is switched off for the
	# wait, and its belief is read through the kept brain: the tracker listens through the wizard's eyes.
	var mind: WizardBrain = first.brain
	first.brain = null
	var mob := _creature_in_sight(first)
	if mob == null:
		first.brain = mind
		assert_object(mob).override_failure_message("no creature could be put in the AI's sight: the probe is blind").is_not_null()
		return
	await SuiteRoom.frames(self, MOB_RISE_FRAMES)
	assert_int(mob.hp).override_failure_message("the creature was hurt before the test's blow: it has %d of %d" % [mob.hp, mob.max_hp]).is_equal(mob.max_hp)
	var before: float = mind.creatures.hp_of(mob)
	assert_bool(first.eyes.sees_node(mob)).override_failure_message("the creature is not in the AI's sight").is_true()
	mob.take_damage(10)
	var after: float = mind.creatures.hp_of(mob)
	var truth := float(mob.hp)
	mob.queue_free()
	first.brain = mind
	assert_float(before).override_failure_message("the AI knew a creature's hit points before it had seen one hurt").is_not_equal(30.0)
	assert_float(after).override_failure_message("the AI did not learn from a blow it saw what the creature holds").is_equal_approx(truth, 1.0)


func test_a_blow_on_a_creature_the_ai_did_not_see_teaches_it_nothing() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var mob := _creature_in_sight(second)
	assert_object(mob).override_failure_message("no creature could be put in the AI's sight: the probe is blind").is_not_null()
	if mob == null:
		return
	await SuiteRoom.frames(self, MOB_RISE_FRAMES)
	var home := second.global_position
	second.brain.creatures.hp_of(mob)
	second.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	mob.take_damage(10)
	second.global_position = home
	await SuiteRoom.frames(self, 2)
	var guess: float = second.brain.creatures.hp_of(mob)
	var truth := float(mob.hp)
	mob.queue_free()
	assert_float(guess).override_failure_message("the AI knows what a creature holds from a blow it did not see").is_not_equal(truth)


func test_how_much_of_a_gate_has_gone_is_known_only_as_it_was_last_seen() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var spot := _in_sight(first)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := first.global_position
	var entry := {"gone": [true, false, false]}
	var notice: BrainNotice = first.brain.notice
	assert_int(notice.gate_pieces_gone(entry, spot)).override_failure_message("the AI cannot count the pieces gone from a gate in plain sight: the probe is blind").is_equal(1)
	first.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	entry["gone"] = [true, true, true]
	var unseen := notice.gate_pieces_gone(entry, spot)
	first.global_position = home
	await SuiteRoom.frames(self, 2)
	var seen_again := notice.gate_pieces_gone(entry, spot)
	assert_int(unseen).override_failure_message("the AI counts the pieces that fell from a gate it was not looking at").is_equal(1)
	assert_int(seen_again).override_failure_message("the AI looked at the gate again and did not count what had gone").is_equal(3)


func test_the_end_of_the_sky_is_known_only_once_it_is_felt() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var sky := SkyBrain.new(second, world.state.dice, world.state.plan_budget)
	var shown := (second.get_parent() as Arena).view_limits
	var before := sky.air_box()
	assert_float(before.end.x).override_failure_message("a brain that has felt nothing is told where the sky ends").is_equal(shown.end.x)
	var at := second.global_position
	second.edge_touch = Vector2(1.0, 0.0)  # the end of the sky pushed it back from the right
	sky.feel_the_edge()
	second.edge_touch = Vector2.ZERO
	var felt := sky.air_box()
	assert_float(felt.end.x).override_failure_message("the end of the sky was felt and is not known").is_equal_approx(at.x, 1.0)
	assert_float(felt.position.x).override_failure_message("an end felt on the right moved the left end").is_equal(shown.position.x)


func test_the_ground_is_looked_at_only_where_the_screen_shows_it() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var ground: BrainGround = first.brain.ground
	for waited in 600:  # (the control needs it standing on the ground, which an earlier test may have left it off)
		if first.is_on_floor():
			break
		await SuiteRoom.frames(self, 1)
	var view := first.eyes.rect()
	var here := first.global_position
	# (control) straight down from the wizard, on its screen, finds the ground
	var near := ground.look_along(here, here + Vector2(0.0, 2000.0), 1 | 16, [first.get_rid()])
	assert_bool(near.is_empty()).override_failure_message("the AI sees no ground under its own feet: the probe is blind").is_false()
	# a line far off the screen is moved to the screen's edge: no ground beyond it is read
	var far := ground.look_along(here + Vector2(AWAY, -100.0), here + Vector2(AWAY, 2000.0), 1 | 16)
	if not far.is_empty():
		assert_bool(view.grow(1.0).has_point(far["position"])).override_failure_message("the AI read ground off its screen").is_true()
	var spot := ground.over_ground(AWAY)
	assert_float(spot.y).override_failure_message("the ground far off the screen has a height the AI can read").is_less_equal(view.end.y)


func _held(wizard: Wizard, group: StringName, id: int) -> Sighting:
	for row: Sighting in wizard.brain.notice.known(group):
		if row.node_id == id:
			return row
	return null


func test_a_snail_that_goes_while_the_ai_looks_away_is_still_believed_in_until_it_sees_the_place() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var spot := _in_sight(first)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := first.global_position
	var snail := InvincibleSnail.new()
	snail.caster = second
	snail.target = second
	world.add_child(snail)
	snail.global_position = spot
	await SuiteRoom.frames(self, 2)
	var id := snail.get_instance_id()
	var record := _held(first, &"snails", id)
	assert_object(record).override_failure_message("a snail in plain sight is not known to the AI: the probe is blind").is_not_null()
	if record == null:
		return
	assert_bool(record.facts.has("target")).override_failure_message("the record of a snail does not say whom it hunts").is_true()
	first.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	snail.free()
	await SuiteRoom.frames(self, 2)
	var believed := _held(first, &"snails", id) != null
	first.global_position = home
	await SuiteRoom.frames(self, 2)
	var after := _held(first, &"snails", id) != null
	assert_bool(believed).override_failure_message("the AI knows a snail went from a place it was not looking at").is_true()
	assert_bool(after).override_failure_message("the AI looked at the place and still believes in a snail that is gone").is_false()


func test_a_portal_that_closes_while_the_ai_looks_away_is_still_believed_in_until_it_sees_the_place() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var spot := _in_sight(second)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := second.global_position
	var portal := FieldPortal.new()
	world.add_child(portal)
	portal.global_position = spot
	await SuiteRoom.frames(self, 2)
	var id := portal.get_instance_id()
	assert_object(_held(second, &"field_portals", id)).override_failure_message("a portal in plain sight is not known to the AI: the probe is blind").is_not_null()
	second.global_position = home + Vector2(AWAY, 0.0)
	await SuiteRoom.frames(self, 2)
	portal.free()
	await SuiteRoom.frames(self, 2)
	var believed := _held(second, &"field_portals", id) != null
	second.global_position = home
	await SuiteRoom.frames(self, 2)
	var after := _held(second, &"field_portals", id) != null
	assert_bool(believed).override_failure_message("the AI knows a portal closed in a place it was not looking at").is_true()
	assert_bool(after).override_failure_message("the AI looked at the place and still believes in a portal that is gone").is_false()


func test_a_rivals_death_is_learned_by_seeing_the_body() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if first == null or second == null:
		return
	var spot := _in_sight(first)
	if spot == Vector2.INF:
		assert_bool(false).override_failure_message("no point near the AI wizard is in its sight: the control cannot run").is_true()
		return
	var home := second.global_position
	var step := 1.0 / float(Engine.physics_ticks_per_second)
	second.global_position = spot
	first.brain.sight.look_about(step)
	var id := second.get_instance_id()
	assert_bool(first.brain.sight.known.has(id)).override_failure_message("a rival in plain sight is not known to the AI: the probe is blind").is_true()
	# it dies where the AI does not look: it is still thought to be there
	second.global_position = first.global_position + Vector2(AWAY, 0.0)
	second.dead = true
	first.brain.sight.look_about(step)
	var unseen_death: bool = first.brain.sight.known.has(id)
	# the body is in its sight: it knows
	second.global_position = spot
	first.brain.sight.look_about(step)
	var seen_death: bool = first.brain.sight.known.has(id)
	second.dead = false
	second.global_position = home
	assert_bool(unseen_death).override_failure_message("the AI knows a rival died where it was not looking").is_true()
	assert_bool(seen_death).override_failure_message("the AI sees the fallen body and still thinks the rival lives").is_false()


func test_the_time_left_of_a_rivals_stroke_is_what_the_ai_watched_not_the_pens_clock() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var picture: BrainPicture = first.brain.picture
	picture.taken_in(987654)  # (the stroke comes on its screen now)
	var begun: float = picture.stroke_left("", 987654)
	first.brain.clock += 0.2
	var later: float = picture.stroke_left("", 987654)
	first.brain.clock -= 0.2
	assert_float(begun).override_failure_message("the AI has no idea how long a stroke takes: the probe is blind").is_greater(0.2)
	assert_float(begun - later).override_failure_message("the time left of a stroke does not run down with the time watched").is_equal_approx(0.2, 0.001)


func test_darkness_is_the_light_on_the_ais_own_screen() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var home := second.global_position
	var day: bool = second.brain.picture.in_dark()
	second.global_position = home + Vector2(0.0, 9000.0)  # far under the ground
	var deep: bool = second.brain.picture.in_dark()
	second.global_position = home
	assert_bool(day).override_failure_message("the AI thinks it is dark in the open day: the probe is blind").is_false()
	assert_bool(deep).override_failure_message("the AI does not find it dark far under the ground").is_true()


func test_the_count_to_a_collapse_starts_when_the_ai_feels_it_and_ignores_the_worlds_clock() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var stages: Object = world.stages
	var goals: BrainGoals = first.brain.goals
	stages.set("_in", 30.0)  # the world begins to shake
	goals.feel_the_shaking()
	var clock: float = first.brain.clock
	first.brain.clock = clock + 5.0
	stages.set("_in", 2.0)  # (the world's own clock says it is nearly over)
	var counted: float = goals.shaking_left()
	first.brain.clock = clock
	stages.set("_in", -1.0)
	assert_float(counted).override_failure_message("the AI counts the collapse from its own feeling of it, not the world's clock").is_equal_approx(MatchState.WARNING - 5.0, 0.01)


func test_the_end_of_the_sky_pushes_a_flying_body_back_and_it_feels_it() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var home := second.global_position
	var was_box := second.fly_box
	second.flying = true
	second.fly_box = Rect2(home - Vector2(100.0, 100.0), Vector2(200.0, 200.0))
	second.global_position = home + Vector2(400.0, 0.0)
	await SuiteRoom.frames(self, 2)
	var touch: Vector2 = second.edge_touch
	var held_in: bool = second.fly_box.grow(1.0).has_point(second.global_position)
	second.flying = false
	second.fly_box = was_box
	second.global_position = home
	assert_bool(held_in).override_failure_message("the end of the sky did not hold the body: the probe is blind").is_true()
	assert_float(touch.x).override_failure_message("a body pushed back from the right end of the sky does not feel it").is_equal(1.0)


func test_the_ground_a_way_is_planned_over_holds_only_the_rock_the_ai_has_seen() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null or first.nav == null:
		return
	var brain: WizardBrain = first.brain
	var ground: MoveMap = first.nav.ground()
	var here := brain.tile_of(first.global_position)
	var there := here + Vector2i(4, 0)
	var piece: MoveMap = MoveWorld.ground_seen(brain.go, here, there)
	var seen_rock := Vector2i.ZERO
	var unseen_rock := Vector2i.ZERO
	var found_seen := false
	var found_unseen := false
	for dx in range(-MoveDo.AROUND.x, MoveDo.AROUND.x):
		for dy in range(-MoveDo.AROUND.y, MoveDo.AROUND.y):
			var tile := here + Vector2i(dx, dy)
			if tile == here or tile == there or not ground.solid(tile):
				continue
			if first.eyes.rect().has_point(MoveMap.feet(tile) + Vector2(0.0, -MoveMap.TILE * 0.5)):
				if not found_seen:
					seen_rock = tile
					found_seen = true
			elif not found_unseen and not brain.explore.rock.has(tile):
				unseen_rock = tile
				found_unseen = true
	assert_bool(found_seen).override_failure_message("no rock the AI has seen near it: the control cannot run").is_true()
	assert_bool(found_unseen).override_failure_message("no rock the AI has not seen near it: the probe cannot run").is_true()
	if found_seen:
		assert_bool(piece.solid(seen_rock)).override_failure_message("rock the AI sees is not in the ground it plans over").is_true()
	if found_unseen:
		assert_bool(piece.solid(unseen_rock)).override_failure_message("rock the AI has never seen is in the ground it plans over").is_false()


func test_ground_off_the_screen_is_planned_over_as_it_was_when_the_ai_last_looked() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null or second.nav == null:
		return
	var brain: WizardBrain = second.brain
	var ground: MoveMap = second.nav.ground()
	var here := brain.tile_of(second.global_position)
	var there := here + Vector2i(60, 0)  # (well past the screen, which is about 26 tiles either way)
	var opened := Vector2i.ZERO
	var kept := Vector2i.ZERO
	var found_open := false
	var found_kept := false
	for dx in range(52, 68):
		for dy in range(-12, 12):
			var tile := here + Vector2i(dx, dy)
			if not ground.solid(tile) or tile == there:
				continue
			if not found_open:
				opened = tile
				found_open = true
			elif not found_kept:
				kept = tile
				found_kept = true
	assert_bool(found_open and found_kept).override_failure_message("no rock far off to the side: the probe cannot run").is_true()
	if not (found_open and found_kept):
		return
	# it has seen the place, and the one tile was open then (a gate has since closed, or ground been filled)
	for tile: Vector2i in [opened, kept]:
		brain.explore.seen[brain.explore.square_at(tile)] = true
	brain.explore.rock[opened] = false
	brain.explore.rock[kept] = true
	var piece: MoveMap = MoveWorld.ground_seen(brain.go, here, there)
	brain.explore.rock.erase(opened)
	brain.explore.rock.erase(kept)
	assert_bool(piece.solid(kept)).override_failure_message("rock it saw there is not in the ground it plans over").is_true()
	assert_bool(piece.solid(opened)).override_failure_message("the AI plans over the ground as it is now, though it last saw that tile open").is_false()


func test_a_page_is_noticed_by_its_glow_only_just_past_the_screens_edge() -> void:
	assert_object(second).override_failure_message("the world has no second AI wizard").is_not_null()
	if second == null:
		return
	var view := second.eyes.rect()
	var row := second.global_position.y
	var near := _page_at(Vector2(view.end.x + PagePickup.GLOW_REACH * 0.5, row + PagePickup.FLOAT))
	var far := _page_at(Vector2(view.end.x + PagePickup.GLOW_REACH * 3.0, row + PagePickup.FLOAT))
	second.brain.explore.sight_timer = 0.0
	second.brain.explore.note_sights(0.1)
	var near_seen: bool = second.brain.seen_pages.has(near.get_instance_id())
	var far_seen: bool = second.brain.seen_pages.has(far.get_instance_id())
	near.queue_free()
	far.queue_free()
	assert_bool(far_seen).override_failure_message("the AI notices a page far past the edge of its screen").is_false()
	if not near_seen:
		# a wall may stand between (the glow is cut by it): the control then cannot run
		assert_bool(SpellTargets.sight_blocked(get_tree(), second.center(), near.global_position)).override_failure_message("a page whose halo reaches the screen's edge is not noticed").is_true()


func test_light_from_off_the_screen_counts_only_where_it_reaches_the_screen() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var view := first.eyes.rect()
	var edge := Vector2(view.end.x - 10.0, view.get_center().y)
	var light := PointLight2D.new()
	light.texture = Fx.soft("light_01")
	light.texture_scale = 100.0 / Fx.TEX_SIZE
	world.add_child(light)
	light.global_position = edge + Vector2(AWAY, 0.0)
	var far_off: bool = first.eyes.lights_near(Rect2(edge, Vector2.ZERO)).size() > 0
	light.global_position = edge + Vector2(30.0, 0.0)  # (just off the screen, its light reaching onto it)
	var near_on: bool = first.eyes.lights_near(Rect2(edge, Vector2.ZERO)).size() > 0
	light.queue_free()
	assert_bool(near_on).override_failure_message("a light just off the screen that reaches onto it is not counted: the probe is blind").is_true()
	assert_bool(far_off).override_failure_message("a light far from the screen lights a point on it").is_false()


func test_ceilings_and_cover_are_not_read_off_the_screen() -> void:
	assert_object(first).override_failure_message("the world has no AI wizard").is_not_null()
	if first == null:
		return
	var ground: BrainGround = first.brain.ground
	var off := first.global_position + Vector2(AWAY, 0.0)
	assert_bool(ground.covered_at(off)).override_failure_message("the AI reads whether a place off its screen is roofed").is_false()
	assert_bool(ground.ceiling_over(off)).override_failure_message("the AI reads a ceiling off its screen").is_false()
	var under: float = first.brain.hand.ground_under(off)
	assert_float(under).override_failure_message("the AI reads the height of ground off its screen").is_less_equal(first.eyes.rect().end.y)
