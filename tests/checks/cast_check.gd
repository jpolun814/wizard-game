extends Node
## A person's cast goes through the dedicated server (Stage 3, Slice 6 of docs/handoff/29_authoritative_server.md). This machine joins,
## plays its wizard on to the match, and draws the stroke of the attack its ledger holds, from a tape. The server must read the stroke from
## the records it is sent and cast: the spell is paid for once, the spell is seen here once, and what was seen was sent by the server. A
## stroke that means nothing costs what it costs a person, and says so on this screen. A cast said by a modified client is not believed.
## Run as two copies: `netserver` and `join` (tools/run_checks.py).

const WAIT_SECONDS := 80.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const STROKE_POINTS_PER_TICK := 40  # a tick's cursor samples (a packet holds at most NetInput.MAX_CURSOR_POINTS)
const DONE_FLAG := "cast_still_done.txt"  # written by the joiner when its standing casts are judged
const STILL_CASTS := 5  # strokes drawn standing still in one run (the owner's log had ten casts in one sitting)
const HUMAN_POINTS_PER_TICK := 3  # a stroke drawn at a person's pace: a few samples a tick, over many ticks (issue #5)

var _failures := 0
var _watched: Mob = null  # a creature whose health is read after its own frame (see _physics_process)
var _watched_low := 0
var _watched_frames_hurt := 0


## After every creature's own frame (the lowest priority runs last): what a frame leaves a creature's
## health at is what is drawn, and a copy that mends itself in that frame shows no hurt at all.
func _physics_process(_delta: float) -> void:
	if _watched != null:
		_watched_low = mini(_watched_low, _watched.hp)
		if _watched.hp < _watched.max_hp:
			_watched_frames_hurt += 1


