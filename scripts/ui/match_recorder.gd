class_name MatchRecorder
extends Node

## Writes down a whole match, for everyone in it, so that it can be read afterwards or played back:
## the AI's own decisions are in it too. One file a world, in
## user://match_logs/ (an AI tool or a benchmark may write elsewhere, see `folder`), as a `JsonLog`.
## The folder is kept under `BUDGET` bytes: the oldest files go
## first. Every record has `t` (seconds since the world began) and `type`:
##   head         the match: seed, stage, world, biome
## wizard every wizard, wherever it is, ten times a second: id name kind(person|brain) level x y vx
## vy facing floor stamina max_stamina flags anim goal
## target cooldown, and for an AI its strength (how fit it thinks itself to fight), caution and
## recharging (holding its spells to get stamina back)
## (flags: letters, W wet B burning O oiled F frozen S slowed Z asleep or fainted D dazed H hasted V
## veiled M muted L flying, T tangled Q mired I bleeding X hexed N on the run, P drawing a spell,
## C typing a chant, E waiting for a way over water, R resting, G holding its spells to recharge)
## person the person at this machine, twenty times a second: x y vx vy floor stamina max_stamina
## drawing anim, then where their screen is centered
##                (view_x view_y) and its zoom
##   mouse        the mouse in the world, twenty times a second: x y
## controls what is asked of the body, twenty times a second: move (-1 0 1), jump, buttons (1 left 2
## right 4 middle)
## key a key went down or up: key, down; click a mouse button: button, down, x, y; typed the chant
## words as typed: text
## states a wizard's states changed (hexed, silenced, wet ...): id, states {state: seconds left, -1
## for no clock}
##   chant        a person or an AI finished a chant: id ritual accuracy unfinished
##   book         a wizard's pages, when they change: id pages levels (page -> how many copies)
##                and familiar (its school, or "" for none; 33_familiars.md)
##   familiar     a bond or a swap: wizard (its id), school (the new one), from (the one it had, or
##                ""), at (x y)
##   cast         a spell went off: id spell targeting x y aim stamina
## misfire a stroke matched nothing: id; stroke one of the person's strokes as drawn: id buttons
## gesture score points
## decision the AI chose a spell: id choice, the gap to its rival, whether it saw them, and the
## scores that were above zero
##   hit          a wizard took a blow: victim by with(the class that struck) amount max_stamina x y
##               (also what a breath run out takes, about once a second: with drowning, ice or
##               Vacuum, see Lungs.tell_loss). Under the dedicated server a person's log has the
##               blows their wizard took and struck, as that server tells them (see BlowNews): `by`
##               null too for a striker they were not shown; victim, x, y null for a victim they
##               were not shown; max_stamina null for any victim but their own
## heal a wizard mended: id amount; fall a wizard fell: id x y; page a wizard read a page: id page x
## y
## terrain the ground once, as the world begins: width height in 32 px tiles; terrain_row one a row
## that holds ground: y, runs [[first, last]] of solid tiles
## object what is in the world, at a pace of its own: id class owner x y (and hp for a creature),
## shots twenty times a second, creatures and clouds four times
## new / gone a thing appeared or went: id class owner x y (`new` says whether it is a shot:
## anything thrown or cast that travels)
## snapshot everything lasting and every page lying about, every few seconds, so a reader can start
## anywhere
##   dig, walls, douse, astray   written by those who call `event`
##   end          the world is over

const BUDGET := 400 * 1024 * 1024
const WIZARD_GAP := 0.1
const SHOT_GAP := 0.05
const OBJECT_GAP := 0.25
const SNAP_GAP := 5.0
const HAND_GAP := 0.05
const SHOT_GROUPS := ["shots", "projectiles"]
const OBJECT_GROUPS := ["mobs", "clouds", "rocks", "fires", "lasting", "pages", "danger"]

# the records a hitch is explained by: things that happen. (Not a heal: most are a point every half
# second while a heal lasts, which pushed everything else out, and what began one is a cast or a
# chant.)
const RECENT_KINDS := ["cast", "hit", "fall", "page", "chant", "misfire", "portal", "dig",
	"douse", "walls"]
const RECENT_KEEP := 3

