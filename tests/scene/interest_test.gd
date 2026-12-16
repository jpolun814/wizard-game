extends GdUnitTestSuite
## Layer: scene. What the dedicated server tells a person of the wizards and spells around them (Interest, Stage 4 of
## docs/handoff/29_authoritative_server.md). One test for each rule that hides something, each with its control (the same wizard, seen the moment the rule
## is off), so a test that passes was able to fail: the window and its margin, Sneak, the Hex star only its caster sees, smoke, an eclipse, the dark, and
## what a fallen person is shown. The network checks (tests/checks/interest_check.gd) show the server really sends by this.

const PEER_A := 7
const PEER_B := 8

# The autoload Net outlives this file: each test gets a fresh Interest and puts back the one it found, and the netserver flag,
# so no test leaves a person's view, or a server's flag, for the next one (a leftover person made minds_test see a rival it did not expect).
var _kept_interest: Interest = null
var _kept_netserver := false


func before_test() -> void:
	_kept_interest = Net.interest
	_kept_netserver = Net.netserver
	Net.interest = Interest.new()


func after_test() -> void:
	Net.interest = _kept_interest
	Net.netserver = _kept_netserver


## A wizard of its own, standing where it is put, that nothing moves.
func _wizard(arena: Arena, at: Vector2) -> Wizard:
	var wizard: Wizard = Arena.WIZARD_SCENE.instantiate()
	wizard.human = false
	arena.add_child(wizard)
	wizard.global_position = at
	wizard.process_mode = Node.PROCESS_MODE_DISABLED
	return wizard


## The wizard to look through, the arena it is in, and a place in its view with no one near.
func _room() -> Array:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 30)
	var arena := host.current as Arena
	return [arena, arena.player]


func _shows(focus: Wizard, other: Wizard) -> bool:
	var interest := Net.interest
	var arena := focus.get_parent() as Arena
	return interest.shows(focus, Eyes.new(focus), interest.view_of(arena, focus), other)


func test_the_window_and_its_margin() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var margin := Net.interest.margin()
	assert_float(margin).override_failure_message("the margin is the fastest shot over the time ahead").is_greater(100.0)
	var near := _wizard(arena, focus.global_position + Vector2(Eyes.HALF.x - 40.0, 0.0))
	var edge := _wizard(arena, focus.global_position + Vector2(Eyes.HALF.x + margin - 40.0, 0.0))
	var beyond := _wizard(arena, focus.global_position + Vector2(Eyes.HALF.x + margin + 60.0, 0.0))
	assert_bool(_shows(focus, near)).override_failure_message("a wizard on the screen is shown").is_true()
	assert_bool(_shows(focus, edge)).override_failure_message("one in the margin is shown, so it is there before it walks in").is_true()
	assert_bool(_shows(focus, beyond)).override_failure_message("one past the margin is not").is_false()
	beyond.global_position = focus.global_position + Vector2(Eyes.HALF.x, 0.0)
	assert_bool(_shows(focus, beyond)).override_failure_message("the same wizard, brought in, is").is_true()
	# the view follows the world's edge as the camera does: at the left edge of the world nothing farther left than the camera shows is shown
	var limits := arena.view_limits
	var at_edge := _wizard(arena, Vector2(limits.position.x + 10.0, focus.global_position.y))
	focus.global_position = Vector2(limits.position.x + 10.0, focus.global_position.y)
	var view := Net.interest.view_of(arena, focus)
	assert_float(view.position.x).override_failure_message("the view stops at the world's edge (plus the margin)").is_greater_equal(limits.position.x - margin - 0.5)
	assert_bool(_shows(focus, at_edge)).is_true()


