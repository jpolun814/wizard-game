extends Node
## What the dedicated server tells a person of the wizards around them (Interest, Stage 4 of docs/handoff/29_authoritative_server.md). Three copies of the game:
## the server (`netserver`), and two people in the waiting room, `join mover` and `join watcher`. The mover walks (the control: the watcher is sent it), draws a
## Sneak (the rule that hides a wizard from sight) and walks on while faded, then casts again, which ends Sneak, and walks.
## The watcher reads what its machine was sent of the mover, and not what it draws: while the mover is faded the watcher's copy of it must not change at all
## (not its place, not any other replicated field), the mover must be left out of the snapshots' bodies, and once Sneak is over the copy must come back and
## follow the mover again. The mover says that the server's wizard really did move while it was faded, so a watcher who saw nothing change saw it for the
## right reason. Run as three copies (tools/run_checks.py).

const WAIT_SECONDS := 90.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const STROKE_POINTS_PER_TICK := 40
const WALK_TICKS := 120
const WATCH_FRAMES := 150
const MOVED_PX := 30.0
const CHANT_FRAMES := 1800  # how long the mover stays about for the watcher's chants

var _failures := 0


func _ready() -> void:
	await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var role := "watcher" if "watcher" in OS.get_cmdline_user_args() else "mover"
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end(role, "FAILED never reached the waiting room")
		return
	var wizard := lab.get("player") as Wizard
	var unsettled := await CheckWait.still(get_tree(), wizard)
	if unsettled != "":
		_end(role, "FAILED %s" % unsettled)
		return
	if role == "mover":
		await _mover(lab as Arena, wizard)
	else:
		await _watcher(lab as Arena, wizard)


## The other person's wizard as this machine holds it: a wizard the server tells of that is neither this machine's own nor the server's (peer 1, a
## seat its brain plays, which stands hidden in the room).
func _the_other(arena: Arena, own: Wizard) -> Wizard:
	for wizard: Wizard in arena.get_tree().get_nodes_in_group("wizards"):
		if wizard != own and Interest.shared(wizard) and wizard.peer > 1 and not WizardNet.is_mine(wizard):
			return wizard
	return null


func _mover(arena: Arena, wizard: Wizard) -> void:
	# (the watcher is in the room once its wizard is here)
	var other: Variant = await _wait_for(func() -> Variant: return _the_other(arena, wizard))
	if other == null:
		_end("mover", "FAILED the other person never came into the room")
		return
	await _play(wizard, _walking(1.0, WALK_TICKS))  # the control: seen to walk
	await _play(wizard, _walking(0.0, 30))
	var sneak: Spell = SpellData.spells["Sneak"]
	await _play(wizard, _stroke_of(wizard, sneak))
	var faded: Variant = await _wait_for(func() -> Variant: return true if WizardStatus.is_faded(wizard) else null)
	_verdict(faded != null, "the Sneak was cast and the wizard is faded")
	await _wait_frames(30)
	var from := Net.own_position
	await _play(wizard, _walking(-1.0, WALK_TICKS))
	await _wait_frames(20)
	var moved := Net.own_position.distance_to(from)
	print("interest check: the server's wizard walked %.0f px while faded" % moved)
	_verdict(moved > MOVED_PX, "the faded wizard really did move on the server (%.0f px)" % moved)
	# a spell ends Sneak: the watcher must be sent it again
	var attack := _attack_of(wizard)
	await _play(wizard, _stroke_of(wizard, attack))
	var shown: Variant = await _wait_for(func() -> Variant: return true if not WizardStatus.is_faded(wizard) else null)
	_verdict(shown != null, "a spell ended the Sneak")
	await _wait_frames(60)
	await _play(wizard, _walking(1.0, WALK_TICKS))
	await _wait_frames(CHANT_FRAMES)  # (the watcher goes on to say its chants, with the mover in sight)
	_end("mover", "PASSED" if _failures == 0 else "FAILED (%d)" % _failures)


func _watcher(arena: Arena, wizard: Wizard) -> void:
	var other: Wizard = await _wait_for(func() -> Variant: return _the_other(arena, wizard))
	if other == null:
		_end("watcher", "FAILED the other person never came into the room")
		return
	# the control: while the mover is not faded, its copy here follows it
	var first := other.net_position
	var followed: Variant = await _wait_for(func() -> Variant:
		return true if other.net_position.distance_to(first) > MOVED_PX and not other.out_of_sight else null)
	_verdict(followed != null, "a wizard in plain sight is followed here")
	# Sneak: the server stops telling this machine of the mover
	var hidden: Variant = await _wait_for(func() -> Variant: return true if other.out_of_sight else null)
	_verdict(hidden != null, "once the mover is faded this machine is told it is not to be shown")
	# (the snapshots held from before still name it: they are all gone once as many have come as are kept)
	await _wait_frames(NetSnapshot.KEEP * NetSnapshot.SEND_EVERY + 6)
	var frozen := other.net_position
	var shown_at_start := other.visible
	var changed := false
	var in_bodies := false
	for frame in WATCH_FRAMES:
		await get_tree().process_frame
		if not other.out_of_sight:
			break  # (the mover's spell ended the Sneak: it is told of again, which is the next check)
		if other.net_position != frozen:
			changed = true
		if Net.snaps.at_delay().has(other.peer):
			in_bodies = true
	_verdict(not shown_at_start, "the faded wizard is not drawn here")
	_verdict(not changed, "nothing of the faded wizard reaches this machine while it walks about (its place stayed %s)" % str(frozen))
	_verdict(not in_bodies, "and the snapshots leave it out of their bodies")
	# the spell that ends Sneak: it comes back and is followed again
	var back: Variant = await _wait_for(func() -> Variant: return true if not other.out_of_sight else null)
	_verdict(back != null, "once Sneak is over this machine is told of the wizard again")
	var follows: Variant = await _wait_for(func() -> Variant: return true if other.net_position.distance_to(frozen) > MOVED_PX else null)
	_verdict(follows != null and other.visible, "and it is drawn and follows the mover again")
	# (what changes only now and then is sent once the machine is told of it again: the wizard is no longer faded here, and stays drawn)
	var drawn_all_along := true
	for frame in 30:
		await get_tree().process_frame
		if not other.visible or other.marks & Wizard.FADED != 0:
			drawn_all_along = false
	_verdict(drawn_all_along, "and it is not faded here, and stays drawn")
	await _reveals(arena, wizard, other)