## True where a benchmark or an AI tool wants a recording (the game itself records only matches
## someone
## plays).
static var force := false
## True where a run of simulated games (ai_tools/arena/ai_arena.gd) has not asked for a recording:
## it
## must not fill the person's own folder of matches.
static var silent := false
static var folder := "user://match_logs"
var arena: Node
# the last few records of the kinds that explain a hitch, newest last, and how many of each have
# been written: of this world only, as the recorder is (the performance log reads both)
var recent: Array = []
var counts := {}
var _path := ""
var _log: JsonLog
var _clock := 0.0
var _wizard_in := 0.0
var _shot_in := 0.0
var _object_in := 0.0
var _snap_in := 2.0
var _hand_in := 0.0
var _typed := ""
var _flush_in := 2.0
var _hooked := {}   # wizard instance id -> true
var _states := {}   # wizard instance id -> the states as last written
var _person_hooked := false
var _fallen := {}   # wizard instance id -> true, once its FALL is written
var _books := {}    # wizard instance id -> the book as last written
var _known := {}    # object instance id -> true, for what has been written as new


## Called by each world as it is built. A match someone plays is always recorded; an AI tool is not,
## unless it set `force`.
static func attach(to_arena: Node) -> void:
	if silent and not force:
		return
	if not force and (not Library.real_match() or not bool(GameSettings.get_value("record_logs"))):
		return
	if Net.dedicated or (Net.online() and not GameSettings.get_value("share_logs")):
		return
	var recorder := MatchRecorder.new()
	recorder.name = "MatchRecorder"
	recorder.arena = to_arena
	to_arena.add_child.call_deferred(recorder)


## The name a world's logs share: one stamp for a match, and a number for each world. The match log
## and the performance log (`PerfRecorder`) both
## take it from here, so a reader can line them up. It is claimed once for each world and kept on
## the world, so whichever recorder asks first
## gives the same name to both.
static func stem_for(world: Node) -> String:
	if world.has_meta("log_stem"):
		return String(world.get_meta("log_stem"))
	var stem := ""
	if world is World:
		# (the match itself forgets the stamp as it begins, see MatchState.begin: what the person has
		# done in it is not yet counted when a world's recorders ask)
		var state := (world as World).state
		if state.record_stamp == "":
			state.record_stamp = JsonLog.stamp()
		state.record_world += 1
		stem = "%s_w%d" % [state.record_stamp, state.record_world]
	else:
		# a room is no world of a match, though the match host's state goes through it too
		stem = "%s_w1" % JsonLog.stamp()
	world.set_meta("log_stem", stem)
	return stem


## The world's clock: seconds since the world began, as the records' `t` count it. A performance log
## reads it so the two merge by time.
func clock() -> float:
	return _clock


## True while this recorder is writing its match log (its clock then counts the `t` of the records).
func writing() -> bool:
	return _recording()


func _ready() -> void:
	JsonLog.pack_leftovers(folder)
	var stem := stem_for(arena)
	_log = JsonLog.create("%s/%s_%s" % [folder, "net" if Net.online() else "match", stem])
	if _log == null:
		return
	_path = _log.path
	(arena as Arena).recorder = self
	_write("head",
		{"seed": arena.state.seed_base, "stage": arena.state.stage, "world": String(arena.name),
		"biome": str(arena.get("grade_biome"))})
	# the pages may have been laid before this recorder came to be (it is added at the end of
	# the arena's start): their copies are written now, so the record is never lost
	if arena is World and (arena as World).pages_laid:
		var laid := arena as World
		_write("copies", {"laid": laid.copies_laid, "made": laid.copies_made})
	_terrain()
	JsonLog.keep_under(folder, "match_", BUDGET)


func _exit_tree() -> void:
	_close()
	if (arena as Arena).recorder == self:
		(arena as Arena).recorder = null


## The person is out of the match, or has won: the world's file is closed now (in a network match it
## goes to the machine that keeps the game).
static func finish(world: Arena) -> void:
	if world.recorder != null:
		world.recorder._close()


## Ends the log, which is then packed. In a network match the packed file is given to Net, which
## sends it and deletes it once the other machine has it.
func _close() -> void:
	if not _recording():
		return
	# the match may end the file before a fall's own signal is heard
	for w: Wizard in get_tree().get_nodes_in_group("wizards") if is_inside_tree() else []:
		if is_instance_valid(w) and w.dead:
			_write_fall(w)
	_write("end")
	_log.close(send_packed if _path.begins_with("%s/net_" % folder) else Callable())


