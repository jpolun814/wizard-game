extends GdUnitTestSuite
## Layer: scene. The effects the server decides and then tells a person's machine about (the old sweep_check's clap, bleed and flight,
## and its calm walk as the alignment proof), in one process. The server's copy of the person is run first, with the spell cast at it
## the way sweep_server casts it. Then the person's own machine is run as a seat (SeatPeer: not the server, so decides() is false, and
## Net.server_drives on, so its own physics is WizardPredict.step). The person's machine gets the same cast the server gets, through
## CastSpawn._make, the spawn function the spawner calls on every machine (the arrival path of a cast): its hurt is switched off by decides(), and the rest of what the server decided (the daze, the fear,
## the bleed's slow, the stamina) arrives only as the server's own snapshot of each frame, handed to Net._receive_snapshot as the packet
## would be (no delay: the sweep has no lag here, so CastSpawn._catch_up is not exercised: see the guard in _arrival).
## The bar is sweep_check's, preloaded from its file (BAR_PX, HEARD, END, MOVED_PX, TAKEN_BACK_SHARE, SHOWS): from HEARD to END
## the person's machine may be corrected by no more than BAR_PX in all; the person must walk MOVED_PX in that time; no more than
## TAKEN_BACK_SHARE of the server's words may be taken back; and the state's bubble must be drawn on the person's machine.
## Header limits: one effect per run, cast at the first frame (sweep_check casts after 30 frames), no lag (so the catch-up is not tested here: _arrival refuses a spell that
## would need it). The bar is measured at the
## same frames as sweep_check measures it, counted from the first frame. The rival is named the same on both machines (a fear names its
## caster by name in the snapshot).

const SweepCheck := preload("res://tests/checks/sweep_check.gd")
const TICKS := 600  # END (570) plus a margin, the sweep's period
const CASTER := "Caster"  # the rival's name on both machines

var _roles: EffectRoles


func before_test() -> void:
	_roles = EffectRoles.new(self)


## The server's cast of a spell at the person, as sweep_server casts it (its rival stands 50 px to the left, the cast is at the person's
## centre, and the caster's gem is in the info).
func _cast(spell: String, targeting: String, luck: int) -> Callable:
	return func(arena: Arena, wizard: Wizard, rival: Wizard) -> Node:
		rival.name = CASTER  # (a match names each wizard the same on every machine: a fear names its caster by that name)
		rival.global_position = wizard.global_position + Vector2(-50.0, 0.0)
		var at := wizard.center()
		var line := PackedVector2Array([at + Vector2(-60, 40), at + Vector2(0, 40), at + Vector2(60, 40)])
		var info := {"rect": Rect2(at + Vector2(-60, -40), Vector2(120, 80)), "start": at, "extent": Vector2(120, 80),
			"accuracy": 1.0, "line": line, "length": 120.0}
		info["gem"] = WizardShow.launch_tip(rival)
		arena.casting.casts_to_persons(spell, targeting, at, 0.0, info, rival, luck)
		return null


## The person's machine's copy of the same cast, as the spawner delivers it: CastSpawn._make, the spawn function that spawn_cast's
## spawner calls on every machine. It takes the dice, spawns the spell with its caster and catches up by the server's count (then).
## The array is the one spawn_cast builds: the audience is the person's own peer, and the server had applied none of their records.
func _arrival(spell: String, targeting: String, luck: int) -> Callable:
	return func(arena: Arena, wizard: Wizard, rival: Wizard) -> Node:
		rival.name = CASTER
		rival.global_position = wizard.global_position + Vector2(-50.0, 0.0)
		var at := wizard.center()
		var line := PackedVector2Array([at + Vector2(-60, 40), at + Vector2(0, 40), at + Vector2(60, 40)])
		var info := {"rect": Rect2(at + Vector2(-60, -40), Vector2(120, 80)), "start": at, "extent": Vector2(120, 80),
			"accuracy": 1.0, "line": line, "length": 120.0}
		info["gem"] = WizardShow.launch_tip(rival)
		var data := [spell, targeting, at, 0.0, info, CASTER, luck, [SeatPeer.ID], {SeatPeer.ID: 0}]
		var cast := arena.casts.call(&"_make", data) as CastNode  # (the spawn function, called directly: the spawner needs a second peer to deliver it)
		# the spawner adds what its spawn function returns under its spawn_path, as in a match: the cast is then freed with the arena
		var spawner := arena.casts.find_child("Spawner", false, false) as MultiplayerSpawner
		spawner.get_node(spawner.spawn_path).add_child(cast)
		# the guard: a spell whose nodes catch up is not tested with no lag, so it must not be cast here
		for made: Node in cast.made:
			var needs := made.has_method(&"catch_up") or CastSpawn.CATCHING_UP.any(func(g: String) -> bool: return made.is_in_group(g))
			assert_bool(needs).override_failure_message("%s makes a node that catches up (%s), and the fed test runs with no lag, so its catch-up is not exercised here" % [spell, made.name]).is_false()
		return null


