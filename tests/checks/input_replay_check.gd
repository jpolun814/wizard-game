extends Check

## Everything a wizard does comes through its tick's input record, so a match is a function of its records. A world is played live, a person's keys and mouse driving the
## person's wizard (walking, a jump, a drop, a stroke, a chant, a punch) and the brains driving the others; every wizard's record of every tick is written down. The same
## world, made again from the same seed, is then played with those records and nothing else (no keys, no thinking): it must be the same match, tick for tick.
## A third world is played live again, to show that the first two differ in nothing but who made the records.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/input_replay_check.tscn

const SEED := 5
const CHANT := "celeriter curre"  # (haste: a chant the person may be dealt; the check teaches it them)
const TICKS := 1500
const THINK_PHASE := 6  # the brains think on a frame of the physics clock that is a multiple of this: both worlds begin on one, so they think alike

var _pen_circle := PackedVector2Array()


func _ready() -> void:
	var live := await _play({})
	var again := await _play({})
	_verdict(live["digest"] == again["digest"], "two live matches of one seed, one person's script, are the same match (%s)" % _where(live["digest"], again["digest"]))
	var replay := await _play(live["tapes"])
	_verdict(replay["digest"] == live["digest"], "and the match played from the records alone is that match (%s)" % _where(live["digest"], replay["digest"]))
	var seen: Dictionary = live["seen"]
	print("what the records held: %s" % seen)
	for what: String in ["walk", "jump", "drop", "stroke", "typed", "enter", "punch", "brain walk", "brain jump", "brain stroke"]:
		_verdict(seen.get(what, 0) > 0, "the records held %s (%d)" % [what, seen.get(what, 0)])
	_verdict(live["strokes"] > 0 and replay["strokes"] == live["strokes"], "the person's stroke was read, and read again from the records (%d, %d)" % [live["strokes"], replay["strokes"]])
	_verdict(live["chants"] > 0 and replay["chants"] == live["chants"], "a chant was said, and said again from the records (%d, %d)" % [live["chants"], replay["chants"]])
	print("the match is its records" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## Where two runs first part, for the report.
func _where(a: Array, b: Array) -> String:
	for k in mini(a.size(), b.size()):
		if a[k] != b[k]:
			var one: PackedStringArray = a[k].split("|")
			var two: PackedStringArray = b[k].split("|")
			var apart := PackedStringArray()
			for j in mini(one.size(), two.size()):
				if one[j] != two[j]:
					apart.append("%s -> %s" % [one[j], two[j]])
			return "first apart at tick %d: %s" % [k, " ;; ".join(apart)]
	return "same" if a.size() == b.size() else "lengths %d, %d" % [a.size(), b.size()]


## One world of this seed played for TICKS ticks. With tapes ({wizard name: records}) every wizard is fed its own; without, the person's script plays on the keys and mouse.
func _play(tapes: Dictionary) -> Dictionary:
	while Engine.get_physics_frames() % THINK_PHASE != 0:
		await get_tree().physics_frame
	var held := MatchState.new()
	held.random_start = false
	held.arrive_by_portal = false
	held.next_seed = SEED
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = held
	add_child(world)
	await get_tree().physics_frame
	for k in THINK_PHASE:  # (the world is made on the frame it was begun: wait for the next one that is a multiple)
		if Engine.get_physics_frames() % THINK_PHASE == 0:
			break
		await get_tree().physics_frame
	var wizards: Array[Wizard] = []
	for w: Wizard in get_tree().get_nodes_in_group("wizards"):
		if world.is_ancestor_of(w):
			wizards.append(w)
	wizards.sort_custom(func(a: Wizard, b: Wizard) -> bool: return String(a.name) < String(b.name))
	var person: Wizard = world.player
	person.ledger.learn_all()
	person.max_stamina = 1.0e6
	person.stamina = 1.0e6
	person.infinite_time = 1.0e6
	for w in wizards:
		if tapes.has(String(w.name)):
			for rec: InputRecord in tapes[String(w.name)]:
				w.tape_in.append(rec.duplicate())
		else:
			w.tape_on = true
	var digest: Array = []
	var chants := 0
	var strokes := [0]
	world.caster.stroke_read.connect(func(_m: int, _p: PackedVector2Array, _g: String, _s: float) -> void: strokes[0] += 1)  # (the person's own caster reads their strokes)
	for tick in TICKS:
		if tapes.is_empty():
			_script(world, person, tick)
		await get_tree().physics_frame
		digest.append(_digest(wizards))
	for w in wizards:
		chants += w.chant_box.spoken
	var out := {"digest": digest, "tapes": {}, "chants": chants, "seen": {}, "strokes": strokes[0]}
	for w in wizards:
		out["tapes"][String(w.name)] = w.tape_out.duplicate()
		_tally(out["seen"], w.tape_out, "" if w == person else "brain ")
	world.queue_free()
	await get_tree().process_frame
	return out


## What the person does, tick by tick, on the keys and the mouse.
func _script(world: World, person: Wizard, tick: int) -> void:
	var view := get_viewport().get_visible_rect().size
	match tick:
		20: Input.action_press("move_right")
		60: Input.action_release("move_right")
		70: Input.action_press("move_left")
		100: Input.action_release("move_left")
		120: Input.action_press("jump")
		140: Input.action_release("jump")
		200: Input.action_press("move_down")  # S on the ground: down through a wooden platform, if there is one
		230: Input.action_release("move_down")
		260: _key(KEY_P, true)
		264: _key(KEY_P, false)
		300:
			Input.action_press("school_left")
			_mouse(view * 0.5 + Vector2(60.0, 0.0))
		301, 304, 307, 310, 313, 316, 319, 322, 325, 328, 331, 334:
			var turn := float(tick - 301) / 33.0 * TAU
			_mouse(view * 0.5 + Vector2(cos(turn), sin(turn)) * 60.0)
		340: Input.action_release("school_left")
		400:
			var press := InputEventAction.new()  # Enter opens the chant box
			press.action = &"start_ritual"
			press.pressed = true
			Input.parse_input_event(press)
		_:
			if tick >= 410 and tick < 410 + 3 * CHANT.length() and (tick - 410) % 3 == 0:
				_letter(CHANT[(tick - 410) / 3])
			elif tick == 410 + 3 * CHANT.length() + 6:
				_press_key(KEY_ENTER)  # Enter says what is in the box


## A key of the keyboard to whatever has the focus (the box on the screen, once it is open).
func _letter(letter: String) -> void:
	_press_key(OS.find_keycode_from_string(letter.to_upper()) if letter != " " else KEY_SPACE, letter.unicode_at(0))


func _press_key(code: Key, unicode := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		get_viewport().push_input(event)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _mouse(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## The wizards as they stand: where, how strong, what they have said.
func _digest(wizards: Array[Wizard]) -> String:
	var parts := PackedStringArray()
	for w in wizards:
		parts.append("%s %.1f,%.1f %d %d %d" % [w.name, w.global_position.x, w.global_position.y, int(w.stamina), w.chant_box.spoken, get_tree().get_nodes_in_group("danger").size()])
	return "|".join(parts)


## What kinds of thing a wizard's records held.
func _tally(into: Dictionary, records: Array, who: String) -> void:
	for rec: InputRecord in records:
		for pair: Array in [["walk", rec.walk != 0.0], ["jump", rec.jump], ["drop", rec.drop and rec.walk == 0.0 and not rec.climb], ["stroke", rec.buttons != 0 and not rec.cursor.is_empty()], ["typed", rec.typed != ""],
				["enter", rec.enter], ["punch", rec.punch]]:
			if pair[1]:
				into[who + pair[0]] = into.get(who + pair[0], 0) + 1
