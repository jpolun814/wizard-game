class_name PersonInput
extends RefCounted

## What a person's keys and mouse ask of their wizard, made into one `InputRecord` a physics tick.
## This is the only place the body's controls are read from the
## machine; the wizard reads the record. The cursor is sampled every frame drawn (`sample`, from the
## wizard's `_process`), which can be more often than the ticks,
## and the record of a tick carries every sample since the last one: a stroke cut to one point a
## tick would be another stroke.
##
## What is held is asked of the machine at each look, but a button can go down and up again between
## two looks (a tick, or a frame that hitched), and a look sees nothing of it (#459). So the buttons
## and the cursor's way are also taken from the events, in their order (`heed`), and when one record
## cannot show both the press and the release, the release waits for the next one (`_take_stroke`).

const SCHOOLS: Array[StringName] = [&"school_left", &"school_right", &"school_middle"]
# frames drawn farther apart than this were held up, and every motion between them is kept
const STALL_MSEC := 50


## One place the cursor was, for a stroke.
class Moment:
	extends RefCounted

	var held := -1  # the buttons down from here on; -1 for a place looked at, where none changed
	var at: Vector2  # in the world
	var turns := false  # a button went down or up here
	var drawn := true  # whether the place is a point of the stroke, or only the change is told

	func _init(held_from_here: int, place: Vector2) -> void:
		held = held_from_here
		at = place

var _wizard: Wizard
# the stroke's way not yet on a record, oldest first
var _moments: Array[Moment] = []
# the events since the last frame drawn. In an ordinary frame the one look at the cursor stands for
# the motions among them (see `_keep_events`).
var _events: Array[Moment] = []
var _events_turn := false  # a button went down or up among them
var _events_release := false  # and one of those was up
var _press_untold := false  # a button went down since the last record, on a frame or two ago
var _heard := 0  # the buttons down at the last event
var _told := 0  # the buttons down where the last record left off
var _looked_msec := -1  # when the cursor was last looked at, in a frame drawn
# P was down at the last tick: a punch is the press, not the holding
var _punch_was_down := false
# P went down since the last tick, though it may be up again
var _punch_asked := false
# a fallen wizard's click, to watch the next one, since the last tick
var _asked_to_watch := false
# where in the world a double click landed since the last tick (none: empty)
var _tapped := PackedVector2Array()
# pages asked to sacrifice from the spellbook, sent one per tick
var _sacrifices: Array[String] = []
# the key that opens the chant box was pressed since the last tick
var _asked_to_chant := false
# what the box on the screen held at the last tick, as the record has told the wizard's box of it
var _sent_words := ""
# the buttons now down were first pressed on a part of the screen: no stroke until all are let go
var _screens_press := false
# the keys were taken from the person since the last tick, by another window or a menu that stopped
# the world: what they held then is not what they hold now
var _hands_lost := false


func _init(owner_wizard: Wizard) -> void:
	_wizard = owner_wizard
	# The engine merges the motions of one frame into one (its default), so a frame that hitched would
	# leave a curve as one straight line: a drawing wants each of them (see `Input`'s class reference).
	Input.use_accumulated_input = false


## Once a frame drawn: where the cursor is, if a button is down (the positions of a stroke are what
## is wanted, not where the mouse wandered). A still cursor moves in the world as the screen
## scrolls, so this look is wanted besides the events.
func sample(now_msec := Time.get_ticks_msec()) -> void:
	_keep_events(now_msec)
	_drop_events()
	_looked_msec = now_msec
	if held_buttons() != 0 and not _screens_press:
		_moments.append(Moment.new(-1, _in_world(pointer())))


