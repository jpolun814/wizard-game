class_name DuelLog
extends Node

## Writes down one round of a Duel in detail, so the way a person fights and dodges can be read
## afterwards and set against the AI's. One file a round, in
## user://duel_logs/, as a `JsonLog`. Every record has `t` (seconds since the round began) and
## `type`:
##   round   round, seed, level;  book  who, pages     at the start
## wizard both wizards, twenty times a second: who x y vx vy stamina max_stamina drawing floor; the
## person's has the mouse in the world (mouse_x, mouse_y), the
##           AI's what its brain is doing (status)
##   shot    every shot in the world, twenty times a second: owner (person, ai or null) class x y
##   cast    who spell;  misfire  who (a stroke that matched nothing)
## hit who amount, and `near`: every shot and spell within reach then (class, owner, x and y from
## the one hurt)
##   end     winner

const GAP := 0.05
const REACH := 140.0
# (an AI tool writes its rounds elsewhere, so they are never taken for a person's)
static var folder := "user://duel_logs"

var _log: JsonLog
var _person: Wizard
var _ai: Wizard
var _clock := 0.0
var _next := 0.0
var _done := false
var _flush_in := 1.0


func begin(arena: Arena, person: Wizard, ai: Wizard, round_number: int, seed_value: int,
	level: int) -> void:
	_person = person
	_ai = ai
	JsonLog.pack_leftovers(folder)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	_log = JsonLog.create("%s/duel_%s_r%d" % [folder, stamp, round_number])
	if _log == null:
		return
	_write("round", {"round": round_number, "seed": seed_value, "level": level})
	_write("book", {"who": "person", "pages": person.ledger.pages.keys()})
	_write("book", {"who": "ai", "pages": ai.ledger.pages.keys()})
	arena.caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
		_i: Dictionary) -> void: _write("cast", {"who": "person", "spell": spell}))
	arena.caster.misfired.connect(func() -> void: _write("misfire", {"who": "person"}))
	WizardHand.ensure_caster(ai).cast_resolved.connect(func(spell: String, _t: String, _o: Vector2,
		_a: float,
		_i: Dictionary) -> void: _write("cast", {"who": "ai", "spell": spell}))
	person.damaged.connect(_hurt.bind(person))
	ai.damaged.connect(_hurt.bind(ai))


func _physics_process(delta: float) -> void:
	if _log == null or _done:
		return
	_clock += delta
	_flush_in -= delta
	if _flush_in <= 0.0:
		_flush_in = 1.0
		_log.flush()  # (so a round cut short, or read while it goes on, is all there)
	if _clock < _next:
		return
	_next = _clock + GAP
	for who in [["person", _person], ["ai", _ai]]:
		var w: Wizard = who[1]
		if not is_instance_valid(w) or w.dead:
			continue
		var fields := {"who": who[0], "x": int(w.global_position.x), "y": int(w.global_position.y),
			"vx": int(w.velocity.x), "vy": int(w.velocity.y),
			"stamina": int(w.stamina), "max_stamina": int(w.max_stamina), "drawing": w.pen.active(),
				"floor": w.is_on_floor()}
		if w == _person:
			var mouse := w.get_global_mouse_position()
			fields["mouse_x"] = int(mouse.x)
			fields["mouse_y"] = int(mouse.y)
		elif w.brain != null:
			fields["status"] = str(w.brain.status())
		_write("wizard", fields)
	for shot in get_tree().get_nodes_in_group("shots"):
		if shot is Node2D and is_instance_valid(shot):
			_write("shot",
				{"owner": _owner(shot), "class": _class(shot), "x": int(shot.global_position.x),
				"y": int(shot.global_position.y)})


func _hurt(amount: int, victim: Wizard) -> void:
	var near := []
	for group in ["shots", "danger", "fires", "lasting", "rocks"]:
		for node in get_tree().get_nodes_in_group(group):
			if (node is Node2D and is_instance_valid(node) and node != victim
					and node.global_position.distance_to(victim.global_position) < REACH):
				var entry := {"class": _class(node), "owner": _owner(node),
					"x": int(node.global_position.x - victim.global_position.x),
					"y": int(node.global_position.y - victim.global_position.y)}
				if not near.has(entry):
					near.append(entry)
	_write("hit", {"who": "person" if victim == _person else "ai", "amount": amount, "near": near})


func _owner(node: Node) -> Variant:
	var by: Variant = node.get("caster")
	if by == null:
		by = node.get("_shooter")
	if by == _person:
		return "person"
	if by == _ai:
		return "ai"
	return null


func _class(node: Node) -> String:
	var script: Script = node.get_script()
	return (str(script.get_global_name()) if script != null and str(script.get_global_name()) != ""
			else node.get_class())


func finish(winner: String) -> void:
	if _log == null or _done:
		return
	_write("end", {"winner": winner})
	_done = true
	_log.close()


func _exit_tree() -> void:
	finish("left")


func _write(type: String, fields := {}) -> void:
	if _log != null:
		_log.write(_clock, type, fields)