func _ready() -> void:
	process_physics_priority = 100
	await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	# a player hosts the room (role=host) or joins it: a hosted room sends a cast peer to peer, not through the dedicated server
	var host_role := "role=host" in OS.get_cmdline_user_args()
	if host_role:
		# the copies of a job share one folder: a flag an earlier check left there would end this room at once (the joiner
		# writes the flag only after it has joined, which is after this)
		if FileAccess.file_exists(_shared(DONE_FLAG)):
			DirAccess.remove_absolute(_shared(DONE_FLAG))
		Net.host()
	else:
		Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED never reached the waiting room")
		return
	# (the waiting room: every page is known there, so any spell can be drawn; nothing a wizard is dealt in a match is needed)
	var wizard := lab.get("player") as Wizard
	var arena := lab as Arena
	if host_role:
		await _host_until_done()
		return
	var unsettled := await CheckWait.still(get_tree(), wizard)
	if unsettled != "":
		_end("FAILED %s" % unsettled)
		return
	# the person's trail is drawn by the arena's caster, which reads their hand; a caster made on the wizard
	# (the play recorder once made one) is read first and never drawn, so no stroke showed on this screen
	# (a steady run records nothing, so this holds there with or without that fix: it guards the
	# structure, and a free-running client shows the recorder's part)
	_verdict(wizard.caster == null and WizardHand.hand_of(wizard) == arena.caster,
		"the person's strokes are read, and drawn, by the arena's caster")
	if OS.get_environment("WIZARD_STILL") != "":
		await _still_cast(wizard)
		return
	if OS.get_environment("WIZARD_TURRET") != "":
		await _turret_hurt()
		return
	if OS.get_environment("WIZARD_EVERY") != "":
		await _every_spell(arena, wizard)
		return
	var spell := _attack_of(wizard)
	if spell == null:
		_end("FAILED the wizard holds no attack to draw")
		return
	print("cast check: drawing %s (%s, %d stamina)" % [spell.spell_name, spell.gesture, int(spell.cost)])
	var before_stamina := wizard.stamina
	var casts_before := wizard.casts_made
	var cast_here: Array[String] = []  # what this machine itself cast or said: nothing, the server does
	arena.casting.cast_made.connect(func(name: String, _o: Vector2, _a: float, _w: Wizard) -> void: cast_here.append(name))
	arena.rituals.spoken.connect(func(_s: Wizard, id: String, _acc: float, _u: bool) -> void: cast_here.append("chant:" + id))
	var made: Array[Node] = []  # what spells were put in the world while this runs (every spell answers danger_at)
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n.has_method(&"danger_at"):
			made.append(n))
	await _play(wizard, _stroke_of(wizard, spell))
	await get_tree().create_timer(1.0).timeout
	var seen := made.size()
	var paid := before_stamina - wizard.stamina
	print("cast check: spells seen %d, stamina paid %.1f (cost %.1f)" % [seen, paid, spell.cost])
	_verdict(seen >= 1, "the spell was cast and seen on this screen")
	_verdict(paid >= spell.cost * 0.9 and paid < spell.cost * 1.9, "it was paid for once (%.1f of %.1f)" % [paid, spell.cost])
	# a dummy the server hits: its health on this screen follows the server's
	var dummy := get_tree().get_nodes_in_group("mobs").filter(func(m: Node) -> bool: return m.kind == "dummy")[0] as Mob
	await get_tree().create_timer(2.0).timeout
	var hp_lowest := dummy.hp
	var dummy_watch := func() -> void: hp_lowest = mini(hp_lowest, dummy.hp)
	get_tree().physics_frame.connect(dummy_watch)
	await _play(wizard, _stroke_of(wizard, spell))
	await get_tree().create_timer(1.5).timeout
	get_tree().physics_frame.disconnect(dummy_watch)
	print("cast check: the dummy's health on this screen fell from %d to %d" % [dummy.max_hp, hp_lowest])
	_verdict(hp_lowest < dummy.max_hp, "a dummy the server hurt shows its hurt on this screen")
	# the turret keeps its own copy here (it shoots), but its health must follow the server's as the
	# dummies' does, or a screen that hits it can never hurt it
	var turret := get_tree().get_nodes_in_group("mobs").filter(func(m: Node) -> bool: return m.kind == "turret")[0] as Mob
	_verdict(turret.get_node_or_null("Shown") != null, "the waiting room's turret shows the server's health for it")
	# the same flick drawn while walking right: the server's wizard is a way behind this one (the latency), and the stroke must still read
	# as that spell and go the way it was drawn
	await get_tree().create_timer(1.5).timeout  # (the pause after a spell is over)
	var walk_made_from := made.size()
	var walking_before := wizard.stamina
	var walking_frame := Engine.get_physics_frames()
	await _play(wizard, _walking(_stroke_of(wizard, spell), 20))
	var arrived: Variant = await _wait_for(func() -> Variant: return true if made.size() > walk_made_from else null)
	for settle in 3:
		await get_tree().physics_frame  # (it is placed a frame or two after it enters)
	var shot: Node2D = made[walk_made_from] as Node2D if arrived != null else null
	var shot_x := shot.global_position.x if shot != null and is_instance_valid(shot) else NAN
	for flight in 6:
		await get_tree().physics_frame
	var walking_low := await _lowest_for(wizard, 1.0)
	var walking_paid := walking_before - walking_low.x
	var walking_regained := Wizard.STAMINA_REGEN * float(int(walking_low.y) - walking_frame) / float(Engine.physics_ticks_per_second)
	var walked_spells := made.slice(walk_made_from)
	print("cast check: walking, spells seen %d, paid %.1f" % [walked_spells.size(), walking_paid])
	_verdict(walked_spells.size() >= 1, "a stroke drawn while walking is still read as the spell")
	var shot_later := shot.global_position.x if shot != null and is_instance_valid(shot) else NAN
	print("cast check: the shot went from x=%.0f to x=%.0f" % [shot_x, shot_later])
	_verdict(shot_later > shot_x + 5.0, "and goes the way it was drawn (right)")
	_verdict(walking_paid + walking_regained >= spell.cost - 0.5, "and paid for (%.1f fall, %.1f regained)" % [walking_paid, walking_regained])
	# a spell that soaks its caster: the server soaks the wizard, and this screen's wizard is wet only because the snapshot says so
	var bathe: Spell = SpellData.spells["Bathe"]
	await get_tree().create_timer(2.0).timeout
	await _play(wizard, _stroke_of(wizard, bathe))
	await get_tree().create_timer(1.0).timeout
	print("cast check: after Bathe the wizard's wet time here is %.1f" % wizard.wet_time)
	_verdict(wizard.wet_time > 0.0, "a wizard the server soaked is wet on this screen")
	# a spell that makes nothing in the world (it wraps the caster): it is still one cast, run once here
	await get_tree().create_timer(2.0).timeout
	await _play(wizard, _stroke_of(wizard, SpellData.spells["Barrier"]))
	await get_tree().create_timer(1.0).timeout
	# a pit dug in the ground: the server digs it, and this screen shows it only because the server said so
	var pit_spell: Spell = SpellData.spells["Sinkhole"]
	var pit_words: Array[String] = []
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n is FloatText:
			pit_words.append((n as FloatText).text))
	var ground := arena.terrain()
	var pit_at := wizard.global_position + Vector2(150.0 * wizard.facing, 0.0)
	var solid_before := _solid_count(ground, pit_at)
	await get_tree().create_timer(3.0).timeout  # (stamina comes back)
	await _play(wizard, _stroke_of(wizard, pit_spell, true))
	await get_tree().create_timer(4.0).timeout
	var solid_after := _solid_count(ground, pit_at)
	print("cast check: ground near the pit, solid points %d before and %d after" % [solid_before, solid_after])
	_verdict(solid_after < solid_before, "a pit the server dug shows in this screen's ground")
	# a scribble that means nothing: it costs what it costs a person and says one word
	var words: Array[String] = []
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n is FloatText:
			words.append((n as FloatText).text))
	var stamina_before := wizard.stamina
	var frame_before := Engine.get_physics_frames()
	await _play(wizard, _scribble(wizard))
	var low := await _lowest_for(wizard, 1.0)
	var misfire_paid := stamina_before - low.x
	# stamina comes back at STAMINA_REGEN a second from the moment the first spell's pause is over, so what is paid is what it fell by plus that
	var regained := Wizard.STAMINA_REGEN * float(int(low.y) - frame_before) / float(Engine.physics_ticks_per_second)
	print("cast check: scribble paid %.1f, words shown %s" % [misfire_paid, str(pit_words) + " stamina " + str(wizard.stamina) + " gesture " + pit_spell.gesture + " buttons " + str(pit_spell.buttons) + " cost " + str(pit_spell.cost)])
	_verdict(words.has("Misfire"), "a stroke that means nothing shows its word on this screen")
	_verdict(words.size() == 1 and words[0] == "Misfire", "and nothing else is dealt on this screen: the copy of the spell cast earlier does no harm here (%s)" % str(words))
	_verdict(misfire_paid + regained >= Casting.MISFIRE_COST - 0.5 and misfire_paid < Casting.MISFIRE_COST * 1.9,
		"and costs what it costs a person (%.1f fall, %.1f regained)" % [misfire_paid, regained])
	# a chant, said from the typed keys: the Rift tears the wizard away and leaves it no stamina
	var place_before := wizard.global_position
	await _play(wizard, _chant(RitualInput.RITUALS["rift"]["text"]))
	await get_tree().create_timer(1.5).timeout
	var moved := wizard.global_position.distance_to(place_before)
	print("cast check: the Rift moved the wizard %.0f px" % moved)
	_verdict(moved > 100.0, "a chant is said by the server and its effect comes back")
	# six spells were cast (Ignite three times, Bathe, Barrier, Sinkhole), and this screen's copy of the wizard counts a cast only when it runs the recipe
	# itself: so one spawn of each is exactly four, and a second or a missing one is not
	print("cast check: casts counted on this screen %d" % (wizard.casts_made - casts_before))
	_verdict(wizard.casts_made - casts_before == 6, "each cast was spawned here exactly once (%d of 6)" % (wizard.casts_made - casts_before))
	_verdict(cast_here.is_empty(), "this machine cast and said nothing of its own (%s)" % str(cast_here))
	# a spell that lasts, still alive when the match begins: the server's cast goes with the room, and this machine's world is not hurt by it
	await get_tree().create_timer(3.0).timeout
	await _play(wizard, _stroke_of(wizard, SpellData.spells["Firewall"], true))
	await get_tree().create_timer(0.5).timeout
	lab.call("_on_book_touched", lab.get("player"))
	var crossed: Variant = await _wait_for(func() -> Variant: return true if host.current != null and not host.current is Lab else null)
	_verdict(crossed != null, "the match began while a cast was alive")
	await get_tree().create_timer(2.0).timeout
	_end("PASSED" if _failures == 0 else "FAILED (%d)" % _failures)