## Gives a packed log to Net, which deletes the file once it is kept. One that reads back empty is
## not sent: its file stays.
static func send_packed(packed: String) -> void:
	if not is_instance_valid(Net):
		return  # (the game is closing, and the log stays on this machine)
	var bytes := FileAccess.get_file_as_bytes(packed)
	if bytes.is_empty():
		push_warning("the play log %s could not be read: it is not sent" % packed)
		return
	Net.send_play_log(packed.get_file(), bytes, packed)


## The recorder of the world a node stands in, or nothing.
static func _of(node: Node) -> MatchRecorder:
	var world := Arena.of(node)
	return world.recorder if world != null else null


## Writes a record from anywhere in the game, when a world is being recorded. Costs next to nothing
## when none is.
static func event(from: Node, type: String, fields := {}) -> void:
	var world := Arena.of(from)
	if world != null and world.recorder != null:
		world.recorder._write(type, fields)


## What an AI wizard chose to cast and what each spell scored (called from `HandOptions.choose`).
static func decision(wizard: Wizard, choice: String, scores: Dictionary, gap: float,
	sees: bool) -> void:
	var recorder := _of(wizard)
	if recorder == null or not recorder._recording():
		return
	var above := {}
	for spell_name: String in scores.keys():
		if float(scores[spell_name]) > 0.0:
			above[spell_name] = snappedf(float(scores[spell_name]), 0.01)
	recorder._write("decision",
		{"id": wizard.get_instance_id(), "choice": choice if choice != "" else null, "gap": int(gap),
		"sees": sees, "scores": above})


## A wizard took a blow, or a breath run out took a part of them (called from `MatchStats.took` and
## `Lungs.tell_loss`): who struck it, with what, and how much.
static func blow(victim: Node, striker: Wizard, with_class: String, amount: float) -> void:
	if not victim is Wizard:
		return
	var v := victim as Wizard
	BlowNews.send(v, striker, with_class, amount)
	var recorder := _of(v)
	if recorder != null and recorder._recording():
		recorder._write_hit(v, striker, with_class, amount, v.max_stamina)


## The dedicated server's word of a blow this person's wizard took or struck (see `BlowNews`). No
## `victim` is one they were not being shown. `left` is the victim's most stamina, or null where
## that is not theirs to know.
static func heard(from: Node, victim: Wizard, striker: Wizard, with_class: String, amount: float,
	left: Variant) -> void:
	var recorder := _of(from)
	if recorder != null and recorder._recording():
		recorder._write_hit(victim, striker, with_class, amount, left)


func _write_hit(victim: Wizard, striker: Wizard, with_class: String, amount: float,
	left: Variant) -> void:
	var known := is_instance_valid(victim)
	if with_class == "" and known:
		with_class = _nearest_cause(victim)
	_write("hit",
		{"victim": victim.get_instance_id() if known else null,
		"by": striker.get_instance_id() if is_instance_valid(striker) else null,
		"with": with_class if with_class != "" else null,
		"amount": int(amount), "max_stamina": int(left) if left != null else null,
		"x": int(victim.global_position.x) if known else null,
		"y": int(victim.global_position.y) if known else null})


