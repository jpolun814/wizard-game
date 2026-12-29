class_name WizardHand
extends RefCounted

## What a wizard's hand does each physics tick: which record of keys or mouse it reads (a brain's
## or a
## person's), the stroke it draws, the chant box and the spell caster that reads its
## strokes. Each function takes the wizard it is about (`w`) first. These were Wizard's own methods.


## Ticks a brain's stroke is read behind its release (see Caster.read_lag).
const READ_LAG := 4


## A brain's wizard casts from strokes of its own, never from the mouse: the arena reads them as it
## does yours.
static func make_caster(w: Wizard) -> void:
	w.caster = Caster.new()
	w.caster.read_lag = READ_LAG if w.brain != null else 0
	w.caster.casts = SpellTargets.decides()  # (on a person's machine under the server it only draws)
	w.add_child(w.caster)
	w.caster.set_process(false)
	w.caster.ground_check = Callable(w.get_parent(), "_is_ground_at")
	w.caster.cast_resolved.connect(w.get_parent().casting.by.bind(w))
	# a stroke that means nothing costs what it costs a person
	w.caster.misfired.connect(w.get_parent().casting.misfire_by.bind(w))
	if Net.dedicated and w.brain == null:
		# what became of each stroke of a person's, for the server's log
		w.caster.stroke_read.connect(_log_stroke.bind(w))
		w.caster.stroke_short.connect(func(mask: int, points: PackedVector2Array) -> void:
			_log_stroke(mask, points, "too short", 0.0, w))


static func _log_stroke(mask: int, points: PackedVector2Array, gesture: String, score: float,
	w: Wizard) -> void:
	print("server: stroke of %s at tick %d: buttons %d, %d points from %s to %s, read %s %.2f" % [
		w.name, w.input_tick, mask, points.size(), points[0], points[points.size() - 1], gesture, score])


## The caster that reads a stroke into a spell: a brain's wizard has one always, and a person's is
## made when something other than their own hand
## has to cast for them (Fight or Flight).
static func ensure_caster(w: Wizard) -> Caster:
	if w.caster == null:
		make_caster(w)
	return w.caster


## The record of this tick, from wherever this wizard's hand is: a brain's (which it fills in as it
## thinks, after this), or a person's keys.
## Everything the body does with its controls this tick it reads from `pad`, which holds it.
static func take_input(w: Wizard) -> void:
	w.input_tick += 1
	if w.brain != null:
		# (a brain fills in the record it has, as it thinks; what is asked of it between ticks stays for
		# this one)
		w.pad.record.tick = w.input_tick
	else:
		w.pad.take(w.keys.record(w.input_tick))


## A person's wizard on the dedicated server: a whole tick for each of their records that is due
## (NetInput.Queue), none, one or several. Each does all a tick does, so a late stroke or chant is
## not lost. One there is no time left to walk (`InputRecord.late`) does all but the step, and what
## was pressed in it for the body is done in the next step (NetInput.Presses).
static func serve(w: Wizard, delta: float) -> void:
	ensure_caster(w)  # (their strokes are read here, and the arena's own caster is not theirs)
	var queue := NetInput.queue_in(Net.queues, w.peer)
	for rec: InputRecord in queue.take():
		# (a cast is told by the tick of the record that made it, which the person's machine matches
		# with the one it made ahead: not by the last of the lot, which after a stall is far on)
		queue.applied = rec.tick
		w.input_tick += 1
		_bound_to_view(w, rec)
		w.pad.take(rec)
		heed_clicks(w)
		use_chant_box(w)
		read_hand(w)
		if w.pad.reads():
			read_underfoot(w)
		if rec.late:
			queue.owed.keep(rec, w.bear.on or w.golem.on)
		else:
			queue.owed.pay(rec)
			WizardStep.tick(w, w.pad.record, delta)


## Small latency slack (px) added around the visible screen when bounding client cursor/tap points.
const VIEW_SLACK := 64.0


## Bounds client-supplied cursor and double-click points to the wizard's visible screen (plus a
## small latency slack), preventing off-screen casting or snuffing/crumbling across the map (#475).
static func _bound_to_view(w: Wizard, rec: InputRecord) -> void:
	if not Net.dedicated or not Net.interest.active or w.dead:
		return
	var arena := w.get_parent() as Arena
	if arena == null:
		return
	var view := Net.interest.screen_of(arena, w).grow(VIEW_SLACK)
	if arena is World and not (arena as World).scenery.sea_plan.is_empty():
		view.position.y += World.SEA_VIEW - Eyes.REST.y
	if not rec.cursor.is_empty():
		for i in rec.cursor.size():
			rec.cursor[i] = rec.cursor[i].clamp(view.position, view.end)
	if not rec.tapped.is_empty():
		var kept := PackedVector2Array()
		for point: Vector2 in rec.tapped:
			if view.has_point(point):
				kept.append(point)
		rec.tapped = kept


