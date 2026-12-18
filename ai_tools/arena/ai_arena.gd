extends Node

## Sets the AI wizards' brain against the frozen copy of the one before the 2026-11-30 rewrite (ai_tools/yardstick, see tools/make_yardstick.py), and writes down who
## wins. Run many of them side by side with tools/ai_bench.py, which also adds the results up.
##
##     godot --headless --fixed-fps 60 --path . ai_tools/arena/ai_arena.tscn -- mode=royale seed=7 old=1,3,5,7 result=FILE
##
## mode=royale: the whole match, eight wizards in the world, the seats named in old= play with the old brain (default none), the rest with the new.
## mode=duel: two wizards (seat 0 new, seat 1 old unless swap=1) a little way apart on level ground, each with the same spells, picked from the seed
## (three attacks, a way about and a defence); nobody else is in it.
## Each run appends one line of JSON to result=FILE: who played with which brain, and when each wizard fell (-1 for one still standing at the end).

var seed_value := 7
var dice := 0
var mode := "royale"
var seconds := 1100.0  # of play, all the worlds of the match
var old_seats: Array[int] = []
var swap := false
var need: Array[String] = []  # need=A,B: these are in both books of a duel, whatever else the seed picks
var weak := -1  # weak=K: seat K begins worn down to a maximum of 60, for studying how a wounded wizard behaves
var players := 8  # players=N (royale): only the first N seats play, the rest are put away in every world (a match of four, for tools/ai_ladder.py)
var levels: Array[int] = []  # lv=A,B,...: seat k plays the new brain at level lv[k] (see BrainLevel); in a duel, none plays the old brain
var bait := false  # bait=1: all but seat 0 are put away, and a page is laid in the middle of a pond with piranhas, with seat 0 a little way off (does it wade in?)
var _bait_page: PagePickup
var forced_biome := ""  # biome=NAME: the first world of a royale is this one (jungle, ocean, ...), to study how the wizards fare there
var _last_hit := {}  # seat -> what its last wound was, so a fall can be put down to piranhas, drowning or a fight
var _deaths: Array = []  # [{seat, t, x, y, cause}]: how each wizard fell, for the worlds with their own dangers
var result_file := ""
var log_file := ""  # log=FILE: every cast and wound, and where each wizard is every half second, for studying how they fight
var _log: JsonLog
var _log_t := 0.0
var fine := false  # fine=1: also a line of what everyone and every shot is doing, ten times a second (P and F lines)
var _fine_t := 0.0
var _world: World
var _seats: Array[Wizard] = []
var _clock := 0.0
var _fell := {}
var _done := false
var _worlds := 0
var _taken := {}  # seat -> damage it has taken in all
var _settle := 0


var _host := MatchHost.new()

func _ready() -> void:
	MatchRecorder.silent = true  # a simulated game writes no match log unless matchlog=DIR asks for one (it would fill the person's own folder)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			seed_value = int(arg.substr(5))
		elif arg.begins_with("dice="):
			dice = int(arg.substr(5))
		elif arg.begins_with("mode="):
			mode = arg.substr(5)
		elif arg.begins_with("seconds="):
			seconds = float(arg.substr(8))
		elif arg.begins_with("old=") and arg.length() > 4:
			for part in arg.substr(4).split(","):
				old_seats.append(int(part))
		elif arg == "fine=1":
			fine = true
		elif arg.begins_with("weak="):
			weak = int(arg.substr(5))
		elif arg.begins_with("need="):
			need.assign(arg.substr(5).replace("_", " ").split(","))
		elif arg.begins_with("lv="):
			for part in arg.substr(3).split(","):
				levels.append(int(part))
		elif arg.begins_with("players="):
			players = clampi(int(arg.substr(8)), 2, 8)
		elif arg.begins_with("width="):
			_host.state.width_scale = float(arg.substr(6))
		elif arg == "swap=1":
			swap = true
		elif arg.begins_with("log="):
			log_file = arg.substr(4)
			_log = JsonLog.create(log_file.trim_suffix(JsonLog.PLAIN))
		elif arg == "bait=1":
			bait = true
		elif arg.begins_with("biome="):
			forced_biome = arg.substr(6)
		elif arg.begins_with("result="):
			result_file = arg.substr(7)
		elif arg.begins_with("matchlog="):  # matchlog=DIR: every wizard and thing of the match is written down there (see MatchRecorder)
			MatchRecorder.force = true
			MatchRecorder.folder = arg.substr(9)
	Dice.reset(dice)  # (the same seed and the same dice are the same game, as near as the machine keeps time; dice=N is another game in the same world)
	_host.state.begin(seed_value)
	if mode == "duel":  # (a flat open world, by the seed: no portals to carry them apart, no halls to lose each other in)
		_host.state.first_biome = ["graveyard", "mountains", "jungle", "ashlands"][seed_value % 4]
	if forced_biome != "":
		_host.state.first_biome = forced_biome
	_host.state.next_seed = seed_value
	# (a collapsing world takes the main scene with it, and the match goes on in the next: this stays where it is, above them, as the main scene no longer)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.add_child(_host)  # the host shows the scenes, and this check stays where it is
	_host.go("res://scenes/world.tscn")


