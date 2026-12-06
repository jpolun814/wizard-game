extends Check
## The Duel: a small room, the person and one AI wizard each dealt a starting book as a match deals it, the AI waking after a moment and fighting, every round
## written down (DuelLog), and a new round, with new books, once one of them falls.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/duel_check.tscn
## It prints PASS or FAIL for each check and exits with code 1 if any failed.


var _host := MatchHost.new()

func _ready() -> void:
	_host.state.duel_wins = 0
	_host.state.duel_losses = 0
	_host.state.duel_round = 0
	DuelLog.folder = "user://duel_logs_check"
	await get_tree().process_frame
	get_tree().root.add_child(_host)  # the host shows the scenes, and this check stays where it is
	_host.go("res://scenes/duel.tscn")
	await _frames(20)
	var duel: Duel = _host.current
	_verdict(duel != null, "the duel room opens")
	if duel == null:
		CheckEnd.quit(self, 1)
		return
	var room_width := (duel.gen.right_wall - ArenaGen.FIRST_COL) * ArenaGen.TILE
	_verdict(room_width <= 1100, "the room is about a screen wide (%d px)" % room_width)
	var rival := duel.rival
	_verdict(is_instance_valid(rival) and rival.brain is WizardBrain, "there is one AI wizard")
	var spells := func(w: Wizard) -> Array: return w.ledger.pages.keys().filter(func(p: String) -> bool: return SpellData.SPELLS.has(p))
	_verdict(spells.call(duel.player).size() == 10 and spells.call(rival).size() == 10, "each is dealt ten spells (%s / %s)" % [spells.call(duel.player), spells.call(rival)])
	_verdict(rival.brain.dormant, "the AI waits a moment at first")
	var first_book: Array = spells.call(duel.player)
	duel.player.infinite_time = 1.0e6
	duel.player.max_stamina = 1.0e6  # (the person stands still: it must not end the round)
	duel.player.stamina = 1.0e6
	var cast := [false]  # (a lambda keeps its own copy of a plain local: the array is shared)
	rival.ensure_caster().cast_resolved.connect(func(_s: String, _t: String, _o: Vector2, _a: float, _i: Dictionary) -> void: cast[0] = true)
	for k in 60 * 25:
		await get_tree().physics_frame
		if cast[0]:
			break
	_verdict(not rival.brain.dormant and cast[0], "then it fights")
	await get_tree().create_timer(1.5).timeout  # (the log is flushed every second)
	var folder := DirAccess.open(DuelLog.folder)
	var newest := ""
	if folder != null:
		for name in folder.get_files():
			if name.ends_with(JsonLog.PLAIN) and name > newest:
				newest = name
	var records := JsonLog.read(DuelLog.folder + "/" + newest) if newest != "" else ([] as Array[Dictionary])  # (still plain: the round goes on)
	var has := func(type: String, who: String) -> bool: return records.any(func(r: Dictionary) -> bool: return r["type"] == type and r.get("who") == who)
	_verdict(not records.is_empty() and records[0]["type"] == "round" and int(records[0]["round"]) == 1 and has.call("wizard", "person") and has.call("wizard", "ai") and has.call("cast", "ai"), "the round is written down (%s)" % newest)
	# Run dry, it fights again as its stamina comes back. (A stroke already begun is finished first, as a person's would be.)
	for k in 120:
		if not rival.pen.active():
			break
		await get_tree().physics_frame
	rival.stamina = 20.0
	var casts := [0]
	rival.ensure_caster().cast_resolved.connect(func(_s: String, _t: String, _o: Vector2, _a: float, _i: Dictionary) -> void: casts[0] += 1)
	for k in 60 * 20:
		await get_tree().physics_frame
		if casts[0] >= 2:
			break
	_verdict(casts[0] >= 2, "run dry, it fights again as its stamina comes back (%d casts, stamina %.0f)" % [casts[0], rival.stamina])
	# A wizard badly wounded keeps farther off than a whole one.
	var kept := []
	for most: float in [Wizard.MAX_STAMINA, Wizard.MAX_STAMINA * 0.2]:
		var middle := ArenaGen.column_x((ArenaGen.FIRST_COL + duel.gen.right_wall) / 2) + duel.global_position.x
		duel.player.global_position.x = middle - 100.0
		rival.global_position.x = middle + 100.0
		duel.player.max_stamina = Wizard.MAX_STAMINA
		duel.player.stamina = Wizard.MAX_STAMINA
		rival.max_stamina = most
		rival.stamina = most
		var total := 0.0
		for k in 60 * 4:
			duel.player.global_position.x = middle - 100.0
			rival.max_stamina = most
			await get_tree().physics_frame
			total += absf(rival.global_position.x - duel.player.global_position.x)
		kept.append(total / (60.0 * 4.0))
	_verdict(kept[1] > kept[0] + 20.0, "worn down, it keeps farther off (%.0f px whole, %.0f px worn)" % [kept[0], kept[1]])
	rival.take_damage(100000, true, true)
	await get_tree().create_timer(Duel.NEXT_ROUND_IN + 1.0).timeout
	await _frames(20)
	var again: Duel = _host.current
	_verdict(again != null and again != duel and _host.state.duel_round == 2 and _host.state.duel_wins == 1, "the AI falls, the round is won, and the next begins (round %d, wins %d)" % [_host.state.duel_round, _host.state.duel_wins])
	if again != null:
		JsonLog.wait()
		var done := JsonLog.read(DuelLog.folder + "/" + newest.trim_suffix(JsonLog.PLAIN) + JsonLog.PACKED)
		_verdict(not done.is_empty() and done[-1]["type"] == "end" and done[-1]["winner"] == "person", "the first round's log is packed and says who won")
		_verdict(is_instance_valid(again.rival) and spells.call(again.player).size() == 10, "with a new book (was %s, now %s)" % [first_book, spells.call(again.player)])
	print("the duel works" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


func _frames(count: int) -> void:
	for k in count:
		await get_tree().physics_frame