func test_sneak_hides_a_wizard_and_a_hex_of_the_viewer_shows_it_again() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var other := _wizard(arena, focus.global_position + Vector2(150.0, 0.0))
	var third := _wizard(arena, focus.global_position + Vector2(-150.0, 0.0))
	assert_bool(_shows(focus, other)).override_failure_message("control: a wizard in plain sight is shown").is_true()
	other.fade_time = 5.0
	# (a faded wizard is not drawn for anyone: this is what WizardShow does to it)
	other.faded_out = true
	other.visible = false
	assert_bool(_shows(focus, other)).override_failure_message("a wizard faded out by Sneak is not shown").is_false()
	var star := Hex.new()
	star.target = other
	star.caster = focus
	arena.add_child(star)
	assert_bool(_shows(focus, other)).override_failure_message("the one who hexed them still sees them").is_true()
	assert_bool(_shows(third, other)).override_failure_message("and nobody else does").is_false()
	star.queue_free()
	# one that is hidden for good (it watches, unseen, from an earlier world) is told to no one
	var watcher := _wizard(arena, focus.global_position + Vector2(100.0, 0.0))
	assert_bool(_shows(focus, watcher)).override_failure_message("control: in sight").is_true()
	watcher.visible = false
	assert_bool(_shows(focus, watcher)).override_failure_message("one hidden outright is not shown").is_false()


func test_a_spell_only_its_caster_sees_goes_to_the_caster_alone() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var other := _wizard(arena, focus.global_position + Vector2(100.0, 0.0))
	var persons := {PEER_A: focus, PEER_B: other}
	var here := [PEER_A, PEER_B]
	var hex: Spell = SpellData.spells["Hex"]
	assert_bool(hex.secret).override_failure_message("a Hex is marked secret in its data").is_true()
	assert_array(Net.interest.audience(arena, hex, focus.global_position, PEER_A, here, persons)).is_equal([PEER_A])
	assert_array(Net.interest.audience(arena, hex, focus.global_position, 0, here, persons)).override_failure_message("a brain's Hex is seen by no one").is_empty()
	# control: a spell that is not secret goes to both, near them
	var bolt: Spell = SpellData.spells["Ignite"]
	assert_array(Net.interest.audience(arena, bolt, focus.global_position, PEER_A, here, persons)).is_equal(here)


func test_a_passing_spell_goes_to_the_people_it_can_reach_and_a_lasting_one_to_all() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var persons := {PEER_A: focus}
	var here := [PEER_A]
	var bolt: Spell = SpellData.spells["Ignite"]
	assert_bool(Interest.passes(bolt)).override_failure_message("a bolt passes").is_true()
	var far := focus.global_position + Vector2(Eyes.HALF.x + Net.interest.margin() + Interest.carries(bolt) + 200.0, 0.0)
	assert_array(Net.interest.audience(arena, bolt, far, 0, here, persons)).override_failure_message("a bolt cast beyond its reach of the window is not sent").is_empty()
	var reachable := focus.global_position + Vector2(Eyes.HALF.x + Net.interest.margin() + Interest.carries(bolt) - 100.0, 0.0)
	assert_array(Net.interest.audience(arena, bolt, reachable, 0, here, persons)).override_failure_message("one that can reach the window is").is_equal(here)
	var wall: Spell = SpellData.spells["Firewall"]
	assert_bool(Interest.passes(wall)).override_failure_message("a wall of fire stays").is_false()
	assert_array(Net.interest.audience(arena, wall, far, 0, here, persons)).override_failure_message("a lasting spell can be walked into: it is sent to all").is_equal(here)


class _Smoke:
	extends Node
	func blocks(_from: Vector2, _to: Vector2) -> bool:
		return true


class _Eclipse:
	extends Node
	func covers(_point: Vector2) -> bool:
		return true


func test_smoke_and_an_eclipse_hide_a_wizard() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var other := _wizard(arena, focus.global_position + Vector2(Eclipse.SIGHT + 120.0, 0.0))
	assert_bool(_shows(focus, other)).override_failure_message("control: in plain sight").is_true()
	var smoke := _Smoke.new()
	smoke.add_to_group("sight_blockers")
	arena.add_child(smoke)
	assert_bool(_shows(focus, other)).override_failure_message("behind smoke: not shown").is_false()
	smoke.queue_free()
	await SuiteRoom.frames(self, 2)
	assert_bool(_shows(focus, other)).override_failure_message("the smoke gone, shown again").is_true()
	var dark := _Eclipse.new()
	dark.add_to_group("eclipses")
	arena.add_child(dark)
	assert_bool(_shows(focus, other)).override_failure_message("past the little sight an eclipse leaves: not shown").is_false()
	other.global_position = focus.global_position + Vector2(Eclipse.SIGHT - 30.0, 0.0)
	assert_bool(_shows(focus, other)).override_failure_message("inside it: shown").is_true()
	dark.queue_free()