## A world of the match has just been built: the person's seat is given to a brain, and the seats named in old= to the old brain.
func _attach() -> void:
	_world = _host.current
	_world.seat_work.give_player_to_a_brain()
	_seats.clear()
	for seat in _world.seats:
		_seats.append(seat)
	if bait:
		_set_up_bait()
	if mode == "duel":
		old_seats.clear()
		if levels.size() < 2:
			old_seats.append(0 if swap else 1)
		_set_up_duel()
	elif players < 8:
		_put_away(players)
	for k in _seats.size():
		if mode == "duel" and levels.size() == 1:  # (one level named in a duel: it is the new brain's, against the old)
			if k == 1 - old_seats[0] and _seats[k] != null and _seats[k].brain is WizardBrain:
				_seats[k].brain.set_level(levels[0])
		elif k < levels.size() and _seats[k] != null and _seats[k].brain is WizardBrain:
			_seats[k].brain.set_level(levels[k])
	for k in _seats.size():
		if old_seats.has(k) and _seats[k] != null:
			_seats[k].brain = WasSkyBrain.new(_seats[k]) if _world.flies() else WasWizardBrain.new(_seats[k])
			if not levels.is_empty():  # (the yardstick plays at the same level as the brain it is set against)
				_seats[k].brain.set_level(levels[mini(k, levels.size() - 1)])
	_worlds += 1
	for k in _seats.size():
		if _seats[k] != null:
			var seat := k
			_seats[k].damaged.connect(func(amount: int) -> void:
				_taken[seat] = _taken.get(seat, 0) + mini(amount, 200)  # (a hazard that kills outright deals 100000: no wizard has more than 200 to lose, so no more than that is counted)
				_last_hit[seat] = _cause_of(_seats[seat]))
	if weak >= 0 and _worlds == 1 and weak < _seats.size() and _seats[weak] != null:
		_seats[weak].max_stamina = 60.0
		_seats[weak].stamina = 60.0
	if _log != null:
		for k in _seats.size():
			var w: Wizard = _seats[k]
			if w == null:
				continue
			var seat := k
			WizardHand.ensure_caster(w).cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float, _i: Dictionary) -> void: _log.write(_clock, "cast", {"seat": seat, "spell": spell}))
			w.damaged.connect(func(amount: int) -> void: _log.write(_clock, "hit", {"seat": seat, "amount": amount, "drawing": w.pen.active(), "speed": int(w.velocity.length()), "floor": w.is_on_floor()}))


## Every seat from `first` on is taken out of the world (far off, still, counted as gone), in every world of the match.
func _put_away(first: int) -> void:
	for k in range(first, _seats.size()):
		if _seats[k] == null:
			continue
		_seats[k].set_physics_process(false)
		_seats[k].global_position = Vector2(-9000.0, -9000.0 - 200.0 * k)
		_seats[k].dead = true
		_seats[k].hide()


## How many seats play in this match.
func _playing() -> int:
	return 2 if mode == "duel" else players


