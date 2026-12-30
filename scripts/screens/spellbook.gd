class_name Spellbook
extends CanvasLayer

## A pixel-art spellbook held up in front of you (our own book art, drawn five times its
## size). Tab opens
## or closes it, and it falls open and shut; Left and Right turn the pages, which flip over. It
## doesn't pause
## anything, so you can keep casting and typing while you read. Buttons are drawn as a mouse with
## the held buttons lit
## up, and every spell's shape is drawn on the book's own pixel grid.

const SHIFT_LEAVES := 5  # how many leaves a turn takes with Shift held
## The star beside "NEW!": an interface element made of pixel squares (O outline, G gold, H
## highlight, S shade), drawn at three times its size.
# a tiny four-point twinkle, as coarse as the art round it
const SPARKLE_ROWS := ["...O...", "...G...", "..OGO..", "OGGHGGO", "..OGO..", "...G...", "...O..."]
const SPARKLE_COLORS := {"O": Color("#8a5a10"), "G": Color("#f2b81c"), "H": Color("#fff2b0")}
const SPARKLE_SCALE := 2
const INK := Color("#3a1d1a")
# the writing is a touch lighter than the drawings, as if the pen was lifted
const TEXT_INK := Color(INK, 0.86)
const HEADING := Color("#6e1420")
const SUBTLE := Color("#6b4434")
const PAPER_DARK := Color("#b88f72")
const SCALE := 5.0             # one pixel of the book is this many screen pixels
const RITUAL_EFFECTS := {
	"minimap": "Reveal a map of the world.",
	"insight": "See how strong creatures are and what spells wizards know.",
	"boundless": "Gain unlimited stamina for a short amount of time.",
	"double_jump": "Jump again in mid-air.",
	"rift": "Teleport to a random location. WARNING: this can be devastating.",
	"haste": "Run faster.",
	"deep_breath": "Hold your breath.",
	"darkvision": "See better in the dark.",
	"scrying_eye": "Spy on another wizard.",
	"dowsing": "Show the way to the nearest page you have not read.",
	"mending": "Regain a little max stamina.",
	"rest": "Regain max stamina while standing still.",
	"recovery": "Heal back any max stamina lost over the last 10 seconds.",
	"stitch": "Regain max stamina whenever you hit someone, for %d seconds."
		% Mending.STITCH_SECONDS,
	"gamble": "A 3 in 4 chance to heal, and a 1 in 4 chance to take damage.",
	"long_rest": "Go to sleep until your max stamina is full.",
	"second_chance": "Come back to life the next time you die.",
	"restoration": "Regain a lot of max stamina.",
}
# the book's frame in LAYOUT units, which every place the book is used (the pages, the menu, the
# library) is measured in
const FRAME := Vector2(190, 160)
# the picture is drawn this many times finer than the layout units: a frame of the sheet is FRAME *
# DETAIL pixels, so one pixel of the picture is as big as one of the world's sprites
const DETAIL := 2.5
# screen pixels to one pixel of the book's art: what the strokes, the mouse and every drawn thing on
# a page is snapped to
const CELL := SCALE / DETAIL
const LEVEL_ARROW: Texture2D = preload("res://art/ui/level_arrow.png")
const SACRIFICE_ICON: Texture2D = preload("res://art/ui/sacrifice_icon.png")
# the arrow's head is this share of its height (see level_arrow.py)
const LEVEL_HEAD_SHARE := 13.0 / 19.0
const LEVEL_FONT_SIZE := 16  # small enough that two digits fit in the arrowhead
# the book's frames: 0 closed, 1-2 opening, 3 open, 4-7 a page turning over
const OPEN := 3
const TURN := [4, 5, 6, 7]     # the frames of a leaf turning over, right to left
# the writing keeps this far from the edge of the paper on every side: top, bottom and both sides
# (the paper runs 20 to 90 and 91 to 161 across, 26.4 to 135.2 down)
const MARGIN := 6.0
# where the writing goes, in book pixels
const PAGES := [Rect2(26, 33.4, 58, 95.8), Rect2(97, 33.4, 57.8, 95.8)]
const FRAME_TIME := 0.06
const OPEN_MIDDLE := Vector2(90.5, 83.5)  # the middle of the open book in its frame

## The schools, in the order they appear in the book.
const SCHOOLS := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood"]

# the face the text of the book is written in (names and headings are in Lettering.FACE)
const TEXT_FACE := preload("res://fonts/grimoire_sans.fnt")
const STATUS_ICON := 27.0  # a status picture on a page, three times its 9 pixels
## The state a chant gives whoever says it.
const CHANT_STATES := {"boundless": "unlimited", "rest": "mending", "stitch": "mending",
	"long_rest": "mending", "second_chance": "second_chance", "double_jump": "extra_jump",
	"haste": "hasted", "deep_breath": "holding"}