func test_the_dark_hides_a_wizard_no_light_falls_on() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var other := _wizard(arena, focus.global_position + Vector2(200.0, 0.0))
	assert_bool(_shows(focus, other)).override_failure_message("control: in the light").is_true()
	var night := CanvasModulate.new()
	night.color = Color(0.02, 0.02, 0.04)
	night.add_to_group("darkness")
	arena.add_child(night)
	assert_bool(_shows(focus, other)).override_failure_message("in the dark with no light on them: not shown").is_false()
	var lamp := PointLight2D.new()
	lamp.texture = GradientTexture2D.new()
	(lamp.texture as GradientTexture2D).width = 256
	(lamp.texture as GradientTexture2D).height = 256
	lamp.global_position = other.global_position
	arena.add_child(lamp)
	await SuiteRoom.frames(self, Eyes.LIGHTS_EVERY + 2)  # (the arena looks for its lights now and then)
	assert_bool(_shows(focus, other)).override_failure_message("a light on them: shown").is_true()
	lamp.queue_free()
	night.queue_free()


func test_a_machine_draws_only_the_wizards_it_is_told_of_and_lets_a_hidden_fall_fall() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var focus: Wizard = room[1]
	var told := _wizard(arena, focus.global_position + Vector2(100.0, 0.0))
	var left_out := _wizard(arena, focus.global_position + Vector2(-100.0, 0.0))
	for wizard: Wizard in [told, left_out]:
		var sync := Node.new()
		sync.name = &"Sync"
		wizard.add_child(sync)
	told.name = &"Told"
	left_out.name = &"LeftOut"
	Interest.apply(arena, PackedStringArray(["Told"]), PackedStringArray())
	assert_bool(told.visible).override_failure_message("one the server names is drawn").is_true()
	assert_bool(left_out.visible).override_failure_message("one it does not name is not drawn").is_false()
	Interest.apply(arena, PackedStringArray(["Told", "LeftOut"]), PackedStringArray())
	assert_bool(left_out.visible).override_failure_message("named again, it is drawn again").is_true()
	# a rival falls where nobody sees: the list of the fallen is all this machine has, and the match's count follows it
	Interest.apply(arena, PackedStringArray(["Told"]), PackedStringArray(["LeftOut"]))
	assert_bool(left_out.dead).override_failure_message("a fall out of sight is still known").is_true()
	assert_bool(SpellTargets.wizards(arena.get_tree()).has(left_out)).is_false()
	assert_array(Interest.fallen_in(arena)).override_failure_message("the server's list of the fallen names it").contains(["LeftOut"])


func test_a_fallen_person_is_shown_the_view_of_a_living_wizard_and_asks_for_the_next() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var person: Wizard = room[1]
	var first := _wizard(arena, person.global_position + Vector2(1500.0, 0.0))
	var second := _wizard(arena, person.global_position + Vector2(-1500.0, 0.0))
	var near_first := _wizard(arena, first.global_position + Vector2(100.0, 0.0))
	for wizard: Wizard in [person, first, second, near_first]:
		if wizard.get_node_or_null("Sync") == null:
			var sync := Node.new()
			sync.name = &"Sync"
			wizard.add_child(sync)
	var interest := Interest.new()
	interest.active = true  # (as on the dedicated server)
	assert_object(interest.focus_of(PEER_A, person, arena)).override_failure_message("while it lives a person looks through their own wizard").is_same(person)
	person.dead = true
	var living := SpellTargets.wizards(arena.get_tree())
	var chosen := interest.focus_of(PEER_A, person, arena)
	assert_array(living).contains([chosen])
	interest.asked(PEER_A)
	var next := interest.focus_of(PEER_A, person, arena)
	assert_object(next).override_failure_message("asking to watch the next gives the next").is_not_same(chosen)
	# the person is told of the wizards near the one they watch, not near their own body, and of their own body too
	interest.refresh(arena, {PEER_A: person})
	var watched_name: String = interest.watch[PEER_A][0]
	assert_str(watched_name).is_equal(String(next.name))
	assert_vector(interest.watch[PEER_A][1]).is_equal(next.global_position)
	assert_bool(interest.tells(PEER_A, next)).is_true()
	assert_bool(interest.tells(PEER_A, person)).override_failure_message("a person is always told of their own body").is_true()
	if next == first:
		assert_bool(interest.tells(PEER_A, near_first)).override_failure_message("and of whoever is by the one they watch").is_true()
		assert_bool(interest.tells(PEER_A, second)).override_failure_message("and not of one on the far side of the world").is_false()
	else:
		assert_bool(interest.tells(PEER_A, near_first)).is_false()