## One wizard, a pond with piranhas, and a page lying in the water: the others are put away.
func _set_up_bait() -> void:
	for k in range(1, _seats.size()):
		if _seats[k] != null:
			_seats[k].set_physics_process(false)
			_seats[k].global_position = Vector2(-9000.0, -9000.0 - 200.0 * k)
			_seats[k].dead = true
			_seats[k].hide()
	var shoals := get_tree().get_nodes_in_group("shoals")
	if shoals.is_empty():
		print("NO SHOAL")
		return
	var shoal: Piranhas = shoals[0]
	var middle := shoal.water.get_center()
	_bait_page = PagePickup.new()
	_bait_page.page = "Ignite"
	_bait_page.position = Vector2(middle.x, shoal.water.end.y)
	_world.add_child(_bait_page)
	var from := _world.ground_below(Vector2(shoal.water.position.x - 260.0, shoal.water.position.y - 300.0))
	_seats[0].global_position = from
	_seats[0].ledger.learn("Ignite")  # (a book that holds this page is not read: it must be one it lacks)
	_seats[0].ledger.pages.erase("Ignite")


## Two wizards face to face on level ground with the same spells; everyone else is put away.
func _set_up_duel() -> void:
	_put_away(2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 977 + 13
	var spells: Array = need.duplicate()  # three attacks, a way about and a defence, as a match's first pages come
	for list: Array in [Pages.RANGED, Pages.RANGED, Pages.RANGED, Pages.MOVES, Pages.DEFENCES]:
		var pick: String = list[rng.randi() % list.size()]
		while spells.has(pick):
			pick = list[rng.randi() % list.size()]
		spells.append(pick)
	var spot := _seats[0].global_position
	_seats[0].global_position = _world.ground_below(spot + Vector2(0.0, -300.0))
	_seats[1].global_position = _world.ground_below(spot + Vector2(320.0, -300.0))
	for k in 2:
		for spell: String in spells:
			_seats[k].ledger.learn(spell)
	_duel_book = spells


var _duel_book: Array = []


func _physics_process(delta: float) -> void:
	if _done:
		return
	var scene := _host.current
	if scene is World and scene != _world:
		_settle += 1
		if _settle >= 3:
			_settle = 0
			_attach()
		return
	if _world == null or scene != _world or not is_instance_valid(_world):
		return
	_clock += delta
	if int(_clock * 60.0) % 3600 == 0:
		print("%4.0f s of play, world %d, %d s of the clock" % [_clock, _worlds, Time.get_ticks_msec() / 1000])
	_log_t += delta
	if _log != null and _log_t >= 0.5:
		_log_t = 0.0
		for k in _seats.size():
			var w: Wizard = _seats[k]
			if is_instance_valid(w) and not w.dead:
				_log.write(_clock, "status", {"seat": k, "x": int(w.global_position.x), "y": int(w.global_position.y), "stamina": int(w.stamina), "max_stamina": int(w.max_stamina), "status": str(w.brain.status())})
	_fine_t += delta
	if fine and _log != null and _fine_t >= 0.1:
		_fine_t = 0.0
		for k in _seats.size():
			var w: Wizard = _seats[k]
			if is_instance_valid(w) and not w.dead and (mode == "royale" or k < 2):
				_log.write(_clock, "wizard", {"seat": k, "x": int(w.global_position.x), "y": int(w.global_position.y), "vx": int(w.velocity.x), "vy": int(w.velocity.y), "stamina": int(w.stamina), "drawing": w.pen.active(), "floor": w.is_on_floor()})
		for shot: Node2D in get_tree().get_nodes_in_group("projectiles"):
			var owner_seat := _seats.find(shot.caster) if "caster" in shot else -1
			_log.write(_clock, "shot", {"seat": owner_seat, "x": int(shot.global_position.x), "y": int(shot.global_position.y), "class": shot.get_class() if shot.get_script() == null else str(shot.get_script().get_global_name())})
	var standing := 0
	var last := mode == "duel" or _seats.size() < 2
	for k in 8:
		var w: Wizard = _seats[k] if k < _seats.size() else null
		if is_instance_valid(w) and not w.dead:
			standing += 1
		elif not _fell.has(k) and k < _playing():
			_fell[k] = _clock
			if is_instance_valid(w):
				_deaths.append({"seat": k, "t": snappedf(_clock, 0.1), "x": int(w.global_position.x), "y": int(w.global_position.y), "cause": _death_cause(k, w)})
	if _clock >= seconds or standing <= 1 or (mode == "duel" and _fell.size() >= 1):
		_finish()


## What a wizard that has just fallen was in: water with piranhas, or out of breath, or neither.
func _cause_of(w: Wizard) -> String:
	if not is_instance_valid(w):
		return "other"
	for shoal: Piranhas in get_tree().get_nodes_in_group("shoals"):
		if shoal.alive() and (shoal.is_biting_at(w.global_position + Vector2(0.0, -6.0)) or shoal.is_biting_at(w.center())):
			return "piranhas"
	if w.lungs.air <= 0.5:
		return "drowned"
	for other: Wizard in _seats:
		if is_instance_valid(other) and other != w and not other.dead and other.global_position.distance_to(w.global_position) < 700.0:
			return "fight"  # (another wizard was about)
	return "alone"  # (no one near, and not water: lava, a fall, thorns, a stone)


## How a wizard fell: drowned or bitten (seen now: drowning does not send the damage signal), else what its last wound was.
func _death_cause(seat: int, w: Wizard) -> String:
	var now := _cause_of(w)
	return now if now in ["piranhas", "drowned"] else str(_last_hit.get(seat, now))


## The pages still lying at the end, and how many of them lie in or beside water (a shoal's, or the sea's): [lying, by a shoal's pond, by the sea or another pond].
func _water_pages() -> Array:
	var lying := 0
	var by_fish := 0
	var by_water := 0
	for node in get_tree().get_nodes_in_group("pages"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		lying += 1
		var at: Vector2 = node.global_position
		for pond: Pond in get_tree().get_nodes_in_group("ponds"):
			if not pond.lava and pond.region().grow(90.0).has_point(at):
				by_water += 1
				for shoal: Piranhas in get_tree().get_nodes_in_group("shoals"):
					if shoal.pond == pond:
						by_fish += 1
						break
				break
	return [lying, by_fish, by_water]


## The levels a wizard has in all its spells, and the copies it has picked up beyond the first of each page.
func _total_levels(w: Wizard) -> int:
	var total := 0
	for page: String in w.ledger.pages:
		total += w.ledger.level(page)
	return total


func _copies_picked(w: Wizard) -> int:
	var picked := 0
	for page: String in w.ledger.pages:
		picked += maxi(0, int(w.ledger.pages[page]) - 1)
	return picked


func _finish() -> void:
	_done = true
	var line := {"mode": mode, "seed": seed_value, "old": old_seats, "levels": levels, "seconds": snappedf(_clock, 0.1), "worlds": _worlds, "taken": _taken, "fell": {}, "stamina": {}, "book": _duel_book, "deaths": _deaths, "pages": {}, "total_levels": {}, "copies": {}, "water_pages": _water_pages(), "bait_taken": bait and not is_instance_valid(_bait_page)}
	for k in 8:
		if k >= _playing():
			continue
		var w: Wizard = _seats[k] if k < _seats.size() else null
		line["fell"][str(k)] = snappedf(_fell[k], 0.1) if _fell.has(k) else -1.0
		line["pages"][str(k)] = w.ledger.pages.size() if is_instance_valid(w) else -1
		# each spell's level is its copies held (at least 1); a copy picked up is one level more than its first
		line["total_levels"][str(k)] = _total_levels(w) if is_instance_valid(w) else 0
		line["copies"][str(k)] = _copies_picked(w) if is_instance_valid(w) else 0
		line["stamina"][str(k)] = int(w.stamina + w.max_stamina) if is_instance_valid(w) and not w.dead else 0  # (stamina and what is left of the maximum: the one who has lost less is ahead when time runs out)
	if _log != null:
		_log.close()
	MatchRecorder.finish(_world)
	JsonLog.wait()  # (the match log and this one are whole before the program ends)
	var text := JSON.stringify(line)
	print("RESULT ", text)
	if result_file != "":
		var file := FileAccess.open(result_file, FileAccess.READ_WRITE if FileAccess.file_exists(result_file) else FileAccess.WRITE)
		file.seek_end()
		file.store_line(text)
		file.close()
	get_tree().quit(0)
