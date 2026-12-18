extends GdUnitTestSuite
## Layer: scene. The push group of the old network check (sweep_check:push: blizzard, geyser, headwind, liana, flytrap), on a
## person's machine, in one process, as extra coverage. sweep_check:push stays on the real link: its `then` (the records the server had
## taken when it cast) is set by hand here, so spawn_cast's own formula and the order of a cast against the tick's records are not
## exercised. The mutant that drops the +1 from spawn_cast is the proof: old sweep_check:push goes red (flytrap 97.68 px) and this file
## stays green.
## Clock: tick 0 is the first tick of the person's walk; FIRST (30) is the check's first cast. The server casts each scenario at FIRST,
## after that tick's record. Measured: this placement matches the real link for all five (calm exactly 0; the others 0 px or within
## the bar), and the placement before the tick's frame does not (blizzard 2.99 px, flytrap 27.49 px).
## The person's machine is a seat fed the server's snapshots on the server's send ticks (NetSnapshot.SEND_EVERY, phase 0 at the walk's
## first tick), DELAY ticks late: the round trip the real link showed (sweep_check:push printed 6 at each HEARD). The server's cast reaches
## the person's machine DELAY ticks later, through CastSpawn._make (the spawn function every machine runs), so its catch-up is exercised.
## Geyser is not proven in either check: its push mutant leaves both green (the launch is over before the bar starts).
## The bar is sweep_check's, from FIRST + HEARD to FIRST + END, and the tape is the check's (SweepCheck.tape_kind).

const SweepCheck := preload("res://tests/checks/sweep_check.gd")
const SweepServer := preload("res://tests/checks/sweep_server.gd")
const TICKS := 600  # the check's FIRST + END: the bar's last tick is index 599
const CAST_AT := SweepCheck.FIRST  # the check's first cast (see above)
const DELAY := 6  # the round trip on the link (measured: sweep_check:push printed 6 at each HEARD, sweep_check:push_lag 23 to 27)
const CASTER := "Caster"  # the rival's name on both machines

var _roles: EffectRoles


func before_test() -> void:
	_roles = EffectRoles.new(self)


## The tape of a scenario at tick `tick`: the check's rule (SweepCheck.tape_kind) for the scenario's time, which starts at FIRST.
static func tape_for(scenario: String, tick: int) -> InputRecord:
	var kind := SweepCheck.tape_kind(scenario, tick - SweepCheck.FIRST)
	var rec := InputRecord.new()
	if kind == "climb":
		rec.climb = true
	elif kind == "walk":
		rec = EffectRoles.walk_record(tick)
	return rec


## The server's cast at the person, as sweep_server's _fire makes it: the rival stands APART to the left, the cast is at the person's
## centre, and the spell and targeting come from sweep_server's own table (SweepServer.cast_of). `log` keeps what the person's machine
## needs to get the same cast: the spell, the origin, the info and the rival's place.
func _cast(scenario: String, log: Dictionary) -> Callable:
	return func(arena: Arena, wizard: Wizard, rival: Wizard) -> Node:
		rival.name = CASTER
		var home := rival.global_position  # (where the rival goes back to after its cast, as sweep_server's _at_home)
		rival.global_position = wizard.global_position + Vector2(-float(SweepServer.APART.get(scenario, 50.0)), 0.0)
		var at := wizard.center()
		var line := PackedVector2Array([at + Vector2(-60, 40), at + Vector2(0, 40), at + Vector2(60, 40)])
		var info := {"rect": Rect2(at + Vector2(-60, -40), Vector2(120, 80)), "start": at, "extent": Vector2(120, 80),
			"accuracy": 1.0, "line": line, "length": 120.0}
		var pair: Array = SweepServer.cast_of(scenario, at, info)
		info["gem"] = WizardShow.launch_tip(rival)
		var luck := int(SweepServer.LUCK.get(scenario, 0))
		log["spell"] = pair[0]
		log["targeting"] = pair[1]
		log["at"] = at
		log["info"] = info
		log["rival_at"] = rival.global_position
		log["luck"] = luck
		arena.casting.casts_to_persons(pair[0], pair[1], at, 0.0, info, rival, luck)
		if not SweepServer.stays(scenario):
			rival.global_position = home
		return null