## The attack this wizard was dealt, or null.
## One Ignite drawn standing still, at a person's own pace: the stroke spread over many ticks, as a hand draws it. It must be
## spawned on this screen once (issue #5: a standing-still Ignite made two Fireballs on a networked waiting room).
func _still_cast(wizard: Wizard) -> void:
	var spell: Spell = SpellData.spells["Ignite"]
	var before := wizard.casts_made
	# "idle" leaves a gap longer than the server's quiet time (NetInput.Queue.QUIET_TICKS, three seconds)
	var gap := 4.0 if OS.get_environment("WIZARD_STILL") == "idle" else 1.0
	for cast in STILL_CASTS:
		await get_tree().create_timer(gap).timeout
		await _play(wizard, _stroke_of(wizard, spell, false, 150.0, HUMAN_POINTS_PER_TICK))
	await get_tree().create_timer(1.5).timeout
	var casts := wizard.casts_made - before
	print("cast check: standing still, %d Ignites drawn at a human pace: spawned here %d" % [STILL_CASTS, casts])
	var flag := FileAccess.open(_shared(DONE_FLAG), FileAccess.WRITE)
	if flag != null:
		flag.store_string("done")
	_verdict(casts == STILL_CASTS, "each stroke standing still is spawned here once (%d of %d)" % [casts, STILL_CASTS])
	_end("PASSED" if _failures == 0 else "FAILED (%d)" % _failures)