static var _ever_turned := false  # once the person has turned a page, the arrows stop pulsing
var _spread := 0
var _closing := false  # told to shut, and still falling shut on the screen
var _showing_writing := false  # true only while the open spread's text is visible on screen
var _spread_pages: Array[String] = []  # spell/chant page ids currently shown on _spread
var _drawn: Array = []  # what of the ledger the pages were last made from (see _ledger_facts)
var _pages: Array[Callable] = []
var _page_of := {}  # a spell's name, or "chant:" and a chant's id -> the index of its page
var _book: BookArt
var _left: VBoxContainer
var _right: VBoxContainer
var _text_font: Font
var _title_font: Font
var _turn_hint: Label   # "use the arrow keys", under the open book
# a "<" and a ">" at the book's sides, which show where there is another page to turn to
var _turn_arrows: Array[Label] = []
var _pulse := 0.0
var _left_number: Label  # the page numbers, at the foot of each page
var _right_number: Label
var _index_pad: IndexPad  # full-page drawing overlay attached to _book while spread 0 is open


func _ready() -> void:
	visible = false
	layer = 5  # under the ritual typing box (layer 10), so the book never covers what you type
	add_to_group(&"spellbook")

	_build_pages()

	_text_font = TEXT_FACE
	_title_font = Lettering.FACE

	_book = BookArt.new()
	_book.size = FRAME * SCALE
	add_child(_book)
	_center_book()
	# a window made full screen keeps the book in the middle
	get_viewport().size_changed.connect(_center_book)
	_left = _page_column(PAGES[0])
	_right = _page_column(PAGES[1])
	_left_number = _page_number(_left)
	_right_number = _page_number(_right)
	_make_turn_cues()

	_drawn = _ledger_facts()
	_show_spread()


## The pages of the book: the cheat sheet, then a page to each spell and chant that is known. In the
## tutorial they come in the order they were found. In
## the waiting room, where every page is known, and in a match they are grouped by school, and
## within a school (in a match) in the order they were found;
## the chants come last.
func _build_pages() -> void:
	_pages = [_page_contents, _page_index]
	_page_of = {}
	if _ledger().everything:
		for school in SCHOOLS:
			for spell_name in _spells_of(school):
				_add_spell_page(spell_name)
		for ritual_id in RitualInput.RITUALS:
			_add_chant_page(ritual_id)
		return
	if not (get_parent() != null and get_parent().is_in_group(&"tutorial")):
		for school in SCHOOLS:
			for page: String in _ledger().pages:
				if SpellData.spells.has(page) and SpellData.spells[page].school == school:
					_add_spell_page(page)
		for page: String in _ledger().pages:
			if page.begins_with("chant:"):
				_add_chant_page(page.trim_prefix("chant:"))
		return
	for page: String in _ledger().pages:
		if page.begins_with("chant:"):
			_add_chant_page(page.trim_prefix("chant:"))
		else:
			_add_spell_page(page)


func _add_spell_page(spell_name: String) -> void:
	if (SpellData.spells.has(spell_name) and _ledger().knows(spell_name)
			and not _page_of.has(spell_name)):
		_page_of[spell_name] = _pages.size()
		_pages.append(_page_spell.bind(spell_name))  # every spell has a page to itself


func _add_chant_page(ritual_id: String) -> void:
	if (RitualInput.RITUALS.has(ritual_id) and _ledger().knows_chant(ritual_id)
			and not _page_of.has("chant:" + ritual_id)):
		_page_of["chant:" + ritual_id] = _pages.size()
		_pages.append(_page_incantation.bind(ritual_id))


## The ledger of the wizard whose book this is.
func _ledger() -> Ledger:
	return get_parent().player.ledger


## The screen rectangle of the open spellbook's visible pages and covers.
func book_rect() -> Rect2:
	if _book == null:
		return Rect2()
	return Rect2(_book.position + Vector2(18.0, 22.0) * SCALE,
		Vector2(146.0, 120.0) * SCALE)


## True while the book is open and the mouse cursor lies inside its visible borders.
func has_mouse() -> bool:
	if not visible or _closing or _book == null:
		return false
	return book_rect().has_point(get_viewport().get_mouse_position())


## Takes in the pages that have been found since the book was last made.
func refresh() -> void:
	_drawn = _ledger_facts()
	_build_pages()
	_spread = mini(_spread, ceili(_pages.size() / 2.0) - 1)
	_show_spread()


## What of the ledger the pages say: the copies and levels (its version), and which spells are still
## "NEW!". Much changes these without finding a new page (a second copy, seeing a page), so the book
## looks for itself.
func _ledger_facts() -> Array:
	var ledger := _ledger()
	return [ledger.get_instance_id(), ledger.version, ledger.seen.size()]