## What most likely did a blow that nobody struck (a hazard, the ground): the nearest dangerous
## thing to the victim, or what the victim stands in.
func _nearest_cause(v: Wizard) -> String:
	var best := ""
	var best_gap := 170.0
	for wall: ClosingWalls in get_tree().get_nodes_in_group("danger").filter(func(n: Node) -> bool:
		return n is ClosingWalls):
		if v.global_position.x < wall.safe_left() or v.global_position.x > wall.safe_right():
			return "walls"
	for group in ["danger", "fires", "mobs", "projectiles", "clouds", "rocks", "lasting"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and is_instance_valid(node) and node != v:
				var gap: float = (node as Node2D).global_position.distance_to(v.global_position + Vector2(0,
					-30))
				if gap < best_gap:
					best_gap = gap
					best = _class_of(node)
	if best != "":
		return "near:" + best
	return "open_ground" if WizardNet.stands(v) else "open_air"


func _process(delta: float) -> void:
	if not _recording():
		return
	_clock += delta
	_flush_in -= delta
	if _flush_in <= 0.0:
		_flush_in = 2.0
		_log.flush()
	_hook_new_wizards()
	_hand_in -= delta
	if _hand_in <= 0.0:
		_hand_in = HAND_GAP
		_hands()
	_wizard_in -= delta
	_shot_in -= delta
	_object_in -= delta
	_snap_in -= delta
	if _wizard_in <= 0.0:
		_wizard_in = WIZARD_GAP
		_wizards()
	if _shot_in <= 0.0:
		_shot_in = SHOT_GAP
		_shots()
	if _object_in <= 0.0:
		_object_in = OBJECT_GAP
		_objects()
	if _snap_in <= 0.0:
		_snap_in = SNAP_GAP
		_snap()
	_news()


## The person at this machine, if there is one: where the hand is and what it presses.
func _person() -> Wizard:
	var w := get_tree().get_first_node_in_group("player") as Wizard
	# (under the dedicated server the person's own wizard is driven from the server, so the engine
	# calls it a likeness: it is still the person's)
	var theirs := is_instance_valid(w) and w.brain == null and (
		not w.is_likeness() or WizardNet.is_mine(w))
	return w if theirs else null


func _hands() -> void:
	var w := _person()
	if w == null:
		return
	var mouse := w.get_global_mouse_position()
	_write("mouse", {"x": int(mouse.x), "y": int(mouse.y)})
	var view := w.get_node_or_null("Camera2D") as Camera2D
	var middle := view.get_screen_center_position() if view != null else w.global_position
	_write("person",
		{"x": int(w.global_position.x), "y": int(w.global_position.y), "vx": int(w.velocity.x),
		"vy": int(w.velocity.y), "floor": w.is_on_floor(),
		"stamina": int(w.stamina), "max_stamina": int(w.max_stamina),
			"drawing": w.pen.active() or w.casting, "anim": String(w.shown_anim),
		"view_x": int(middle.x), "view_y": int(middle.y),
			"zoom": snappedf(view.zoom.x if view != null else 1.0, 0.01)})
	var buttons := ((1 if Input.is_action_pressed("school_left") else 0) | (2
			if Input.is_action_pressed("school_right") else 0) | (4
			if Input.is_action_pressed("school_middle") else 0))
	_write("controls",
		{"move": roundi(Input.get_axis("move_left", "move_right")),
		"jump": Input.is_action_pressed("jump"), "buttons": buttons})
	var box = arena.get("ritual")
	if box != null and box.typed() != _typed:
		_typed = box.typed()
		_write("typed", {"text": _typed})


func _input(event: InputEvent) -> void:
	if not _recording() or _person() == null:
		return
	if event is InputEventKey and not event.echo:
		_write("key", {"key": OS.get_keycode_string(event.physical_keycode), "down": event.pressed})
	elif event is InputEventMouseButton:
		var at := _person().get_global_mouse_position()
		_write("click",
			{"button": event.button_index, "down": event.pressed, "x": int(at.x), "y": int(at.y)})


func _hook_new_wizards() -> void:
	var person := _person()
	# a person's strokes go through the arena's own caster, not the wizard's
	if person != null and not _person_hooked:
		_person_hooked = true
		var pid := person.get_instance_id()
		var hand = arena.get("caster")
		if hand is Caster:
			hand.cast_resolved.connect(func(spell: String, targeting: String, origin: Vector2, aim: float,
				_info: Dictionary) -> void:
				_write_cast(pid, spell, targeting, origin, aim, person))
			hand.misfired.connect(func() -> void: _write("misfire", {"id": pid}))
			hand.stroke_read.connect(func(mask: int, points: PackedVector2Array, gesture: String,
				score: float) -> void:
				var drawn := []
				for p in points:
					drawn.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
				_write("stroke",
					{"id": pid, "buttons": mask, "gesture": gesture if gesture != "" else null,
					"score": snappedf(score, 0.001), "points": drawn}))
		var chants = arena.get("rituals")
		if chants != null:
			chants.spoken.connect(func(speaker: Wizard, ritual_id: String, accuracy: float,
				unfinished: bool) -> void:
				if speaker == person:
					_write("chant",
						{"id": pid, "ritual": ritual_id, "accuracy": snappedf(accuracy, 0.01),
						"unfinished": unfinished}))
	for w: Wizard in get_tree().get_nodes_in_group("wizards"):
		if not is_instance_valid(w) or _hooked.has(w.get_instance_id()):
			continue
		# (the person's own hooks are above; the wizard's caster is not theirs to use: one made on it
		# is read before the arena's, and its trail is never drawn)
		if w == person or WizardNet.is_mine(w):
			_hooked[w.get_instance_id()] = true
			w.died.connect(func() -> void: _write_fall(w))
			continue
		_hooked[w.get_instance_id()] = true
		var id := w.get_instance_id()
		WizardHand.ensure_caster(w).cast_resolved.connect(func(spell: String, targeting: String,
			origin: Vector2,
			aim: float, _info: Dictionary) -> void:
			_write_cast(id, spell, targeting, origin, aim, w))
		WizardHand.ensure_caster(w).misfired.connect(func() -> void: _write("misfire", {"id": id}))
		w.died.connect(func() -> void: _write_fall(w))


func _write_cast(id: int, spell: String, targeting: String, origin: Vector2, aim: float,
	w: Variant) -> void:
	_write("cast",
		{"id": id, "spell": spell, "targeting": targeting, "x": int(origin.x), "y": int(origin.y),
		"aim": snappedf(aim, 0.01),
		"stamina": int(w.stamina) if is_instance_valid(w) else 0})


## The ground's outline, so that a replay can draw it: every 32 px tile of the world that is solid
## at its middle, written as runs along each row.
func _terrain() -> void:
	var ground = arena.call("ground") if arena.has_method("ground") else null
	if not ground is Terrain or (arena as Arena).gen.world_size.x <= 0:
		return
	var width := (arena as Arena).gen.world_size.x
	var height := (arena as Arena).gen.world_size.y
	_write("terrain", {"width": width, "height": height})
	for y in height:
		var runs := []
		var start := -1
		for x in width + 1:
			var solid: bool = x < width and ground.solid_at(Vector2((x + 0.5) * ArenaGen.TILE,
				(y + 0.5) * ArenaGen.TILE))
			if solid and start < 0:
				start = x
			elif not solid and start >= 0:
				runs.append([start, x - 1])
				start = -1
		if not runs.is_empty():
			_write("terrain_row", {"y": y, "runs": runs})


func _write_fall(w: Wizard) -> void:
	if not is_instance_valid(w) or _fallen.has(w.get_instance_id()):
		return
	_fallen[w.get_instance_id()] = true
	_write("fall",
		{"id": w.get_instance_id(), "x": int(w.global_position.x), "y": int(w.global_position.y)})


func _flags(w: Wizard) -> String:
	var out := ""
	if w.is_wet(): out += "W"
	if w.is_burning(): out += "B"
	if w.is_oiled(): out += "O"
	if w.is_frozen(): out += "F"
	if WizardStatus.is_slowed(w): out += "S"
	if w.asleep or w.fainted: out += "Z"
	if w.daze_time > 0.0: out += "D"
	if w.haste_time > 0.0: out += "H"
	if w.veil > 0: out += "V"
	if WizardStatus.is_muted(w): out += "M"
	if w.flying: out += "L"
	var states: Dictionary = w.bubbles.states()
	for mark: Array in [["tangled", "T"], ["mired", "Q"], ["bleeding", "I"], ["hexed", "X"],
			["fleeing", "N"]]:
		if states.has(mark[0]):
			out += mark[1]
	if w.pen.active() or w.casting: out += "P"  # drawing a spell
	if w.brain != null and w.brain.chant.typing != "": out += "C"  # typing a chant
	if w.brain != null and w.brain.settle > 0.0: out += "E"  # standing while a way over water grows
	if w.brain != null and w.brain.recharging: out += "G"  # holding its spells to get its stamina back
	return out if out != "" else "-"


func _wizards() -> void:
	for w: Wizard in get_tree().get_nodes_in_group("wizards"):
		if not is_instance_valid(w):
			continue
		var id := w.get_instance_id()
		var brain := w.brain
		# (a likeness has no brain, so whether a person plays it is asked of the wizard: on a machine
		# that joined a game no other wizard has one)
		var kind := "person" if brain == null and w.human else "brain"
		var fields := {"id": id, "name": String(w.name), "kind": kind,
			"level": brain.level if brain != null else 0,
			"x": int(w.global_position.x), "y": int(w.global_position.y), "vx": int(w.velocity.x),
				"vy": int(w.velocity.y), "facing": int(w.facing), "floor": WizardNet.stands(w),
			"stamina": int(w.stamina), "max_stamina": int(w.max_stamina), "flags": _flags(w),
				"anim": String(w.shown_anim), "goal": null, "target": null, "cooldown": 0.0}
		if brain != null:
			fields["goal"] = brain.goal if brain.goal != "" else "none"
			fields["target"] = (brain.opponent.get_instance_id() if is_instance_valid(brain.opponent)
				else null)
			fields["cooldown"] = snappedf(brain.cast_cooldown, 0.1)
			fields["strength"] = snappedf(brain.strength, 0.01)
			fields["caution"] = snappedf(brain.caution(), 0.01)
			fields["recharging"] = brain.recharging
		_write("wizard", fields)
		var states := _states_of(w)
		# (the seconds left are not rewritten as they fall)
		if _states.get(id, {}).keys() != states.keys():
			_states[id] = states
			_write("states", {"id": id, "states": states})
		var book := _book_of(w)
		var levels := _levels_of(w, book)
		# (a copy of a page already held changes the levels, not the names, so both are compared)
		var familiar: String = w.ledger.familiar  # the school of the familiar bonded ("" for none)
		if _books.get(id, {}) != {"pages": book, "levels": levels, "familiar": familiar}:
			_books[id] = {"pages": book, "levels": levels, "familiar": familiar}
			_write("book", {"id": id, "pages": book, "levels": levels, "familiar": familiar})


## The states a wizard is in, as the status bubbles know them: {"hexed": 6.2, "wet": -1.0} (-1 is a
## state with no clock).
func _states_of(w: Wizard) -> Dictionary:
	var out := {}
	if w.bubbles == null:
		return out
	var states: Dictionary = w.bubbles.states()
	var names := states.keys()
	names.sort()
	for state: String in names:
		out[state] = snappedf(float(states[state]), 0.1)
	return out


func _book_of(w: Wizard) -> Array:
	var names := w.ledger.pages.keys()
	names.sort()
	return names


## How many copies of each page in the book are held: {page: copies}, for the pages of `_book_of`.
func _levels_of(w: Wizard, names: Array) -> Dictionary:
	var out := {}
	for name: String in names:
		out[name] = w.ledger.copies(name)
	return out


func _shots() -> void:
	for group in SHOT_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and is_instance_valid(node):
				_write("object", _seen_as(node))


func _objects() -> void:
	for group in OBJECT_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and is_instance_valid(node) and not node.is_in_group("shots"):
				var fields := _seen_as(node)
				if node is Mob:
					fields["hp"] = int((node as Mob).hp)
				_write("object", fields)


func _snap() -> void:
	var seen := {}
	for group in ["lasting", "pages", "fires"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and is_instance_valid(node) and not seen.has(node.get_instance_id()):
				seen[node.get_instance_id()] = true
				_write("snapshot", _seen_as(node))


## Things that appear and go: written as they happen.
func _news() -> void:
	var now := {}
	for group in SHOT_GROUPS + OBJECT_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and is_instance_valid(node):
				var id := node.get_instance_id()
				now[id] = node
				if not _known.has(id):
					_known[id] = _seen_as(node)
					var fields: Dictionary = _known[id].duplicate()
					fields["shot"] = node.is_in_group("shots") or node.is_in_group("projectiles")
					_write("new", fields)
	for id in _known.keys():
		if not now.has(id):
			_write("gone", _known[id])
			_known.erase(id)
		elif is_instance_valid(now[id]):
			var at: Vector2 = (now[id] as Node2D).global_position
			_known[id]["x"] = int(at.x)
			_known[id]["y"] = int(at.y)


func _seen_as(node: Node2D) -> Dictionary:
	var owner_wizard := MatchStats.owner_of(node)
	return {"id": node.get_instance_id(), "class": _class_of(node),
		"owner": owner_wizard.get_instance_id() if owner_wizard != null else null,
		"x": int(node.global_position.x), "y": int(node.global_position.y)}


func _class_of(node: Node) -> String:
	var script: Script = node.get_script()
	if script != null and script.get_global_name() != &"":
		return String(script.get_global_name())
	return node.get_class()


func _recording() -> bool:
	return _log != null and _log.is_open()


func _write(type: String, fields := {}) -> void:
	if type in RECENT_KINDS:
		counts[type] = int(counts.get(type, 0)) + 1
		recent.append({"type": type, "t": snappedf(_clock, 0.01)})
		if recent.size() > RECENT_KEEP:
			recent.pop_front()
	if _log != null:
		_log.write(_clock, type, fields)