## The host of a hosted room waits in it until the joiner has played its stroke (the joiner writes DONE_FLAG).
func _host_until_done() -> void:
	var limit := get_tree().create_timer(WAIT_SECONDS * 2.0)
	while limit.time_left > 0.0 and not FileAccess.file_exists(_shared(DONE_FLAG)):
		await get_tree().process_frame
	var joined := FileAccess.file_exists(_shared(DONE_FLAG))
	print("cast check: host stayed in its room while the joiner cast: %s" % str(joined))
	_end("PASSED" if joined else "FAILED the joiner never finished")


func _shared(name: String) -> String:
	return OS.get_environment("WIZARD_SHARED").path_join(name)


func _attack_of(wizard: Wizard) -> Spell:
	for name: String in Pages.RANGED:
		if wizard.ledger.knows_spell(name):
			return SpellData.spells[name]
	return null


## The records of a stroke of this spell, in front of the wizard: the buttons held and the cursor's way, then the buttons let go.
func _stroke_of(wizard: Wizard, spell: Spell, low := false, ahead := 150.0,
		per_tick := STROKE_POINTS_PER_TICK) -> Array[InputRecord]:
	var spot := wizard.center() + Vector2(ahead * wizard.facing, 30.0 if low else -20.0)
	var points := BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), spot, float(spell.drawn.get("size", 1.0)))
	var out: Array[InputRecord] = []
	for start in range(0, points.size(), per_tick):
		var rec := InputRecord.new()
		rec.buttons = spell.buttons
		rec.cursor = points.slice(start, start + per_tick)
		out.append(rec)
	out.append(InputRecord.new())  # the buttons let go: the stroke is read
	return out


## How many of the points on a grid around a place are inside the ground.
func _solid_count(ground: Terrain, around: Vector2) -> int:
	var count := 0
	for dx in range(-80, 81, 8):
		for dy in range(0, 161, 8):
			if ground.solid_at(around + Vector2(dx, dy)):
				count += 1
	return count


## The lowest the wizard's stamina gets in this many seconds (it comes back a little as it goes, so the last reading is not what was paid).
func _lowest_for(wizard: Wizard, seconds: float) -> Vector2:
	var lowest := wizard.stamina
	var at := Engine.get_physics_frames()
	var limit := get_tree().create_timer(seconds)
	while limit.time_left > 0.0:
		if wizard.stamina < lowest:
			lowest = wizard.stamina
			at = Engine.get_physics_frames()
		await get_tree().process_frame
	return Vector2(lowest, at)


## The records of a stroke made with the right key held all through, after some ticks of walking on its own.
func _walking(stroke: Array[InputRecord], lead: int) -> Array[InputRecord]:
	var out: Array[InputRecord] = []
	for tick in lead:
		var step := InputRecord.new()
		step.walk = 1.0
		out.append(step)
	for rec in stroke:
		rec.walk = 1.0
		out.append(rec)
	return out