## The words under the book, and an arrow at each side: how to turn the pages is on the screen.
func _make_turn_cues() -> void:
	_turn_hint = _cue_label("Use the left and right arrow keys to turn the pages", 26)
	_turn_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_turn_hint)
	for symbol in ["<", ">"]:
		var arrow := _cue_label(symbol, 64)
		arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(arrow)
		_turn_arrows.append(arrow)
	_place_turn_cues()
	get_viewport().size_changed.connect(_place_turn_cues)


func _cue_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Lettering.PIXEL)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#fff2c8"))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.06))
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _place_turn_cues() -> void:
	var view := get_viewport().get_visible_rect().size
	_turn_hint.size = Vector2(view.x, 40.0)
	_turn_hint.position = Vector2(0.0, view.y - 64.0)
	var middle_y := _book.position.y + OPEN_MIDDLE.y * SCALE - 35.0
	_turn_arrows[0].size = Vector2(60.0, 70.0)
	_turn_arrows[1].size = Vector2(60.0, 70.0)
	_turn_arrows[0].position = Vector2(_book.position.x + 6.0 * SCALE, middle_y)
	_turn_arrows[1].position = Vector2(_book.position.x + 173.0 * SCALE - 60.0, middle_y)


## The cues show only where there is a page to turn to, and pulse until the first time the person
## turns one.
func _tend_turn_cues(delta: float) -> void:
	var last := ceili(_pages.size() / 2.0) - 1
	_pulse += delta
	var beat := 1.0 if _ever_turned else 0.55 + 0.45 * sin(_pulse * 5.0)
	_turn_hint.visible = last > 0
	_turn_hint.modulate.a = 0.55 if _ever_turned else beat
	_turn_arrows[0].visible = last > 0 and _spread > 0
	_turn_arrows[1].visible = last > 0 and _spread < last
	for arrow in _turn_arrows:
		arrow.modulate.a = 0.5 if _ever_turned else beat


func _process(delta: float) -> void:
	if visible:
		if _ledger_facts() != _drawn:
			refresh()
		_tend_turn_cues(delta)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("book"):
		_finish_shutting()  # a book told to shut is a shut one to this Tab
		var lying := PagePickup.underfoot(get_tree()) if not visible else null
		if lying != null and lying.gives(_ledger()):
			_read(lying)
			get_viewport().set_input_as_handled()
		elif not visible and _bell_or_food_underfoot():
			# a familiar's bell is bonded, and a berry eaten, by this same Tab, in the wizard's own
			# tick (see WizardHand.read_underfoot): the book stays shut and the event is left alone
			pass
		elif lying != null:
			_read(lying)
			get_viewport().set_input_as_handled()
		else:
			_toggle()
			get_viewport().set_input_as_handled()
	elif visible and not _closing and UiPush.began(event, &"ui_right"):
		_turn(SHIFT_LEAVES if _shift_held(event) else 1)
		get_viewport().set_input_as_handled()
	elif visible and not _closing and UiPush.began(event, &"ui_left"):
		_turn(-SHIFT_LEAVES if _shift_held(event) else -1)
		get_viewport().set_input_as_handled()


## A gamepad's D-pad and stick turn pages too, and their events carry no Shift.
static func _shift_held(event: InputEvent) -> bool:
	return event is InputEventWithModifiers and event.shift_pressed


## Tab over a page lying on the ground. A page the book has not got is read in by the wizard (the
## Tab is in the record of the tick, and the arena opens the book at it:
## see show_page); a page it has already is not taken: the book just opens at it, which is all that
## is this screen's.
func _read(lying: PagePickup) -> void:
	if not lying.gives(_ledger()):
		show_page(lying.page)


## True when a bell the player's wizard can bond, or something to eat, is underfoot. Neither is in
## the "pages" group, so PagePickup.underfoot does not see them.
func _bell_or_food_underfoot() -> bool:
	var wizard := get_tree().get_first_node_in_group("player") as Wizard
	return (FamiliarBell.bell_underfoot(get_tree(), wizard) != null
		or WizardHand.food_underfoot(wizard) != null)


## Opens the book at a page.
func show_page(page: String) -> void:
	_spread = int(_page_of.get(page, 0)) / 2
	_show_spread()
	if not visible or _closing:
		_toggle()


