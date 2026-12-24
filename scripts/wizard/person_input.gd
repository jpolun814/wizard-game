class_name PersonInput
extends RefCounted

## What a person's keys and mouse ask of their wizard, made into one `InputRecord` a physics tick.
## This is the only place the body's controls are read from the
## machine; the wizard reads the record. The cursor is sampled every frame drawn (`sample`, from the
## wizard's `_process`), which can be more often than the ticks,
## and the record of a tick carries every sample since the last one: a stroke cut to one point a
## tick would be another stroke.

var _wizard: Wizard
# the cursor in the world, at each frame since the last tick that a button was down
var _cursor := PackedVector2Array()
# P was down at the last tick: a punch is the press, not the holding
var _punch_was_down := false
# a fallen wizard's click, to watch the next one, since the last tick
var _asked_to_watch := false
# where in the world a double click landed since the last tick (none: empty)
var _tapped := PackedVector2Array()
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


## Once a frame drawn: where the cursor is, if a button is down (the positions of a stroke are what
## is wanted, not where the mouse wandered).
func sample() -> void:
	if held_buttons() != 0:
		_cursor.append(_wizard.get_global_mouse_position())


## A mouse button went down. A press that begins over a module of the screen is the screen's, not a
## stroke's, however far it is dragged after. It is judged as the button goes down: by the next tick
## the click may have put the module away.
func heed_press(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	var caster := (_wizard.get_parent() as Arena).caster
	if click == null or not click.pressed or caster == null or caster.is_drawing():
		return
	var buttons: Array[StringName] = [&"school_left", &"school_right", &"school_middle"]
	var this_one := buttons.filter(func(action: StringName) -> bool: return click.is_action(action))
	if this_one.is_empty():
		return
	for action in buttons:
		if action not in this_one and Input.is_action_pressed(action):
			return  # (another button is down: what it began is what this one joins)
	_screens_press = caster.blocks(click.position)


## The keys were taken from the person between two ticks: another window came to the front (the
## engine lets go of every button by itself) or the world was stopped (a button let go meanwhile is
## seen by no tick). The next record says so, as one made under a menu does, so that a half-drawn
## stroke is put out and not read as finished.
func lose_hands() -> void:
	_hands_lost = true


## A fallen wizard asks to watch the next one (the click that does it).
func ask_to_watch_next() -> void:
	_asked_to_watch = true


## A double click at a place in the world: what it undoes there is on the next record.
func ask_to_undo_at(point: Vector2) -> void:
	_tapped = PackedVector2Array([point])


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
	var s_down := Input.is_action_pressed("move_down")
	rec.down = s_down
	rec.drop = s_down
	rec.dive = s_down
	rec.climb = Input.is_action_pressed("move_up")
	rec.let_go = Input.is_action_pressed("let_go")
	rec.decoy = Input.get_axis("decoy_left", "decoy_right")
	var p_down := Input.is_physical_key_pressed(KEY_P)
	rec.punch = p_down and not _punch_was_down
	_punch_was_down = p_down
	# (with the book open Tab shuts it)
	rec.read = Input.is_action_just_pressed("book") and not _book_open()
	_chant_keys(rec)
	rec.watch_next = _asked_to_watch
	_asked_to_watch = false
	rec.tapped = _tapped
	_tapped = PackedVector2Array()
	rec.buttons = held_buttons()
	if rec.buttons == 0:
		_screens_press = false
	if rec.buttons != 0 and _cursor.is_empty():
		# (a tick with no frame drawn in it still has where the cursor is)
		_cursor.append(_wizard.get_global_mouse_position())
	rec.cursor = _cursor
	_cursor = PackedVector2Array()
	var arena := _wizard.get_parent() as Arena
	if _screens_press:
		rec.buttons = 0
		rec.cursor = PackedVector2Array()
	if arena != null and arena.hud != null and (arena.hud.is_paused() or not _wizard.movement_enabled):
		# the pause menu is up and the game goes on (a network game does not stop), or the wizard waits at
		# the waiting room's book: the arena has taken this person's movement away (`Arena`'s `busy`, the
		# lab's `_on_book_touched`), so the keys held for it are not a walk
		rec.hands_down()
	if _hands_lost:
		_hands_lost = false
		rec.hands_down()
	return rec