## Every input event, as the engine hands them on, in their order: what is done and undone between
## two looks is told only here.
func heed(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_P:
		_punch_asked = true
	if event is InputEventMouseMotion and _heard == 0 and held_buttons() == 0:
		return  # (the mouse only wandering, as most of its events are)
	var school := SCHOOLS.any(func(action: StringName) -> bool: return event.is_action(action))
	if not school and not event is InputEventMouseMotion:
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		_judge_press(click)
	var held := held_buttons()  # (the engine's state is as of this event)
	if held == 0 and _heard == 0:
		return
	var was := _heard
	_heard = held
	var arena := _wizard.get_parent() as Arena
	if _screens_press or not _wizard.movement_enabled or (arena.hud != null and arena.hud.is_paused()):
		return  # (the screen's, or a menu's: a button still held is seen by the next look)
	var at := (event as InputEventMouse).position if event is InputEventMouse else pointer()
	var moment := Moment.new(held, _in_world(at))
	moment.turns = held != was
	_events.append(moment)
	_events_turn = _events_turn or moment.turns
	_press_untold = _press_untold or held & ~was != 0
	_events_release = _events_release or was & ~held != 0


## Where the cursor is on the screen now (a headless game has none, so a test answers for it).
func pointer() -> Vector2:
	return _wizard.get_viewport().get_mouse_position()


func _in_world(on_screen: Vector2) -> Vector2:
	var at := _wizard.get_canvas_transform().affine_inverse() * on_screen
	# Visual spellbook overload shake is applied deterministically in WizardHand.read_hand (#475).
	var camera := _wizard.get_tree().get_first_node_in_group("game_camera") as GameCamera
	if camera != null:
		at -= camera.overload_offset
	return at


## A mouse button went down. A press that begins over a module of the screen is the screen's, not a
## stroke's, however far it is dragged after. It is judged as the button goes down: by the next tick
## the click may have put the module away.
func _judge_press(click: InputEventMouseButton) -> void:
	var caster := (_wizard.get_parent() as Arena).caster
	var this_one := SCHOOLS.filter(func(action: StringName) -> bool: return click.is_action(action))
	if caster == null or this_one.is_empty():
		return
	for action in SCHOOLS:
		if action not in this_one and Input.is_action_pressed(action):
			return  # (another button is down: what it began is what this one joins)
	_screens_press = caster.blocks(click.position)


## Moves to the stroke what the look once a frame cannot tell of the events. Where a button went
## down and one came up before any record said so, or the frame was held up, no look saw the way:
## every motion is kept. Else only that a button changed, so that an ordinary stroke has the very
## points it always had.
func _keep_events(now_msec: int) -> void:
	var unseen := ((_press_untold and _events_release)
		or (_looked_msec >= 0 and now_msec - _looked_msec > STALL_MSEC))
	if unseen:
		_moments.append_array(_events)
	elif _events_turn:
		for moment: Moment in _events:
			if moment.turns:
				moment.drawn = false
				_moments.append(moment)
	else:
		return
	_drop_events()


func _drop_events() -> void:
	_events.clear()
	_events_turn = false
	_events_release = false


## The stroke's part of a record: the way the cursor went and the buttons. A record says which
## buttons were down and nothing of the order within it, so it stops short of a release that would
## hide a press, and of a new press after a release (two strokes are not one). What is left is on
## the next records, as is a way too long for one packet to carry.
func _take_stroke(rec: InputRecord) -> void:
	var held := _told
	var pressed := 0
	var released := false
	while not _moments.is_empty() and rec.cursor.size() < NetInput.POINTS_PER_RECORD:
		var next := _moments[0]
		if next.held >= 0:
			var down := next.held & ~held
			if (next.held == 0 and pressed != 0) or (released and down != 0):
				break
			released = released or (next.held == 0 and held != 0)
			pressed |= down
			held = next.held
		if next.drawn:
			rec.cursor.append(next.at)
		_moments.pop_front()
	if _moments.is_empty():
		held = 0 if _screens_press else held_buttons()
	_told = held
	rec.buttons = held | pressed


## Lets go of the stroke not yet on a record.
func _forget_stroke() -> void:
	_moments.clear()
	_drop_events()
	_press_untold = false
	_told = 0


## The keys were taken from the person between two ticks: another window came to the front (the
## engine lets go of every button by itself) or the world was stopped (a button let go meanwhile is
## seen by no tick). The next record says so, as one made under a menu does, so that a half-drawn
## stroke is put out and not read as finished.
func lose_hands() -> void:
	_hands_lost = true
	_heard = 0
	_forget_stroke()


## A fallen wizard asks to watch the next one (the click that does it).
func ask_to_watch_next() -> void:
	_asked_to_watch = true


## A double click at a place in the world: what it undoes there is on the next record.
func ask_to_undo_at(point: Vector2) -> void:
	_tapped = PackedVector2Array([point])


## A page was asked to be sacrificed from the spellbook: queued for the next record(s).
func ask_to_sacrifice(page: String) -> void:
	if page != "":
		_sacrifices.append(page)


## The key that opens the chant box was pressed: it is the Enter key on the next record.
func ask_to_chant() -> void:
	_asked_to_chant = true


## What was typed into the box on the screen since the last tick, as keys: the letters that were
## added and the Backspaces for the ones taken away.
func _chant_keys(rec: InputRecord) -> void:
	var arena := _wizard.get_parent() as Arena
	assert(arena != null and arena.ritual != null, "a person plays in an arena with a chant box")
	var screen := arena.ritual
	rec.enter = _asked_to_chant or screen.asked_enter
	rec.escape = screen.asked_escape
	_asked_to_chant = false
	screen.asked_enter = false
	screen.asked_escape = false
	var words := screen.typed()  # (nothing while the box on the screen is shut)
	if not _wizard.chant_box.open:
		_sent_words = words if rec.enter else ""
		return
	var same := 0
	while same < mini(_sent_words.length(), words.length()) and _sent_words[same] == words[same]:
		same += 1
	rec.typed = InputRecord.BACKSPACE.repeat(_sent_words.length() - same) + words.substr(same)
	_sent_words = words


## Whether this person's spellbook is open on their screen: a thing of this machine, which says what
## Tab means here.
func _book_open() -> bool:
	var arena := _wizard.get_parent() as Arena
	return arena != null and arena.spellbook != null and arena.spellbook.visible


## The mouse buttons held now, as SpellData bits.
static func held_buttons() -> int:
	var mask := 0
	if Input.is_action_pressed("school_left"):
		mask |= SpellData.LEFT
	if Input.is_action_pressed("school_right"):
		mask |= SpellData.RIGHT
	if Input.is_action_pressed("school_middle"):
		mask |= SpellData.MIDDLE
	return mask


## The record of this tick: the keys as they are now, the edges since the last tick, and every
## cursor sample since then.
func record(tick: int) -> InputRecord:
	var rec := InputRecord.new()
	rec.tick = tick
	rec.walk = Input.get_axis("move_left", "move_right")
	rec.fly = Input.get_axis("move_up", "move_down")
	rec.jump = Input.is_action_just_pressed("jump")
	rec.jump_released = Input.is_action_just_released("jump")
	# (a tap can be over before this look)
	var s_down := Input.is_action_pressed("move_down") or Input.is_action_just_pressed("move_down")
	rec.down = s_down
	rec.drop = s_down
	rec.dive = s_down
	rec.climb = Input.is_action_pressed("move_up") or Input.is_action_just_pressed("move_up")
	rec.let_go = Input.is_action_pressed("let_go")
	rec.decoy = Input.get_axis("decoy_left", "decoy_right")
	var p_down := Input.is_physical_key_pressed(KEY_P)
	rec.punch = _punch_asked or (p_down and not _punch_was_down)
	_punch_was_down = p_down
	_punch_asked = false
	# (with the book open Tab shuts it)
	rec.read = Input.is_action_just_pressed("book") and not _book_open()
	rec.watch_next = _asked_to_watch
	_asked_to_watch = false
	rec.tapped = _tapped
	_tapped = PackedVector2Array()
	if not _sacrifices.is_empty():
		rec.sacrifice = _sacrifices.pop_front()
	_keep_events(Time.get_ticks_msec())
	# (Enter pressed after a stroke that is not all on its records yet waits for it: on the record of
	# the release it would put the stroke out)
	var owed := _moments.any(func(moment: Moment) -> bool: return moment.held >= 0)
	_take_stroke(rec)
	_press_untold = false
	if not owed:
		_chant_keys(rec)
	if held_buttons() == 0:
		_screens_press = false
	if rec.buttons != 0 and rec.cursor.is_empty():
		# (a tick with no frame drawn in it still has where the cursor is)
		rec.cursor.append(_in_world(pointer()))
	var arena := _wizard.get_parent() as Arena
	if arena != null and arena.hud != null and (arena.hud.is_paused() or not _wizard.movement_enabled):
		# the pause menu is up and the game goes on (a network game does not stop), or the wizard waits at
		# the waiting room's book: the arena has taken this person's movement away (`Arena`'s `busy`, the
		# lab's `_on_book_touched`), so the keys held for it are not a walk
		rec.hands_down()
		_forget_stroke()
	if _hands_lost:
		_hands_lost = false
		rec.hands_down()
		_forget_stroke()
	return rec