## Opens the book, which falls open before its writing shows, or shuts it.
func _toggle() -> void:
	if not visible or _closing:
		_closing = false
		visible = true
		# the pages as they are now, from the first frame (and a leaf still turning when the book was
		# shut never wrote its new ones)
		refresh()
		_set_writing(false)
		Sfx.cue("spellbook", "book_open")
		_book.play([0, 1, 2, OPEN], _set_writing.bind(true))
	else:
		_set_writing(false)
		Sfx.cue("spellbook", "book_close")
		_closing = true
		_book.play([2, 1, 0], _finish_shutting)


## Puts the shutting book away at once: when it has fallen shut, or when Tab comes before it has.
func _finish_shutting() -> void:
	if _closing:
		_closing = false
		visible = false


## Turns the leaves of the book: one at a time, or five with Shift held. The page flips in the
## direction it is turned.
func _turn(leaves: int) -> void:
	var direction := signi(leaves)
	var last_spread := ceili(_pages.size() / 2.0) - 1
	var turned := clampi(_spread + leaves, 0, last_spread)
	if turned == _spread:
		return
	Sfx.cue("spellbook", "page")
	_ever_turned = true
	_spread = turned
	# The page flips over with the writing hidden, then the new pages show.
	_set_writing(false)
	_book.play(turn_frames(direction > 0), func() -> void:
		_show_spread()
		_set_writing(true))


## The frames to play to turn a leaf forward (right to left) or back, ending on the open book.
static func turn_frames(forward: bool) -> Array:
	var frames := TURN.duplicate()
	if not forward:
		frames.reverse()
	frames.append(OPEN)
	return frames


func _set_writing(on: bool) -> void:
	if not on and _showing_writing:
		_mark_spread_seen()
	_showing_writing = on
	_left.get_parent().visible = on
	_right.get_parent().visible = on
	if _index_pad != null and is_instance_valid(_index_pad):
		_index_pad.visible = on


## Marks every spell or chant currently on the open spread as seen, so its "NEW!" badge disappears
## next time it or the index is shown.
func _mark_spread_seen() -> void:
	var ledger := _ledger()
	if ledger.everything or _spread_pages.is_empty():
		return
	var changed := false
	for page_id in _spread_pages:
		if not ledger.has_seen(page_id):
			ledger.mark_seen(page_id)
			changed = true
	if changed:
		_drawn = _ledger_facts()


## The spell or chant page id at a given book page index, or "" for non-spell pages.
func _page_id_at(index: int) -> String:
	for page_id: String in _page_of:
		if int(_page_of[page_id]) == index:
			return page_id
	return ""


## The open book sits in the middle of the screen; its frame has an empty margin round it, partly
## off screen.
func _center_book() -> void:
	_book.position = (get_viewport().get_visible_rect().size * 0.5 - OPEN_MIDDLE * SCALE).floor()


## The writing area of one page. Anything too long is cut off at the page's edge, so a page never
## grows.
func _page_column(page: Rect2) -> VBoxContainer:
	var area := Control.new()
	area.position = page.position * SCALE
	area.size = page.size * SCALE
	area.clip_contents = true
	_book.add_child(area)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.size = area.size
	area.add_child(column)
	return column


