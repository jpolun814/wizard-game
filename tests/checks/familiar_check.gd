extends Node
## A person's Tab over a familiar's bottle, in the waiting room, goes through the dedicated server: the Tab is
## a recorded read on the input tape (NetInput.read), the server's tick takes it, and the bond is decided there
## and sent back to every machine (Arena.bond, _bonded). This machine joins, stands over a bottle, plays one Tab
## from the tape, and waits for its own ledger to show the familiar. Run as two copies: `netserver` and `join`
## (tools/run_checks.py). A wait is by condition with a cap, never a fixed time.

const WAIT_SECONDS := 80.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const AFTER_TICKS := 120  # ticks after the bond, for a second bond to arrive
# The late-joiner pair (tools/run_checks.py, familiar_check:late): the bonder writes its bond into the run's shared
# folder (WIZARD_SHARED, set by tools/steady.py), and the late copy joins only after it has seen that file written
# after it launched (an older file is from an earlier run). Each copy's own save folder is its own, so it cannot be used.
const BOND_FLAG := "familiar_bonded.txt"
const LATE_DONE := "familiar_late_done.txt"
# the shelf's open side: the last floor column past its right end. The overhang for icicles covers the left end, so a
# column cast there hits stone; the room's right wall is at column 36 (not widened online), so 36 is outside it.
const LIFT_FRAMES := 240  # frames the rise is watched for, after the cast
const LIFT_ABOVE := 48.0  # how far above the bottle the wizard must be to have cleared the shelf
const REBUILT := "FAILED the waiting room was rebuilt during the walk: the wizard's node was freed"
const LAND_FRAMES := 240  # frames the fall onto the shelf is watched for


func _shared(name: String) -> String:
	return OS.get_environment("WIZARD_SHARED").path_join(name)
const STROKE_POINTS_PER_TICK := 40  # a tick's cursor samples, as cast_check sends them
const WALK_TICKS := 900  # a cap on the walk: a walk that does not arrive fails, it is not waited out