func _nothing() -> Callable:
	return func(_a: Arena, _w: Wizard, _r: Wizard) -> Node: return null


## One scenario: the server casts it, the person's seat is fed the server's frames, and the bar is judged as sweep_check judges it.
func _check(what: String, spell: String, targeting: String, luck: int, state: String) -> void:
	var place := _cast(spell, targeting, luck)
	var server := await _roles.run(2, place, -1, [], TICKS, {"walk": true})
	var server_owns: Array = server["own"]
	await _roles.close(server)
	var person := await _roles.run(0, _arrival(spell, targeting, luck), -1, [], TICKS, {"walk": true, "seat": true, "feed": server, "probe": _hold_probe(state)})
	var snapped: Array = person["snapped"]
	var steady: float = float(snapped[SweepCheck.END - 1]) - float(snapped[SweepCheck.HEARD - 1])
	var walked := 0.0
	var owns: Array = person["own"]
	for t in range(SweepCheck.HEARD, SweepCheck.END):
		walked += (owns[t]["position"] as Vector2).distance_to(owns[t - 1]["position"] as Vector2)
	var taken_from := int(person["applied_at"][SweepCheck.HEARD - 1])
	var taken_to := int(person["applied_at"][SweepCheck.END - 1])
	var words_from := taken_from + int(person["skipped_at"][SweepCheck.HEARD - 1])
	var words_to := taken_to + int(person["skipped_at"][SweepCheck.END - 1])
	var pw: Wizard = person["wizard"]
	var shown := false
	for names: Array in person["bubbles"]:
		if names.has(SweepCheck.SHOWS[state]):
			shown = true
			break
	# the old check's own test that the effect took hold on this machine (sweep_check.gd _took_hold), read here on the person's run
	var reached := (person["probe"] as Array).has(true)
	await _roles.close(person)
	assert_bool(reached).override_failure_message("%s: the effect never took hold on the person's machine (the old check's test for %s)" % [what, state]).is_true()
	assert_float(steady).override_failure_message(
		"%s: the person's machine was corrected %.2f px from frame %d to %d (allowed %.1f): it keeps diverging after it has heard of the effect" % [
			what, steady, SweepCheck.HEARD, SweepCheck.END, SweepCheck.BAR_PX]).is_less_equal(SweepCheck.BAR_PX)
	assert_float(walked).override_failure_message("%s: the person walked only %.0f px in the bar's time (needs %.0f)" % [what, walked, SweepCheck.MOVED_PX]).is_greater_equal(SweepCheck.MOVED_PX)
	var window := words_to - words_from
	var share := float(taken_to - taken_from) / float(maxi(window, 1))
	assert_float(share).override_failure_message("%s: %.2f of the server's words were taken back in its time (allowed %.2f)" % [what, share, SweepCheck.TAKEN_BACK_SHARE]).is_less_equal(SweepCheck.TAKEN_BACK_SHARE)
	assert_bool(shown).override_failure_message("%s: the status bubble '%s' was never drawn on the person's machine" % [what, SweepCheck.SHOWS[state]]).is_true()


## The old check's test that the effect took hold on the wizard, as sweep_check.gd _took_hold says it for each state.
func _hold_probe(state: String) -> Callable:
	match state:
		"clap":
			return func(w: Wizard, _tick: int) -> bool: return w.daze_time > 0.0
		"flight":
			return func(w: Wizard, _tick: int) -> bool: return w.fear_time > 0.0
		"bleed":
			return func(w: Wizard, _tick: int) -> bool: return Hemorrhage.on(w.get_tree(), w) != null
	return func(_w: Wizard, _tick: int) -> bool: return true


## Sweep_check's calm walk, no effect: the alignment that every fed case rests on (corrections must be zero: nothing is decided by the server).
func test_calm_the_person_walk_is_not_corrected_when_the_server_does_nothing() -> void:
	var server := await _roles.run(2, _nothing(), -1, [], TICKS, {"walk": true})
	await _roles.close(server)
	var person := await _roles.run(0, _nothing(), -1, [], TICKS, {"walk": true, "seat": true, "feed": server})
	var steady: float = float(person["snapped"][TICKS - 1])
	await _roles.close(person)
	assert_float(steady).override_failure_message("calm: %.2f px of corrections on a walk where the server does nothing" % steady).is_equal(0.0)


func test_clap_the_persons_machine_is_not_corrected_after_the_server_dazes_it() -> void:
	await _check("clap", "Thunderclap", "positional", 0, "clap")


func test_bleed_the_persons_machine_is_not_corrected_while_the_server_bleeds_it() -> void:
	await _check("bleed", "Hemorrhage", "positional", 0, "bleed")


func test_flight_the_persons_machine_is_not_corrected_after_the_server_frightens_it() -> void:
	await _check("flight", "Fight or Flight", "positional", 1, "flight")