func test_a_hunters_mark_sends_the_way_to_the_hunted_wizard_and_not_the_wizard() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var person: Wizard = room[1]
	var far := _wizard(arena, person.global_position + Vector2(3000.0, 0.0))
	for wizard: Wizard in [person, far]:
		if wizard.get_node_or_null("Sync") == null:
			var sync := Node.new()
			sync.name = &"Sync"
			wizard.add_child(sync)
	var interest := Interest.new()
	interest.active = true  # (as on the dedicated server)
	interest.refresh(arena, {PEER_A: person})
	assert_bool(interest.tells(PEER_A, far)).override_failure_message("control: a wizard far off is not told").is_false()
	assert_bool(interest.hunt_dir.has(PEER_A)).is_false()
	interest.hunt(PEER_A, 5.0)
	interest.refresh(arena, {PEER_A: person})
	assert_bool(interest.tells(PEER_A, far)).override_failure_message("the one the mark points to is not sent, only the way to them").is_false()
	assert_bool(interest.hunt_dir.has(PEER_A)).is_true()
	assert_float(float(interest.hunt_dir[PEER_A])).override_failure_message("the way is toward them").is_equal_approx(person.center().angle_to_point(far.center()), 0.01)
	interest._hunts[PEER_A] = Engine.get_physics_frames() - 1  # (the scent has gone)
	interest.refresh(arena, {PEER_A: person})
	assert_bool(interest.hunt_dir.has(PEER_A)).override_failure_message("and nothing once it is over").is_false()


func test_a_scrying_eye_tells_the_person_of_the_watched_wizards_window_and_keeps_to_them() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var person: Wizard = room[1]
	var limits := arena.view_limits
	person.global_position = Vector2(limits.position.x + 300.0, person.global_position.y)
	var far := _wizard(arena, Vector2(limits.end.x - 300.0, person.global_position.y))
	var by_far := _wizard(arena, far.global_position - Vector2(120.0, 0.0))
	for wizard: Wizard in [person, far, by_far]:
		if wizard.get_node_or_null("Sync") == null:
			var sync := Node.new()
			sync.name = &"Sync"
			wizard.add_child(sync)
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard != person and wizard != far and wizard != by_far:
			wizard.dead = true  # (the only ones left to watch are the two far off)
	# The far wizard must be out of the person's view before any eye is cast, or the test proves nothing about the eye.
	assert_bool(_shows(person, far)).override_failure_message("the far wizard is already in the person's view, before any eye: the room or the placement is wrong").is_false()
	var interest := Interest.new()
	interest.active = true
	interest.refresh(arena, {PEER_A: person})
	assert_bool(interest.tells(PEER_A, far)).override_failure_message("control: without the chant, a far wizard is not told").is_false()
	assert_bool(interest.scry.has(PEER_A)).is_false()
	arena.reveal.scryers[String(person.name)] = true
	interest.refresh(arena, {PEER_A: person})
	assert_bool(interest.scry.has(PEER_A)).override_failure_message("the server chooses who is watched").is_true()
	var chosen: String = interest.scry[PEER_A]
	var watched := arena.get_node(NodePath(chosen)) as Wizard
	assert_bool(interest.tells(PEER_A, watched)).override_failure_message("and tells the person of them").is_true()
	if watched == far:
		assert_bool(interest.tells(PEER_A, by_far)).override_failure_message("and of whoever is by them").is_true()
	for again in 5:
		interest.refresh(arena, {PEER_A: person})
		assert_str(interest.scry[PEER_A]).override_failure_message("it stays on them while they stand").is_equal(chosen)
	watched.dead = true
	interest.refresh(arena, {PEER_A: person})
	assert_str(interest.scry.get(PEER_A, "")).override_failure_message("and moves on when they fall").is_not_equal(chosen)