## The person's machine's copy of the server's cast, DELAY ticks later, through CastSpawn._make (the spawn function every machine runs),
## with the array spawn_cast builds. `then` is set by hand here (CAST_AT + 1: the records the server had taken after that tick): this is
## not spawn_cast's formula, which the link check exercises and this file does not.
func _arrival(log: Dictionary) -> Callable:
	return func(arena: Arena, wizard: Wizard, rival: Wizard) -> Node:
		rival.name = CASTER  # (its place follows the server's, tick by tick: the rival_feed of the seat run)
		var data := [log["spell"], log["targeting"], log["at"], 0.0, log["info"], CASTER, log["luck"], [SeatPeer.ID], {SeatPeer.ID: log["then"]}]
		var cast := arena.casts.call(&"_make", data) as CastNode
		# the spawner adds what its spawn function returns under its spawn_path, as in a match
		var spawner := arena.casts.find_child("Spawner", false, false) as MultiplayerSpawner
		spawner.get_node(spawner.spawn_path).add_child(cast)
		return null


func _nothing() -> Callable:
	return func(_a: Arena, _w: Wizard, _r: Wizard) -> Node: return null


## The alignment proof: with nothing cast, the person's walk over the same link is not corrected at all (the steady is exactly 0).
func test_calm_the_walk_is_not_corrected_over_the_delayed_link() -> void:
	var tape := func(tick: int) -> InputRecord: return tape_for("calm", tick)
	var server := await _roles.run(2, _nothing(), -1, [], TICKS, {"tape": tape})
	await _roles.close(server)
	var person := await _roles.run(0, _nothing(), -1, [], TICKS, {"tape": tape, "seat": true, "feed": server, "delay": DELAY})
	var judged := EffectRoles.judge(person, SweepCheck.FIRST + SweepCheck.HEARD, SweepCheck.FIRST + SweepCheck.END, "calm")
	await _roles.close(person)
	assert_float(judged["steady"]).override_failure_message("calm: the walk was corrected %.4f px over the delayed link (must be exactly 0)" % judged["steady"]).is_equal(0.0)


## One scenario: the server casts it at CAST_AT, the person's seat is fed the server's frames DELAY ticks late and gets the cast at the
## same delay, and the bar is judged as sweep_check judges it.
func _check(scenario: String) -> void:
	var log := {}
	var tape := func(tick: int) -> InputRecord: return tape_for(scenario, tick)
	var server := await _roles.run(2, _cast(scenario, log), -1, [], TICKS, {"tape": tape, "cast_at": CAST_AT})
	await _roles.close(server)
	log["then"] = CAST_AT + 1
	var took := func(w: Wizard, tick: int) -> bool:
		return SweepCheck.took_hold(scenario, w, SweepCheck.tape_kind(scenario, tick - SweepCheck.FIRST) == "stand", w.get_tree())
	var person := await _roles.run(0, _nothing(), -1, [], TICKS, {"tape": tape, "seat": true, "feed": server, "delay": DELAY, "rival_feed": server["rival"],
		"arrival": {"at": CAST_AT + DELAY, "call": _arrival(log)}, "probe": took})
	var from := SweepCheck.FIRST + SweepCheck.HEARD
	var to := SweepCheck.FIRST + SweepCheck.END
	var judged := EffectRoles.judge(person, from, to, scenario)
	var reached := (person["probe"] as Array).has(true)
	await _roles.close(person)
	assert_bool(reached).override_failure_message("%s: the effect never took hold on the person's machine (the old check's test)" % scenario).is_true()
	assert_float(judged["steady"]).override_failure_message(
		"%s: the person's machine was corrected %.2f px from frame %d to %d (allowed %.1f)" % [
			scenario, judged["steady"], from, to, SweepCheck.BAR_PX]).is_less_equal(SweepCheck.BAR_PX)
	assert_float(judged["walked"]).override_failure_message("%s: the person walked only %.0f px in the bar's time (needs %.0f)" % [scenario, judged["walked"], SweepCheck.MOVED_PX]).is_greater_equal(SweepCheck.MOVED_PX)
	assert_float(judged["share"]).override_failure_message("%s: %.2f of the server's words were taken back in its time (allowed %.2f)" % [scenario, judged["share"], SweepCheck.TAKEN_BACK_SHARE]).is_less_equal(SweepCheck.TAKEN_BACK_SHARE)
	assert_bool(judged["shown"]).override_failure_message("%s: the status bubble '%s' was never drawn on the person's machine" % [scenario, SweepCheck.SHOWS.get(scenario, "")]).is_true()


func test_blizzard_the_persons_machine_is_not_corrected_while_the_server_slows_it() -> void:
	await _check("blizzard")


func test_geyser_the_persons_machine_is_not_corrected_after_the_server_throws_it_up() -> void:
	await _check("geyser")


func test_headwind_the_persons_machine_is_not_corrected_while_the_server_blows_it() -> void:
	await _check("headwind")


func test_liana_the_persons_machine_is_not_corrected_while_the_server_hangs_it_on_a_vine() -> void:
	await _check("liana")


func test_flytrap_the_persons_machine_is_not_corrected_while_the_server_roots_it() -> void:
	await _check("flytrap")