## A number at the foot of a page, in the middle.
func _page_number(column: VBoxContainer) -> Label:
	var label := _ink("", 20, SUBTLE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(column.size.x, 28)
	# its foot is the foot of the writing, as far from the paper's edge as the heading is from the top
	label.position = Vector2(0, column.size.y - 28)
	column.get_parent().add_child(label)
	return label


func _show_spread() -> void:
	if _index_pad != null and is_instance_valid(_index_pad):
		_index_pad.queue_free()
		_index_pad = null
	_spread_pages = []
	var left_id := _page_id_at(_spread * 2)
	if left_id != "":
		_spread_pages.append(left_id)
	_fill(_left, _pages[_spread * 2])
	if _spread * 2 + 1 < _pages.size():
		var right_id := _page_id_at(_spread * 2 + 1)
		if right_id != "":
			_spread_pages.append(right_id)
		_fill(_right, _pages[_spread * 2 + 1])
	else:
		_fill(_right, _page_blank)
	_left_number.text = str(_spread * 2 + 1)
	_right_number.text = str(_spread * 2 + 2) if _spread * 2 + 1 < _pages.size() else ""


func _fill(column: VBoxContainer, builder: Callable) -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", 6)
	builder.call(column)


## The level mark of a spell at level 2 or more: a small up arrow with its level beside it, and
## the level's bonuses as its tooltip (Spell.level_lines). Null at level 1, where there is no mark.
func _level_mark(s: Spell, level: int) -> Control:
	var lines := s.level_lines(level)
	if lines.is_empty():
		return null
	var drawn := LEVEL_ARROW.get_size() * CELL  # the drawing's own pixels, at the mouse's grain (CELL)
	var mark := Control.new()
	mark.custom_minimum_size = drawn
	mark.mouse_filter = Control.MOUSE_FILTER_STOP
	mark.tooltip_text = "\n".join(lines)
	var picture := TextureRect.new()
	picture.texture = LEVEL_ARROW
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.add_child(picture)
	# the level, written in the arrowhead near its base (the head is widest there),
	# in dark green, which reads on the light green arrow
	var number := Label.new()
	number.text = str(level)
	number.position = Vector2.ZERO
	number.size = Vector2(drawn.x, drawn.y * LEVEL_HEAD_SHARE)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.add_theme_font_override("font", _text_font)
	number.add_theme_font_size_override("font_size", LEVEL_FONT_SIZE)
	number.add_theme_color_override("font_color", Color("#16331c"))
	mark.add_child(number)
	return mark


func _ink(text: String, size := 24, color := TEXT_INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", _text_font)
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	return label


## A label in the heading hand, for headings and names.
func _title_label(text: String, size: int, color := TEXT_INK, snap_grid := true) -> Label:
	var label := _ink(text, size, color)
	label.add_theme_font_override("font", _title_font)
	label.add_theme_font_size_override("font_size", Lettering.size_near(size) if snap_grid else size)
	return label


## A heading in the title hand. Steps down smoothly when needed so longer spell names like
## "Flaming Sphere" stay legible instead of dropping by a full 26 px step.
func _heading(text: String, size := 44, room := 0.0) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 0)
	var fitted := Lettering.size_near(size)
	while room > 0.0 and fitted > 24 and _title_font.get_string_size(text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x > room:
		fitted -= 3
	var label := _title_label(text, fitted, TEXT_INK, false)
	if room > 0.0:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
	block.add_child(label)
	return block


func _rule(color := PAPER_DARK) -> ColorRect:
	var rule := ColorRect.new()
	rule.color = color
	rule.custom_minimum_size = Vector2(0, SCALE * 0.6)
	return rule


## A row showing a school's mouse with its buttons lit, next to the school's name.
func _school_row(school: String, mouse_scale := 1.0, name_size := 36) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(MouseIcon.new(SpellData.SCHOOL_BUTTONS.get(school, 0),
		SpellData.SCHOOL_COLORS[school], mouse_scale))
	var name := _title_label(SpellData.school_name(school), name_size, TEXT_INK, false)
	# a short name must keep its full width, or the row mis-centers
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name)
	return row


func _page_contents(column: VBoxContainer) -> void:
	# The cheat sheet: fit every school's full title ("Aerokinesis", "Umbramancy", etc.) inside
	# the page width so nothing clips at the margins.
	var room := PAGES[0].size.x * SCALE - 52.0
	var name_size := 38
	while name_size > 22:
		var fits := true
		for school in SCHOOLS:
			if _title_font.get_string_size(SpellData.school_name(school),
				HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > room:
				fits = false
				break
		if fits:
			break
		name_size -= 2
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 10)
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for school in SCHOOLS:
		var row := _school_row(school, 0.85, name_size)
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		sheet.add_child(row)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(sheet)
	column.add_child(center)


## The right page of spread 0: a compact Index / Table of Contents listing every held spell and
## chant. Draw a line across any entry anywhere on the right page to scratch it out and sacrifice it
## (+10 max stamina).
func _page_index(column: VBoxContainer) -> void:
	var heading := _title_label("Index", 34, HEADING, false)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	if not _ledger().everything:
		var hint := _ink("Strike through a spell to sacrifice it for %d max stamina"
			% roundi(Ledger.SACRIFICE_HEAL), 15, SUBTLE)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(hint)
	column.add_child(_rule(Color(PAPER_DARK, 0.85)))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)

	var entries: Array[String] = []
	for page: String in _page_of:
		entries.append(page)
	if entries.is_empty():
		var empty_lbl := _ink("No spells yet.", 20, SUBTLE)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(empty_lbl)
	var rows: Array[IndexEntry] = []
	for page in entries:
		var r := IndexEntry.new(page, _text_font, _is_new(page))
		list.add_child(r)
		rows.append(r)

	if not _ledger().everything:
		# Attach to the full right-hand parchment page rect (edge-to-edge, including margins).
		var pad := IndexPad.new(self, rows, scroll)
		pad.position = Vector2(91.0, 26.4) * SCALE
		pad.size = Vector2(70.0, 108.8) * SCALE
		pad.visible = _right.get_parent().visible
		_book.add_child(pad)
		_index_pad = pad

	var margin := Control.new()
	margin.custom_minimum_size = Vector2(0, 34)  # room for the page number
	column.add_child(margin)