func test_a_chant_that_shows_a_screen_is_kept_by_the_server_for_a_person_and_shown_to_them() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var person: Wizard = room[1]
	# a person under the dedicated server: not the machine's own player
	var other := _wizard(arena, person.global_position + Vector2(300.0, 0.0))
	other.human = true
	other.peer = PEER_A
	var was_netserver := Net.netserver
	Net.netserver = true
	other.ledger.learn_all()
	assert_bool(other.ledger.is_settled("insight")).is_false()
	var took := arena.rituals.said(other, "insight", 1.0, false)
	Net.netserver = was_netserver
	assert_bool(took).override_failure_message("the chant took").is_true()
	assert_bool(other.ledger.is_settled("insight")).override_failure_message("and the server keeps it said").is_true()


func test_insight_tells_a_rivals_stamina_only_to_a_person_who_has_it_and_is_told_of_them() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var person: Wizard = room[1]
	var rival := _wizard(arena, person.global_position + Vector2(200.0, 0.0))
	var hidden := _wizard(arena, person.global_position + Vector2(4000.0, 0.0))
	for wizard: Wizard in [person, rival, hidden]:
		if wizard.get_node_or_null("Sync") == null:
			var sync := Node.new()
			sync.name = &"Sync"
			wizard.add_child(sync)
	rival.stamina = 77.0
	var was := Net.interest.active
	Net.interest.active = true
	Net.interest.refresh(arena, {PEER_A: person})
	var at := rival.center()
	var none: Dictionary = RevealNet.facts_for(arena, PEER_A, person, String(rival.name), at)
	assert_bool(none.is_empty()).override_failure_message("without the chant nothing is told").is_true()
	person.ledger.settle("insight")
	var facts: Dictionary = RevealNet.facts_for(arena, PEER_A, person, String(rival.name), at)
	assert_float(float(facts.get("stamina", -1.0))).override_failure_message("with it, the rival's stamina").is_equal(77.0)
	assert_bool(RevealNet.facts_for(arena, PEER_A, person, String(rival.name), at + Vector2(400.0, 0.0)).is_empty()).override_failure_message("not when the pointer is nowhere near them").is_true()
	assert_bool(RevealNet.facts_for(arena, PEER_A, person, String(hidden.name), hidden.center()).is_empty()).override_failure_message("not of one the person is not told of").is_true()
	Net.interest.active = was


func test_a_scrying_eye_window_also_gets_the_creatures_and_shots_of_the_watched_place() -> void:
	var room := await _room()
	var arena: Arena = room[0]
	var person: Wizard = room[1]
	var limits := arena.view_limits
	person.global_position = Vector2(limits.position.x + 300.0, person.global_position.y)
	var far := _wizard(arena, Vector2(limits.end.x - 300.0, person.global_position.y))
	var sync := Node.new()
	sync.name = &"Sync"
	far.add_child(sync)
	var interest := Interest.new()
	interest.active = true
	interest.scry[PEER_A] = String(far.name)
	var windows := interest.windows(PEER_A, person, arena)
	assert_int(windows.size()).override_failure_message("the person's own window and the watched one").is_equal(2)
	var bolt: Spell = SpellData.spells["Ignite"]
	assert_array(interest.audience(arena, bolt, far.global_position, 0, [PEER_A], {PEER_A: person})).override_failure_message("a shot cast where the eye looks is sent").is_equal([PEER_A])