func _ready() -> void:
	await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var launched := Time.get_unix_time_from_system()
	var late := "late" in OS.get_cmdline_user_args()
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	if late:
		await _late_copy(host, launched)
		return
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED never reached the waiting room")
		return
	var wizard := lab.get("player") as Wizard
	var bottle: FamiliarBottle = null
	for node: Node in get_tree().get_nodes_in_group(&"bottles"):
		if node is FamiliarBottle and node.get_parent() == lab:
			bottle = node as FamiliarBottle
			break
	if bottle == null:
		_end("FAILED the waiting room has no familiar bottle to stand over")
		return
	var school := bottle.school  # kept: the node can be replaced when the room rebuilds
	var unsettled := await CheckWait.still(get_tree(), wizard)
	if unsettled != "":
		_end("FAILED %s" % unsettled)
		return
	if wizard.ledger.familiar != "":
		_end("FAILED the wizard already has a familiar before the Tab: '%s'" % wizard.ledger.familiar)
		return
	# walk to the bottle on the tape, as a person does: the server decides the bond from its own copy of the
	# wizard, so a position set here would not be the one it sees. The bottles stand on the shelf's slab above
	# the floor (issue #31), under which a wizard cannot stand: so the wizard walks to the shelf's side, casts
	# Updraft there, rises above the slab, walks across it and drops onto it, over the bottle.
	if not is_instance_valid(wizard):
		_end(REBUILT)
		return
	var side_x := (_platform_end(lab) + 2.5) * float(ArenaGen.TILE)  # the middle of the first clear column past its right end
	if not await _walk_to(side_x, wizard):
		_end("FAILED the wizard did not walk to the open side of the %s bottle's shelf: it is at %.0f, the side at %.0f"
			% [school, wizard.global_position.x, side_x])
		return
	if not is_instance_valid(wizard):
		_end(REBUILT)
		return
	var before_lift := wizard.global_position
	if not await _lift_above(wizard):
		if not is_instance_valid(wizard):
			_end(REBUILT + " (it stood at %.0f, %.0f before the cast)" % [before_lift.x, before_lift.y])
			return
		_end("FAILED the wizard did not rise above the %s bottle's shelf: it is at y=%.0f, the shelf at y=%.0f, cast=%s knows=%s columns=%s"
			% ([school, wizard.global_position.y, _lab_bottle().global_position.y, str(wizard.ledger.has_cast("Updraft")), str(wizard.ledger.knows_spell("Updraft"))] + _columns_note(wizard)))
		return
	if not is_instance_valid(wizard):
		_end(REBUILT)
		return
	if not await _walk_to(_lab_bottle().global_position.x, wizard):
		_end("FAILED the wizard did not walk across the shelf to the %s bottle: it is at %.0f, the bottle at %.0f"
			% [school, wizard.global_position.x, _lab_bottle().global_position.x])
		return
	for frame in LAND_FRAMES:
		if _under_school(wizard) == school:
			break
		await get_tree().physics_frame
	if _under_school(wizard) != school:
		_end("FAILED the wizard did not land over the %s bottle: it is at (%.0f, %.0f), the bottle at (%.0f, %.0f)"
			% [school, wizard.global_position.x, wizard.global_position.y,
			_lab_bottle().global_position.x, _lab_bottle().global_position.y])
		return
	var tab := InputRecord.new()
	tab.read = true
	await _play(wizard, [tab, InputRecord.new()])
	var bonded: Variant = await _wait_for(func() -> Variant:
		return true if wizard.ledger.familiar != "" else null)
	if bonded == null:
		_end("FAILED the Tab over a %s bottle did not bond the wizard within %d seconds: the familiar is '%s'"
			% [school, int(WAIT_SECONDS), wizard.ledger.familiar])
		return
	# one Tab is one bond. A second bond can land after the first (the client's own read and the server's tick
	# both reach the bottle), and an endless lab bottle would hide it, so count what arrived, after a fixed wait.
	for tick in AFTER_TICKS:
		await get_tree().physics_frame
	var bonds := (lab.get("_bonds_done") as Array).size()
	if wizard.ledger.familiar != school:
		_end("FAILED bonded to '%s', the bottle is '%s'" % [wizard.ledger.familiar, school])
		return
	if bonds != 1:
		_end("FAILED one Tab bonded %d times on this client (expected 1)" % bonds)
		return
	# the bond, for the late copy to join after; this copy stays until that copy has seen it (or its cap runs out)
	if "with_late" in OS.get_cmdline_user_args():
		_write(_shared(BOND_FLAG), "%s %f" % [school, Time.get_unix_time_from_system()])
		var heard: Variant = await _wait_file(_shared(LATE_DONE), launched)
		if heard == null:
			_end("FAILED the late copy never reported that it saw the bond")
			return
	_end("PASSED bonds=%d" % bonds)


## The copy that joins after the bond: it waits for the bonder's file, joins, and must find the bonder's
## wizard already holding the familiar (the server's replay to a new machine, Arena._bonds_gone).
func _late_copy(host: MatchHost, launched: float) -> void:
	var said: Variant = await _wait_file(_shared(BOND_FLAG), launched)
	if said == null:
		_end("FAILED the bonder never wrote its bond")
		return
	var school := String(said).split(" ")[0]
	Net.join("127.0.0.1")
	var lab: Node = await _wait_for(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED the late copy never reached the waiting room")
		return
	var seen: Variant = await _wait_for(func() -> Variant:
		for w: Node in get_tree().get_nodes_in_group(&"wizards"):
			if w is Wizard and w != lab.get("player") and (w as Wizard).ledger.familiar == school:
				return true
		return null)
	_write(_shared(LATE_DONE), "saw %s %f" % [school, Time.get_unix_time_from_system()])
	if seen == null:
		_end("FAILED the late joiner does not see the bonder's familiar (%s): the replay did not reach it" % school)
		return
	_end("PASSED late joiner sees %s" % school)


## Waits for a file written after `since` (an older one is from an earlier run). Returns its first word, or null at the cap.
func _wait_file(path: String, since: float) -> Variant:
	var found: Variant = await _wait_for(func() -> Variant:
		if not FileAccess.file_exists(path):
			return null
		var parts := FileAccess.get_file_as_string(path).split(" ")
		if parts.size() < 2 or float(parts[parts.size() - 1]) < since:
			return null
		return parts[0])
	return found


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)