## Full-page crimson ink drawing pad sitting over the entire right Index page. Drawing across one
## or more entries sacrifices every crossed-out spell (+10 max stamina each).
class IndexPad extends Control:
	var _book: Spellbook
	var _rows: Array[IndexEntry]
	var _scroll: ScrollContainer
	var _dragging := false
	var _stroke := PackedVector2Array()

	func _init(book: Spellbook, rows: Array[IndexEntry], scroll: ScrollContainer) -> void:
		_book = book
		_rows = rows
		_scroll = scroll
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
				_scroll.scroll_vertical -= 28
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
				_scroll.scroll_vertical += 28
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					_dragging = true
					_stroke = PackedVector2Array([event.position])
					accept_event()
					queue_redraw()
				elif _dragging:
					_dragging = false
					accept_event()
					_commit_stroke()
		elif event is InputEventMouseMotion and _dragging:
			_stroke.append(event.position)
			accept_event()
			queue_redraw()

	func _commit_stroke() -> void:
		var hits: Array[String] = []
		if _stroke.size() >= 2:
			for row in _rows:
				if not is_instance_valid(row):
					continue
				var rect := row.get_global_rect()
				var lo := INF
				var hi := -INF
				var crossed := false
				for p in _stroke:
					var gp := global_position + p
					if gp.y >= rect.position.y - 3.0 and gp.y <= rect.end.y + 3.0:
						crossed = true
						lo = minf(lo, gp.x)
						hi = maxf(hi, gp.x)
				if crossed and (hi - lo) >= maxf(36.0, rect.size.x * 0.38):
					hits.append(row.page_id)
		if hits.is_empty():
			_stroke.clear()
			queue_redraw()
			return
		var tw := create_tween()
		tw.tween_interval(0.10)
		tw.tween_callback(func() -> void:
			var arena := _book.get_parent() as Arena
			if arena != null and arena.player != null:
				for p_id in hits:
					arena.sacrifice_page(arena.player, p_id)
				_book.refresh())

	func _draw() -> void:
		if _stroke.size() >= 2:
			draw_polyline(_stroke, Color("#8a1424", 0.92), 3.0, true)
			draw_polyline(_stroke, Color("#3a0b12", 0.55), 1.4, true)