## A line that wanders and doubles back, which no spell is: the recognizer finds nothing in it.
func _scribble(wizard: Wizard) -> Array[InputRecord]:
	var spot := wizard.center() + Vector2(150.0 * wizard.facing, -20.0)
	var points := PackedVector2Array()
	for i in 120:
		var a := float(i) * 0.9
		points.append(spot + Vector2(cos(a * 1.7) * 60.0 * (1.0 - float(i) / 150.0), sin(a * 2.3) * 40.0 + float(i % 7) * 3.0))
	var out: Array[InputRecord] = []
	for start in range(0, points.size(), STROKE_POINTS_PER_TICK):
		var rec := InputRecord.new()
		rec.buttons = SpellData.LEFT
		rec.cursor = points.slice(start, start + STROKE_POINTS_PER_TICK)
		out.append(rec)
	out.append(InputRecord.new())
	return out


## The records of a chant: Enter opens the box, the words go in, Enter says them.
func _chant(words: String) -> Array[InputRecord]:
	var opened := InputRecord.new()
	opened.enter = true
	opened.typed = words
	var said := InputRecord.new()
	said.enter = true
	return [opened, said, InputRecord.new()]


## Plays the records as the wizard's own keys, one a tick, and waits for them to be taken.
func _play(wizard: Wizard, records: Array[InputRecord]) -> void:
	wizard.tape_in = records
	wizard.tape_at = 0
	while wizard.tape_at < records.size():
		await get_tree().physics_frame


## Every spell, drawn here as a person draws it (WIZARD_EVERY is "shard/of": 0/3 draws every third
## spell, so the work is shared). Each must be cast once here (the cast made ahead and the server's
## are one) and paid for once; a spell paid in maximum stamina is the server's alone, and is only
## counted. What the body was taken back by is printed for each, so a spell that hurts the body
## shows up by name.
func _every_spell(arena: Arena, wizard: Wizard) -> void:
	var parts := OS.get_environment("WIZARD_EVERY").split("/")
	var shard := int(parts[0])
	var of := maxi(int(parts[1]), 1) if parts.size() > 1 else 1
	var names: Array = SpellData.spells.keys()
	names.sort()
	var said: Array[String] = []  # the words shown on this screen (a refusal says one)
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n is FloatText:
			said.append((n as FloatText).text))
	var index := -1
	for name: String in names:
		var spell: Spell = SpellData.spells[name]
		if spell.gesture == "" or spell.buttons == 0:
			continue
		index += 1
		if OS.get_environment("WIZARD_ONLY") != "" and not name in OS.get_environment("WIZARD_ONLY").split(","):
			continue
		if index % of != shard and OS.get_environment("WIZARD_ONLY") == "":
			continue
		var ready: Variant = await _wait_for(func() -> Variant:
			return true if not wizard.dead and not wizard.fainted and wizard.stamina >= spell.cost else null)
		if ready == null:
			_verdict(false, "%s: the wizard could not draw it (dead %s, fainted %s, stamina %.0f)" % [
				name, wizard.dead, wizard.fainted, wizard.stamina])
			continue
		var stamina_before := wizard.stamina
		var casts_before := wizard.casts_made
		var snapped_before := Net.snapped_px
		var frame_before := Engine.get_physics_frames()
		said.clear()
		await _play(wizard, _stroke_of(wizard, spell, spell.targeting == "positional"))
		# (the cast is the server's, and arrives after the round trip: wait for it, then for a second
		# cast that should not come)
		for waited in 240:
			if wizard.casts_made > casts_before:
				break
			await get_tree().physics_frame
		var low := await _lowest_for(wizard, 1.0)
		await get_tree().create_timer(1.0).timeout
		var casts := wizard.casts_made - casts_before
		var paid := stamina_before - low.x
		var regained := Wizard.STAMINA_REGEN * float(int(low.y) - frame_before) / float(
			Engine.physics_ticks_per_second)
		var corrected := Net.snapped_px - snapped_before
		print("every spell: %s: cast %d, paid %.1f (+%.1f regained) of %.1f, body taken back %.2f px (the server moves the person between casts), said %s" % [
			name, casts, paid, regained, spell.cost, corrected, str(said)])
		var refused: Array[String] = ["Aim at someone", "No ceiling"]
		var said_no := said.any(func(word: String) -> bool: return word in refused)
		if said_no:
			# a spell with nothing to act on says so: refused before the cast (the one made ahead is
			# undone: none counted) or in its own recipe (counted, once)
			_verdict(casts <= 1, "%s, refused, is not cast twice here (%d)" % [name, casts])
			continue
		_verdict(casts == 1, "%s is cast once here (%d)" % [name, casts])
		if spell.pays_max() or name == "Wild Shape":
			continue  # (paid in greatest stamina, or in the stamina of a bear)
		var priced_by_size := spell.size_from != Spell.Size.NONE
		_verdict(paid + regained >= (1.0 if priced_by_size else spell.cost - 0.5) and paid < spell.cost * 1.9,
			"%s is paid for once (%.1f of %.1f)" % [name, paid + regained, spell.cost])
	_end("PASSED" if _failures == 0 else "FAILED (%d)" % _failures)