## What this tick's clicks ask for besides a stroke: to watch the next wizard, or to undo what a
## double click landed on (a flare goes out, and a Stone Wall comes down for one who knows the
## spell). The machine that decides what becomes of those does it (see ThingNet).
static func heed_clicks(w: Wizard) -> void:
	var rec := w.pad.record
	if rec.watch_next:
		w.watch_asked.emit()
	if rec.sacrifice != "" and not w.dead and (not Net.online() or Net.is_host()):
		var arena := w.get_parent() as Arena
		if arena != null:
			arena.sacrifice_page(w, rec.sacrifice)
	if rec.tapped.is_empty() or w.dead:
		return
	Flare.snuff_near(w.get_tree(), rec.tapped[0], 0.0)
	if w.ledger.knows_spell("Stone Wall"):
		StoneWall.crumble_at(w.get_tree(), rec.tapped[0])


## The hand on the mouse: this tick's buttons and cursor are read as a stroke, by the caster that
## reads this wizard's strokes (its own, or the arena's for the person
## whose screen it is). The same for a person's mouse, a brain's hand and a record played back.
static func read_hand(w: Wizard) -> void:
	var hand := hand_of(w)
	if hand == null:
		return
	hand.anchor = w.center()
	var rec := w.pad.record
	if w.brain == null and not rec.cursor.is_empty() and SpellbookCap.overload_px(w.ledger) > 0.0:
		rec = rec.duplicate()
		for i in rec.cursor.size():
			rec.cursor[i] += SpellbookCap.wobble_at(w.ledger, rec.tick, i)
	hand.read(rec)
	w.casting = hand.is_drawing() or w.pen.active()
	if hand.is_drawing():
		w.cast_color = hand.drawing_color()


## The caster that reads this wizard's strokes: the arena's for the person whose screen it is, else
## its own. Nothing when it has not drawn yet. The person's own hand comes first: a caster made on
## their wizard (Fight or Flight makes one, to cast for them) never draws, so reading their strokes
## into it left no trail on their screen for the rest of the world.
static func hand_of(w: Wizard) -> Caster:
	var arena := w.get_parent() as Arena
	if arena != null and arena.player == w and w.brain == null and arena.caster != null:
		return arena.caster
	return w.caster


## Tab: the page this wizard stands under is read into its book, if it has not got it (the arena
## says who gets a page: see `Arena.read_page`). With none to read, a familiar's bell is bonded,
## and with none of those a berry is eaten. A wizard who cannot act (unconscious, asleep, in a block
## of ice) does none of it.
static func read_underfoot(w: Wizard) -> void:
	if w.fainted or w.is_frozen():
		return
	var lying := PagePickup.under(w.get_tree(), w)
	if lying != null and lying.gives(w.ledger):
		w.get_parent().read_page(lying, w)
		return
	# a page first: a bell is bonded only when no page is there to read
	var bell := FamiliarBell.bell_underfoot(w.get_tree(), w)
	if bell != null:
		w.get_parent().read_page(bell, w)
		return
	var food := food_underfoot(w)
	if food != null:
		food.eat(w)


## Whether Tab has a page to read or a bell to bond where this wizard stands, which come before
## anything to eat.
static func tab_has_a_read(w: Wizard) -> bool:
	var lying := PagePickup.under(w.get_tree(), w)
	return ((lying != null and lying.gives(w.ledger))
		or FamiliarBell.bell_underfoot(w.get_tree(), w) != null)


## The thing to eat that this wizard stands beside (the group "food"), or null.
static func food_underfoot(w: Wizard) -> Node2D:
	if w == null or w.dead:
		return null
	for food: Node2D in w.get_tree().get_nodes_in_group("food"):
		if food.is_under(w):
			return food
	return null


## The typed keys of the tick go into the chant box, and what is said is said. With the box open
## every key is a letter: the body stands, does not jump and draws nothing,
## as a person's would; the words show over the head for others to read.
static func use_chant_box(w: Wizard) -> void:
	w.chant_box.apply(w.pad.record)
	w.shown_words = w.chant_box.text if w.chant_box.open else ""
	if w.chant_box.open:
		w.pad.record.hands_down()


## The first half of a tick for a wizard that thinks: the record of the tick is taken, and a stroke
## it has let go of is cast. Minds does this for every brain's wizard before any thinks.
static func mind_first(w: Wizard, delta: float) -> void:
	take_input(w)
	heed_clicks(w)
	if w.brain != null and not w.dead:
		draw_on(w, delta)


## The second half: the brain decides what to do next.
static func mind_then(w: Wizard, delta: float) -> void:
	if w.brain != null and not w.dead:
		think(w, delta)


## The brain's hand moves first: a spell it is drawing goes off when the stroke is done (every
## frame). Every brain's hand does this before any of them thinks (see Minds), so that no one
## thinks over a cast that another's order in the tree happened to make first.
static func draw_on(w: Wizard, delta: float) -> void:
	if w.fainted or w.is_frozen():
		return
	w.pen.tick(delta)
	# a stroke let go of this tick is read and cast before the brain thinks again, so that it decides
	# what to do next knowing where the cast left it
	read_hand(w)
	w.hand_read = true


## Then it decides what to do next (every few frames), over a world no other brain has yet moved.
static func think(w: Wizard, delta: float) -> void:
	if w.fainted or w.is_frozen():
		return
	PerfTimer.begin(&"brains")
	w.brain.think(delta)
	PerfTimer.end(&"brains")
	if w.brain.holds_still():
		w.pad.walk = 0.0  # it stops to draw