## One row of the Spellbook Index: shows a tiny gesture icon (or golden dot for chants), the
## spell's name, and a compact "NEW!" badge when the wizard has not cast it yet.
class IndexEntry extends Control:
	var page_id := ""

	func _init(page: String, font: Font, is_new := false) -> void:
		page_id = page
		custom_minimum_size = Vector2(0.0, 26.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		hbox.add_theme_constant_override("separation", 6)
		add_child(hbox)

		var icon_slot := Control.new()
		icon_slot.custom_minimum_size = Vector2(18.0, 18.0)
		icon_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if SpellData.spells.has(page):
			var s: Spell = SpellData.spells[page]
			var color: Color = SpellData.SCHOOL_COLORS.get(s.school, Spellbook.INK)
			var gcol := color.darkened(0.35) if color.get_luminance() > 0.55 else color.darkened(0.1)
			var glyph := SpellStrip.CompactGesture.new(
				GestureTemplates.preview_points(s.gesture), gcol, 18.0)
			glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon_slot.add_child(glyph)
		else:
			var dot := ColorRect.new()
			dot.color = Color("#c89b28")
			dot.position = Vector2(6.0, 6.0)
			dot.size = Vector2(6.0, 6.0)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_slot.add_child(dot)
		hbox.add_child(icon_slot)

		var label := Label.new()
		label.text = Pages.title_of(page)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", Spellbook.TEXT_INK)
		hbox.add_child(label)

		if is_new:
			var badge := Spellbook._new_badge_box(font, 14, 1, 1, 3, false)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hbox.add_child(badge)


## The names of a school's spells, in the order they are listed.
func _spells_of(school: String) -> Array:
	var names := []
	for spell_name in SpellData.spells:
		if SpellData.spells[spell_name].school == school:
			names.append(spell_name)
	return names


## A spell's own page: its name with its school's mouse, the shape drawn out large, what it costs,
## what it does, how to draw it.
func _page_spell(column: VBoxContainer, spell_name: String) -> void:
	var s: Spell = SpellData.spells[spell_name]
	var school: String = s.school
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	# the whole width of this page (one is a shade narrower than the other): a name sits on one line
	var heading := _heading(spell_name, 42, (column.get_parent() as Control).size.x)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	var mark := _level_mark(s, _ledger().level(spell_name))
	column.add_child(top)
	if _is_new(spell_name):
		column.add_child(_new_badge())
	var gesture: String = s.gesture
	var preview := StrokePreview.new(GestureTemplates.preview_points(gesture),
		GestureTemplates.preview_ground(gesture), 176.0, true)
	column.add_child(preview)
	column.add_child(_ink(s.effect, 22, TEXT_INK))
	var level := _ledger().level(spell_name)
	var mouse := MouseIcon.new(SpellData.SCHOOL_BUTTONS.get(school, 0),
		SpellData.SCHOOL_COLORS[school])
	_foot(column, [s.heal_line(level) if s.heals() else s.damage_line(level), s.cost_line(level)],
		s.applies,
		s.removes, mouse,
		mark, spell_name)


## True for a spell or chant whose page this wizard has not seen yet this game (in the waiting
## room every page is known and nothing is marked).
func _is_new(page: String) -> bool:
	return not _ledger().everything and not _ledger().has_seen(page)


## The mark on the page of a spell that has not been seen yet this game: gold stars and the word
## between them.
func _new_badge() -> HBoxContainer:
	return _new_badge_box(_text_font, 24, 1, SPARKLE_SCALE, 8, true)


## Builds the "NEW!" badge shared by spell pages and the index.
static func _new_badge_box(font: Font, size: int, outline_px: int,
	sparkle_scale: int, separation: int, both_sparkles: bool) -> HBoxContainer:
	var badge := HBoxContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.add_theme_constant_override("separation", separation)
	badge.alignment = BoxContainer.ALIGNMENT_CENTER
	var left_star := _sparkle(sparkle_scale)
	left_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(left_star)
	var word := _new_word(font, size, outline_px)
	badge.add_child(word)
	if both_sparkles:
		var right_star := _sparkle(sparkle_scale)
		right_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(right_star)
	return badge


## The gold "NEW!" word with a true black pixel outline on all sides (grimoire_sans is a bitmap
## .fnt with outline=0, so Godot's font outline_size does not render on it).
static func _new_word(font: Font, size: int, outline_px: int) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var base := _plain_new_label(font, size, Color("#ffe05a"))
	var measured := font.get_string_size("NEW!", HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var pad := float(outline_px)
	holder.custom_minimum_size = measured + Vector2(pad * 2.0, pad * 2.0)
	for offset in [
		Vector2(-pad, 0), Vector2(pad, 0), Vector2(0, -pad), Vector2(0, pad),
	]:
		var ring := _plain_new_label(font, size, Color(INK, 0.72))
		ring.position = Vector2(pad, pad) + offset
		holder.add_child(ring)
	base.position = Vector2(pad, pad)
	holder.add_child(base)
	return holder


static func _plain_new_label(font: Font, size: int, color: Color) -> Label:
	var word := Label.new()
	word.text = "NEW!"
	word.add_theme_font_override("font", font)
	word.add_theme_font_size_override("font_size", size)
	word.add_theme_color_override("font_color", color)
	word.autowrap_mode = TextServer.AUTOWRAP_OFF
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return word


## One of the little twinkles either side of NEW!.
static func _sparkle(scale := SPARKLE_SCALE) -> TextureRect:
	var image := Image.create(SPARKLE_ROWS[0].length(), SPARKLE_ROWS.size(), false, Image.FORMAT_RGBA8)
	for y in SPARKLE_ROWS.size():
		for x in SPARKLE_ROWS[y].length():
			var key: String = SPARKLE_ROWS[y][x]
			if SPARKLE_COLORS.has(key):
				image.set_pixel(x, y, SPARKLE_COLORS[key])
	var twinkle := TextureRect.new()
	twinkle.texture = ImageTexture.create_from_image(image)
	twinkle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	twinkle.custom_minimum_size = Vector2(image.get_width(), image.get_height()) * scale
	twinkle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	twinkle.stretch_mode = TextureRect.STRETCH_SCALE
	twinkle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return twinkle


## An incantation's own page: its name, its words and what it does. Every one is spoken by typing it
## and pressing Enter,
## which every page shows as a key at its foot, where the spell pages show the mouse buttons.
func _page_incantation(column: VBoxContainer, ritual_id: String) -> void:
	var r: Dictionary = RitualInput.RITUALS[ritual_id]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var heading := _heading(r["name"], 40)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	column.add_child(top)
	if _is_new("chant:" + ritual_id):
		column.add_child(_new_badge())
	column.add_child(_ink("\"%s\"" % r["text"], 26, TEXT_INK))
	column.add_child(_ink(ritual_effect(ritual_id), 20, TEXT_INK))
	_foot(column, [ritual_heal_line(ritual_id), ritual_cost_line(ritual_id)],
		[CHANT_STATES[ritual_id]] if CHANT_STATES.has(ritual_id) else [], [], KeyCap.new("Enter"),
		null, "chant:" + ritual_id)


## The states a page puts on someone (a picture each), and the ones it takes off (the same picture
## with a red cross over it). The mouse resting on one says what the
## state does.
func _status_row(applies: Array, removes: Array) -> HFlowContainer:
	# a row of icons across the foot, so a spell with many states still leaves room for the mouse,
	# running on to a second row when one will not hold them
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	for name: String in applies:
		row.add_child(_status_icon(name, false))
	for name: String in removes:
		row.add_child(_status_icon(name, true))
	return row


func _status_icon(name: String, removed: bool) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = _status_picture(name)
	icon.custom_minimum_size = Vector2(STATUS_ICON, STATUS_ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_STOP
	var title: String = StatusBubbles.NAMES[name]
	icon.tooltip_text = (
		"Removes: %s" % title if removed else "%s\n%s" % [title, StatusBubbles.TIPS[name]]
	)
	if removed:
		icon.self_modulate = Color(1, 1, 1, 0.45)  # dimmed, so the cross over it reads
		var cross := TextureRect.new()
		cross.texture = _status_picture("cross")
		cross.set_anchors_preset(Control.PRESET_FULL_RECT)
		cross.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cross.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cross.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(cross)
	return icon


func _status_picture(name: String) -> AtlasTexture:
	var picture := AtlasTexture.new()
	picture.atlas = StatusBubbles.ICONS
	var size := StatusBubbles.ICON
	picture.region = Rect2(StatusBubbles.ORDER.find(name) * size, 0.0, size, size)
	return picture


## The figures of a page, always at its foot just above the page number, so a reader knows where to
## look: damage first, then cost.
## Lines that are empty are left out.
func _foot(column: VBoxContainer, lines: Array, applies := [], removes := [],
	corner: Control = null, mark: Control = null, sacrifice_id := "") -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 6)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# the states run the full width of the foot, above the lines, so the level mark and the mouse
	# keep their room beside the damage and cost lines
	if not applies.is_empty() or not removes.is_empty():
		column.add_child(_status_row(applies, removes))
	for line: String in lines:
		if line != "":
			block.add_child(_ink(line, 20, SUBTLE if line == lines[lines.size() - 1] else TEXT_INK))
	if corner == null and mark == null:
		column.add_child(block)
	else:  # a picture at the right of the foot, level with its last line (the spell's mouse)
		var row := HBoxContainer.new()
		row.add_child(block)
		if mark != null:  # the level mark beside the damage and cost lines
			mark.size_flags_vertical = Control.SIZE_SHRINK_END
			row.add_child(mark)
		if corner != null:
			corner.size_flags_vertical = Control.SIZE_SHRINK_END
			row.add_child(corner)
		column.add_child(row)
	var margin := Control.new()
	margin.custom_minimum_size = Vector2(0, 38)  # the room the page number takes
	if sacrifice_id != "" and not _ledger().everything and _ledger().knows(sacrifice_id):
		var sac := _sacrifice_button(sacrifice_id)
		sac.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		sac.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		sac.grow_vertical = Control.GROW_DIRECTION_BEGIN
		sac.offset_right = 0.0
		sac.offset_bottom = -4.0
		margin.add_child(sac)
	column.add_child(margin)


static func ritual_effect(ritual_id: String) -> String:
	return String(RITUAL_EFFECTS.get(ritual_id, ""))


func _page_blank(_column: VBoxContainer) -> void:
	pass


## What a chant costs, or nothing when it costs no stamina (most do not): a Rift wears down the most
## stamina you can have.
static func ritual_cost_line(ritual_id: String) -> String:
	return "35 max stamina" if ritual_id == "rift" else ""


## What a chant that heals mends, where a spell's damage is written, with a plus sign ("+5 max
## stamina"; a rate where it goes on over time; "up to" where it may
## give less than it says). Nothing for a chant that does not heal.
static func ritual_heal_line(ritual_id: String) -> String:
	return Mending.line_of(ritual_id)


## One-click burning-page icon button to sacrifice a spell or chant page.
func _sacrifice_button(page: String) -> TextureButton:
	var btn := TextureButton.new()
	btn.texture_normal = SACRIFICE_ICON
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.custom_minimum_size = Vector2(30.0, 30.0)
	btn.size = Vector2(30.0, 30.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = "Sacrifice this spell for %d max stamina" % roundi(Ledger.SACRIFICE_HEAL)
	btn.modulate = Color(1.0, 1.0, 1.0, 0.88)
	btn.mouse_entered.connect(func() -> void: btn.modulate = Color(1.18, 1.05, 1.05, 1.0))
	btn.mouse_exited.connect(func() -> void: btn.modulate = Color(1.0, 1.0, 1.0, 0.88))
	btn.pressed.connect(func() -> void:
		var arena := get_parent() as Arena
		if arena != null and arena.player != null:
			arena.sacrifice_page(arena.player, page)
			refresh())
	return btn