## Plays the records as the wizard's own keys, one a tick, and waits for them to be taken.
## The last column the mirror's platform stands on, read from the room (the overhang and the platform are one
## stone roof, and the room's layout moves them, so no number is kept here).
func _platform_end(lab: Node) -> int:
	var cells: Dictionary = lab.get("_cells")
	var last := -1000
	for key: Vector2i in cells.keys():
		if key.y == Lab.SHELF_ROW and cells[key] == ArenaGen.STONE and key.x < lab.gen.right_wall:
			last = maxi(last, key.x)  # (the room's right wall is stone on these rows too: not the platform)
	return last


## The waiting room's bottle that the walk is aiming at, looked up again each time: the node held from the start
## can be freed when the room is rebuilt, so it is never kept.
func _lab_bottle() -> FamiliarBottle:
	for node: Node in get_tree().get_nodes_in_group(&"bottles"):
		if node is FamiliarBottle and not node.is_queued_for_deletion() and node.get_parent() is Lab:
			return node as FamiliarBottle
	return null


## The school of the bottle the wizard stands over, or "" (under a bottle of any school).
func _under_school(wizard: Wizard) -> String:
	var under := FamiliarBottle.bottle_underfoot(get_tree(), wizard)
	return "" if under == null else under.school


## Walks the wizard to a point on the tape, with a jump when it is stuck. True when it gets there in WALK_TICKS.
func _walk_to(target_x: float, wizard: Wizard) -> bool:
	var still_for := 0  # ticks the wizard has not moved: a wall or a pit in the way, which a jump clears
	var last_x := wizard.global_position.x
	for tick in WALK_TICKS:
		var dx := target_x - wizard.global_position.x
		if absf(dx) < 24.0:
			return true
		var step := InputRecord.new()
		step.walk = signf(dx)
		still_for = still_for + 1 if absf(wizard.global_position.x - last_x) < 0.5 else 0
		last_x = wizard.global_position.x
		if still_for >= 20:
			step.jump = true
			still_for = 0
		await _play(wizard, [step])
	return false


## Casts Updraft where the wizard stands, as a person draws it. The wizard learns the page first (a wizard starts with
## no spells). True when it has risen above the bottle's shelf within LIFT_FRAMES frames.
func _lift_above(wizard: Wizard) -> bool:
	var updraft: Spell = SpellData.spells["Updraft"]
	wizard.ledger.learn("Updraft")
	await _play(wizard, _cast_records(wizard, updraft))
	for frame in LIFT_FRAMES:
		if not is_instance_valid(wizard) or _lab_bottle() == null:
			return false
		if wizard.global_position.y < _lab_bottle().global_position.y - LIFT_ABOVE:
			return true
		await get_tree().physics_frame
	return false


## Where the Updraft columns stand, for a failure message: how many, and the first one's place.
func _columns_note(wizard: Wizard) -> Array:
	var cols := get_tree().get_nodes_in_group(&"updrafts")
	var where := "none" if cols.is_empty() else str((cols[0] as Node2D).global_position)
	return [str(cols.size()) + " at " + where + " wizard at " + str(wizard.global_position)]


## One cast of a spell drawn above the wizard, as a person draws it: its picture, in the spell's school buttons, read by the server.
func _cast_records(wizard: Wizard, spell: Spell) -> Array[InputRecord]:
	# drawn at the feet: Updraft needs ground under its place (a stroke in the air places nothing)
	var spot := wizard.center() + Vector2(0.0, 30.0)
	var points := BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), spot, float(spell.drawn.get("size", 1.0)))
	var out: Array[InputRecord] = []
	for start in range(0, points.size(), STROKE_POINTS_PER_TICK):
		var rec := InputRecord.new()
		rec.buttons = spell.buttons
		rec.cursor = points.slice(start, start + STROKE_POINTS_PER_TICK)
		out.append(rec)
	out.append(InputRecord.new())  # the buttons let go: the stroke is read
	return out


func _play(wizard: Wizard, records: Array[InputRecord]) -> void:
	wizard.tape_in = records
	wizard.tape_at = 0
	while wizard.tape_at < records.size():
		await get_tree().physics_frame


func _wait_for(look: Callable) -> Variant:
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


func _end(what: String) -> void:
	print("familiar check: %s" % what)
	get_tree().quit(0 if what.begins_with("PASSED") else 1)