## The server (tests/checks/turret_server.gd) stands this person before the room's turret; a stroke
## drawn at it must hurt it, and this screen must show that.
func _turret_hurt() -> void:
	var turret := get_tree().get_nodes_in_group("mobs").filter(
		func(m: Node) -> bool: return m.kind == "turret")[0] as Mob
	var wizard := (get_tree().get_first_node_in_group(&"match_host") as MatchHost).current.get("player") as Wizard
	await _wait_for(func() -> Variant:
		return true if absf(wizard.global_position.x - turret.global_position.x) < 200.0 else null)
	await get_tree().create_timer(1.0).timeout
	# every creature the server has in the room is drawn here (a copy that stayed at the start of its
	# summoning fade was clear: shots stopped on it with nothing to be seen)
	var clear: Array[String] = []
	for m: Node in get_tree().get_nodes_in_group("mobs"):
		if (m as Mob).modulate.a < 0.9:
			clear.append((m as Mob).name)
	_verdict(clear.is_empty(), "every creature of the waiting room is drawn here (clear: %s)" % str(clear))
	_watched = turret
	_watched_low = turret.hp
	for name in ["Fire Breath", "Spark", "Frostbolt"]:
		await _play(wizard, _stroke_of(wizard, SpellData.spells[name]))
		await get_tree().create_timer(3.0).timeout
	_watched = null
	_verdict(_watched_low < turret.max_hp and _watched_frames_hurt >= 30,
		"the turret the server hurt shows its hurt on this screen, and keeps it (%d of %d, %d frames)" % [
			_watched_low, turret.max_hp, _watched_frames_hurt])
	# a lift cast on oneself (the owner's 10 px correction): its corrections are the walk's
	await get_tree().create_timer(3.0).timeout
	var before := Net.snapped_px
	await _play(wizard, _stroke_of(wizard, SpellData.spells["Updraft"], true, 0.0))
	await get_tree().create_timer(4.0).timeout
	var corrected := Net.snapped_px - before
	_verdict(corrected < _self_cast_bar(), "a lift cast on oneself is corrected by %.2f px" % corrected)
	# a cast made here ahead of the server that the server never makes (a refused one): it goes
	var arena := (get_tree().get_first_node_in_group(&"match_host") as MatchHost).current as Arena
	var casts_before := wizard.casts_made
	var strays: Array = []
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n.has_method(&"danger_at"):
			strays.append(n))
	arena.casts.predict("Updraft", "positional", wizard.global_position + Vector2(300.0, 0.0), 0.0,
		{}, wizard, 7)
	var made_here := strays.size()
	for tick in CastSpawn.PREDICTION_TICKS + 30:
		await get_tree().physics_frame
	var left := strays.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	_verdict(made_here >= 1 and left.is_empty() and wizard.casts_made == casts_before,
		"a cast made here that the server never answers is taken away (%d made, %d left, casts %d to %d)" % [
			made_here, left.size(), casts_before, wizard.casts_made])
	_end("PASSED" if _failures == 0 else "FAILED (%d)" % _failures)


## What a person's own cast may be corrected by: the bar of the lag the check runs under.
func _self_cast_bar() -> float:
	return 130.0 if OS.get_environment("WIZARD_LAG_MS") != "" else 8.0


func _verdict(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


func _wait_for(look: Callable) -> Variant:
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


func _end(what: String) -> void:
	print("cast check: %s" % what)
	get_tree().quit(0 if what == "PASSED" else 1)