## The chants that show a rival to the person: said as typed keys, the server keeps them and tells this machine to show them; then the Scrying Eye's wizard is the
## server's pick, and Insight's answer (a rival's stamina) is the server's, asked of it by this machine.
func _reveals(arena: Arena, wizard: Wizard, other: Wizard) -> void:
	_verdict(not arena.revealed["insight"], "control: Insight is not shown before the chant")
	await _play(wizard, _chant(RitualInput.RITUALS["insight"]["text"]))
	var insight_on: Variant = await _wait_for(func() -> Variant: return true if arena.revealed["insight"] else null)
	_verdict(insight_on != null, "the Chant of Insight said as typed keys is kept by the server and shown here")
	await _play(wizard, _chant(RitualInput.RITUALS["scrying_eye"]["text"]))
	var eye_on: Variant = await _wait_for(func() -> Variant: return true if arena.revealed["scrying_eye"] else null)
	_verdict(eye_on != null, "and so is the Chant of the Scrying Eye")
	var target: Variant = await _wait_for(func() -> Variant: return arena.reveal.eye_target if arena.reveal.eye_target != "" else null)
	_verdict(target != null and target != String(wizard.name), "the server says whom the eye is on (%s)" % str(target))
	var name := String(other.name)
	var asked_at := other.center()
	arena.reveal.ask_insight.rpc_id(1, name, asked_at)
	var facts: Variant = await _wait_for(func() -> Variant:
		var got: Dictionary = arena.insight.facts_of(name)
		return got if not got.is_empty() else null)
	_verdict(facts != null and float(facts["max"]) > 0.0, "Insight's answer for a rival comes from the server (%s)" % str(facts))
	_verdict(other.max_stamina != float(facts["max"]) if facts != null else false, "and the machine's own copy of the rival is not where it came from (its stamina is not synced)")
	_end("watcher", "PASSED" if _failures == 0 else "FAILED (%d)" % _failures)


## The records of a chant: Enter opens the box, the words go in, Enter says them.
func _chant(words: String) -> Array[InputRecord]:
	var opened := InputRecord.new()
	opened.enter = true
	opened.typed = words
	var said := InputRecord.new()
	said.enter = true
	return [opened, said, InputRecord.new()]


## The attack this wizard was dealt, or Ignite.
func _attack_of(wizard: Wizard) -> Spell:
	for name: String in Pages.RANGED:
		if wizard.ledger.knows_spell(name):
			return SpellData.spells[name]
	return SpellData.spells["Ignite"]


## The records of a stroke of this spell over the wizard, the buttons held and the cursor's way, then the buttons let go.
func _stroke_of(wizard: Wizard, spell: Spell) -> Array[InputRecord]:
	var self_drawn: bool = String(spell.drawn.get("at", "")) == "self"
	var spot := wizard.center() + (Vector2.ZERO if self_drawn else Vector2(150.0 * wizard.facing, -20.0))
	var points := BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), spot, float(spell.drawn.get("size", 1.0)))
	var out: Array[InputRecord] = []
	for start in range(0, points.size(), STROKE_POINTS_PER_TICK):
		var rec := InputRecord.new()
		rec.buttons = spell.buttons
		rec.cursor = points.slice(start, start + STROKE_POINTS_PER_TICK)
		out.append(rec)
	out.append(InputRecord.new())
	return out


func _walking(direction: float, ticks: int) -> Array[InputRecord]:
	var out: Array[InputRecord] = []
	for tick in ticks:
		var rec := InputRecord.new()
		rec.walk = direction
		out.append(rec)
	return out


func _play(wizard: Wizard, records: Array[InputRecord]) -> void:
	wizard.tape_in = records
	wizard.tape_at = 0
	while wizard.tape_at < records.size():
		await get_tree().physics_frame


func _wait_frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame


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


func _end(role: String, what: String) -> void:
	print("interest check %s: %s" % [role, what])
	get_tree().quit(0 if what == "PASSED" else 1)
