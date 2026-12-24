class_name LibraryScreen
extends Control

## The library: what this machine remembers of the matches played on it (see Library), kept as a
## shelf of tomes, one for each school and one of
## incantations, with the chronicle of matches and the credits (see Credits). A tome opens as the
## spellbook does: a page to each spell with its shape drawn out, and in the margin how often it was
## found, cast
## and won with, and how truly it is drawn. A page never found or cast is left blank with a torn
## corner, so the shelf does not give away what
## there is to find. Ribbons along the edge of an open tome choose which kind of world the counts
## are of.

const MENU := "res://scenes/menu.tscn"

const PAGE_COLOR := Color("#ffe9a0")
const DIM := Color(0.62, 0.58, 0.72)
const WORLDS := ["graveyard", "mountains", "jungle", "ashlands", "castle", "underground", "portals",
	"ocean", "sky"]
const CHANTS := "chants"
const CHRONICLE := "chronicle"
const CREDITS := "credits"
const ART := "res://art/ui/library/"
const LEAN := 10.0                      # how far a leaning book is tilted, in degrees
const CASE_ART := Vector2(420.0, 216.0)  # the bookcase picture, in art pixels
# cases of books of no name on either side of the middle one: enough for a window over five times as
# wide as it is high
const SIDE_CASES := 1
const PIXEL := 3.0                     # one art pixel is this many screen pixels
const TOME_ART := Vector2(24.0, 60.0)  # a tome's spine in art pixels
const RIBBON_SIZE := Vector2(132.0, 44.0)

var host: MatchHost  # what shows the scene, and carries a match from scene to scene (see MatchHost)
var _data: Dictionary
var _world := ""              # the kind of world the counts are of, or "" for every kind
var _tome := ""               # the tome being read: a school, CHANTS, or "" when none is open
var _spread := 0
var _shelf: Control
var _reading: Control         # the open book with its ribbons and arrows
var _book: BookArt
var _writing: Control         # both pages, hidden while the book falls open or a leaf turns
var _areas: Array[Control] = []
var _numbers: Array[Label] = []
var _ribbons: Control
var _back: Button


func _ready() -> void:
	var dark := ColorRect.new()
	dark.color = Color(0.03, 0.01, 0.05, 1.0)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dark)
	_build_shelf()
	_build_reading()
	_back = Button.new()
	_back.text = "Back"
	_back.theme_type_variation = &"Back"
	_back.custom_minimum_size = Vector2(150.0, 0.0)
	_back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_back.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_back.offset_left = 20.0
	_back.offset_bottom = -16.0
	_back.pressed.connect(_on_back)
	add_child(_back)
	_back.grab_focus.call_deferred()
	_refresh()


func _input(event: InputEvent) -> void:
	if _tome == "":
		return
	# every event of a held stick is the tome's, so none moves the focus; only the first turns a leaf
	if event.is_action_pressed("ui_right"):
		if UiPush.began(event, &"ui_right"):
			_turn(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left"):
		if UiPush.began(event, &"ui_left"):
			_turn(-1)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_on_back()


## Back shuts the tome that is open; with none open it leaves for the first screen.
func _on_back() -> void:
	Sfx.cue("library", "click")
	if _tome != "":
		close_tome()
	else:
		host.go(MENU)


# ---- the ledger ----

## Reads the counts again from the world now chosen, and writes the open pages out again from them.
func _refresh() -> void:
	_data = Library.stats_for(_world)
	if _tome != "":
		# a filter can leave fewer pages
		_spread = mini(_spread, ceili(_pages_of(_tome).size() / 2.0) - 1)
		_show_spread()


## The first page of the Chronicle: what was played and won on this machine, and how much of the
## book is known, written as lines of a ledger.
func _write_summary(area: Control) -> void:
	var known := 0
	var every := Pages.every()
	for page in every:
		if _known(page):
			known += 1
	var figures: Array = []
	if _world == "":
		figures = [["Matches played", str(int(_data["matches"]))],
			["Matches won", str(int(_data["wins"]))]]
	else:
		figures = [["Matches played here", str(int(_data["worlds"]))],
			["Matches won here", str(int(_data["wins"]))]]
	figures.append(["Pages known", "%d of %d" % [known, every.size()]])
	if _world == "":
		figures.append(["Title", Library.title()])
	var told := Library.history(_world)
	if not told.is_empty():
		var time := 0
		var kills := 0
		var best := 99
		for match_told: Dictionary in told:
			time += int(match_told.get("seconds", 0))
			kills += int(match_told.get("kills", 0))
			best = mini(best, int(match_told.get("place", 99)))
		figures.append(["Time played", _clock(time)])
		figures.append(["Kills", str(kills)])
		figures.append(["Best placing", _ordinal(best)])
	var column := VBoxContainer.new()
	column.size = area.size
	column.add_theme_constant_override("separation", 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(column)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	heading.add_child(_ink("Chronicle", Lettering.size_near(44), Spellbook.TEXT_INK, true))
	column.add_child(heading)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 24.0)
	column.add_child(gap)
	for entry in figures:
		var row := HBoxContainer.new()
		row.add_child(_ink(entry[0], 24, Spellbook.SUBTLE))
		var value := _ink(entry[1], 28, Spellbook.HEADING)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		column.add_child(row)


## True when a page has been found or its spell cast at least once, in any kind of world.
func _known(page: String) -> bool:
	if page.begins_with("chronicle:") or page.begins_with("credits:"):
		return true
	var overall := Library.stats_for("")
	return overall["pages"].has(page) or overall["casts"].has(page) or overall["won_with"].has(page)


# ---- the shelf ----

func _tomes() -> Array[String]:
	var out: Array[String] = []
	out.append_array(Spellbook.SCHOOLS)
	out.append(CHANTS)
	out.append(CHRONICLE)
	out.append(CREDITS)
	return out


## A tome's pages: those found, in their order, then the blank ones.
func _pages_of(tome: String) -> Array[String]:
	var all := _pages_in_order(tome)
	var out: Array[String] = all.filter(func(p: String) -> bool: return _known(p))
	out.append_array(all.filter(func(p: String) -> bool: return not _known(p)))
	return out


func _pages_in_order(tome: String) -> Array[String]:
	var out: Array[String] = []
	if tome == CHRONICLE:
		out.append("chronicle:summary")
		for k in Library.history(_world).size():
			out.append("chronicle:match:%d" % k)  # newest first
		return out
	if tome == CREDITS:
		for k in Credits.PAGES.size() + 2:  # the names, then the two pages of licenses
			out.append("credits:%d" % k)
		return out
	if tome == CHANTS:
		for page in Pages.every():
			if page.begins_with("chant:"):
				out.append(page)
	else:
		for spell_name: String in SpellData.spells:
			if SpellData.spells[spell_name].school == tome:
				out.append(spell_name)
	return out


func _tome_name(tome: String) -> String:
	if tome == CREDITS:
		return "Credits"
	if tome == CHRONICLE:
		return "Chronicle"
	return "Incantations" if tome == CHANTS else SpellData.school_name(tome)


## The bookcase, drawn in pixels (tools/make_library_art.py) and scaled up whole. Books of no name
## stand among the named tomes, and the books do
## not all stand in one line: they lean, lie in stacks and differ in height. A named tome is a
## button that is drawn a little way out when pointed at.
func _build_shelf() -> void:
	_shelf = Control.new()
	# a point at the middle of the window's head, which everything on the shelf is placed from
	_shelf.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shelf)
	# The case with the named tomes stands in the middle of the screen, and more cases continue on
	# either side, filled with books that cannot be taken down.
	var case_width := CASE_ART.x * PIXEL
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in range(-SIDE_CASES, SIDE_CASES + 1):
		var origin := Vector2((k - 0.5) * case_width, 20.0)
		var case := TextureRect.new()
		case.texture = load(ART + "bookcase.png")
		case.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		case.stretch_mode = TextureRect.STRETCH_SCALE
		case.size = CASE_ART * PIXEL
		case.position = origin
		case.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shelf.add_child(case)
		_fill_case(origin, _rows_of_case(k), rng)


## What stands on each board of a case: "f" a book of no name, "s0".."s2" a stack lying flat, "l" a
## book leaning (the next must be a tall tome
## to lean on), or the name of a tome. The middle case has the tomes; the others have only books of
## no name.
func _rows_of_case(k: int) -> Array:
	if k == 0:
		return [
			["f", "f", "Fire", "Water", "f", "f", "Air", "f", "l", "chronicle", "f", "f"],
			["s0", "f", "f", "Earth", "f", "Flora", "f", "f", "Shadow", "f", "f", CREDITS],
			["f", "f", "l", "Blood", "f", "f", chants_row(), "f", "s1", "f", "f"],
		]
	var stacks := ["s2", "s0", "s1"]
	var gap_row := posmod(k, 3)
	var rows := [[], [], []]
	rows[gap_row] = ["f", stacks[posmod(k, 3)]]
	return rows


func _fill_case(origin: Vector2, rows: Array, rng: RandomNumberGenerator) -> void:
	var board_tops := [70.0, 138.0, 206.0]
	for r in rows.size():
		var x := 14.0
		for item: String in rows[r]:
			var spot := Vector2(x, board_tops[r])
			x += _stand(item, spot, origin, rng) + rng.randf_range(0.0, 2.0)
		while x < 396.0:  # the rest of the board is filled with more books, with a gap now and then
			x += 5.0 if rng.randf() < 0.15 else 0.0
			x += _stand("f", Vector2(x, board_tops[r]), origin, rng) + rng.randf_range(0.0, 2.0)


func chants_row() -> String:
	return CHANTS


## Puts one thing on a board and says how many art pixels of the board it took.
func _stand(item: String, foot: Vector2, origin: Vector2, rng: RandomNumberGenerator) -> float:
	if item.begins_with("s"):
		var stack := _picture("stack_%s.png" % item.trim_prefix("s"))
		stack.position = origin + (foot - Vector2(0.0, stack.texture.get_height())) * PIXEL
		_shelf.add_child(stack)
		return stack.texture.get_width() + 2.0
	if item == "f" or item == "l":
		var book := _picture("filler_%d.png" % rng.randi_range(0, 13))
		var h := float(book.texture.get_height())
		var w := float(book.texture.get_width())
		book.position = origin + (foot - Vector2(0.0, h)) * PIXEL
		if item == "l":  # leaning on its neighbor: it turns about its foot
			# it rests on its lower right corner, its top against the tome beside it
			book.pivot_offset = Vector2(w * PIXEL, h * PIXEL)
			book.rotation_degrees = LEAN
		_shelf.add_child(book)
		return w + (h * sin(deg_to_rad(LEAN)) if item == "l" else 0.0)
	var tome := _make_tome(item, origin + (foot - Vector2(0.0, TOME_ART.y)) * PIXEL)
	_shelf.add_child(tome)
	return TOME_ART.x


func _picture(file: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = load(ART + file)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.size = rect.texture.get_size() * PIXEL
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## A named tome standing on a board: its spine, its name running down it, and a click that takes it
## down to read.
func _make_tome(tome: String, at: Vector2) -> Button:
	var button := Button.new()
	button.name = "Tome_" + tome
	button.position = at
	button.size = TOME_ART * PIXEL
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pages := _pages_of(tome)
	var found := pages.filter(func(p: String) -> bool: return _known(p)).size()
	button.tooltip_text = _tome_name(tome) if tome in [CHRONICLE,
		CREDITS] else "%s: %d of %d" % [_tome_name(tome), found, pages.size()]
	var spine := _picture("tome_%s.png" % tome)
	button.add_child(spine)
	# The name runs down the spine, top to bottom, in the panel between the gold rings.
	var panel_top := 10.0 * PIXEL
	var panel_length := (TOME_ART.y - 20.0) * PIXEL
	var title := _tome_name(tome)
	var title_size := 22
	while title_size > 12 and Lettering.FACE.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1,
		title_size).x > panel_length - 12.0:
		title_size -= 2
	var name_label := _ink(title, title_size, Color("#f0d282"), true)
	name_label.size = Vector2(panel_length, 26.0)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.rotation_degrees = 90.0
	name_label.position = Vector2(TOME_ART.x * PIXEL * 0.5 + 13.0, panel_top)
	button.add_child(name_label)
	button.pressed.connect(open_tome.bind(tome))
	button.mouse_entered.connect(func() -> void: create_tween().tween_property(button, "position:y",
		at.y - 18.0, 0.1))
	button.mouse_exited.connect(func() -> void: create_tween().tween_property(button, "position:y",
		at.y, 0.1))
	return button


func _school_mask(school: String) -> int:
	for spell_name in SpellData.spells:
		var s: Spell = SpellData.spells[spell_name]
		if s.school == school:
			return s.buttons
	return 0


# ---- the open tome ----

func _build_reading() -> void:
	_reading = Control.new()
	# a point at the middle of the window, which the book and all round it are placed from
	_reading.set_anchors_preset(Control.PRESET_CENTER)
	_reading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reading.visible = false
	add_child(_reading)
	_book = BookArt.new()
	_book.size = Spellbook.FRAME * Spellbook.SCALE
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.position = (-Spellbook.OPEN_MIDDLE * Spellbook.SCALE).floor()
	_reading.add_child(_book)
	_writing = Control.new()
	_writing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(_writing)
	for rect: Rect2 in Spellbook.PAGES:
		var area := Control.new()
		area.position = rect.position * Spellbook.SCALE
		area.size = rect.size * Spellbook.SCALE
		area.clip_contents = true
		area.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_writing.add_child(area)
		_areas.append(area)
		var number := _ink("", 20, Spellbook.SUBTLE)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.position = Vector2(0.0, area.size.y - 40.0)
		number.size = Vector2(area.size.x, 30.0)
		area.add_child(number)
		_numbers.append(number)
	_ribbons = Control.new()
	_ribbons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reading.add_child(_ribbons)
	var options: Array = [["", "All"]] + WORLDS.map(func(b: String) -> Array: return [b,
		str(SurfaceGen.LOOKS[b]["title"]).trim_prefix("The ")])
	var edge := _book.position.x + 845.0
	var first := _book.position.y + 168.0
	for k in options.size():
		_ribbons.add_child(_make_ribbon(options[k][0], options[k][1],
			Vector2(edge, first + k * (RIBBON_SIZE.y + 8.0))))
	for side in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "<" if side < 0 else ">"
		arrow.flat = true
		arrow.focus_mode = Control.FOCUS_NONE
		arrow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		arrow.add_theme_font_override("font", Lettering.PIXEL)
		arrow.add_theme_font_size_override("font_size", 40)
		arrow.add_theme_color_override("font_color", PAGE_COLOR)
		arrow.add_theme_color_override("font_hover_color", Color.WHITE)
		arrow.size = Vector2(44.0, 44.0)
		var page: Rect2 = Spellbook.PAGES[0 if side < 0 else 1]
		var middle := _book.position.x + (page.position.x + page.size.x * 0.5) * Spellbook.SCALE
		arrow.position = Vector2(middle + (-80.0 if side < 0 else 36.0),
			_book.position.y + page.end.y * Spellbook.SCALE - 54.0)
		arrow.pressed.connect(_turn.bind(side))
		_reading.add_child(arrow)


func _make_ribbon(value: String, words: String, at: Vector2) -> Button:
	var ribbon := Button.new()
	ribbon.text = words
	ribbon.name = "Ribbon_" + (value if value != "" else "all")
	ribbon.position = at
	ribbon.size = RIBBON_SIZE
	ribbon.focus_mode = Control.FOCUS_NONE
	ribbon.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ribbon.add_theme_font_override("font", Lettering.PIXEL)
	ribbon.add_theme_font_size_override("font_size", 22)
	ribbon.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	ribbon.add_theme_color_override("font_hover_color", Color.WHITE)
	for state in ["normal", "hover", "pressed"]:
		var cloth := StyleBoxFlat.new()
		cloth.bg_color = Color("#6e1420") if state == "normal" else Color("#8c1c2a")
		cloth.border_color = Color("#2a0a10")
		cloth.border_width_bottom = 3
		cloth.border_width_right = 3
		cloth.set_corner_radius_all(2)
		ribbon.add_theme_stylebox_override(state, cloth)
	ribbon.pressed.connect(func() -> void:
		Sfx.cue("library", "click", null, -8.0)
		_world = value
		_refresh()
		_lift_ribbons())
	return ribbon


## The ribbon of the world chosen sticks further out of the book than the others.
func _lift_ribbons() -> void:
	var chosen := "Ribbon_" + (_world if _world != "" else "all")
	var edge := _book.position.x + 845.0
	for ribbon: Button in _ribbons.get_children():
		ribbon.position.x = edge + (22.0 if ribbon.name == chosen else 0.0)


## Takes a tome down from the shelf and opens it at its first page.
func open_tome(tome: String) -> void:
	Sfx.cue("library", "book_open")
	_tome = tome
	_spread = 0
	_shelf.visible = false
	_reading.visible = true
	_ribbons.visible = tome != CREDITS  # the credits are the same whatever kind of world is counted
	_lift_ribbons()
	_writing.visible = false
	_show_spread()
	_book.play([0, 1, 2, Spellbook.OPEN], func() -> void: _writing.visible = true)


## Puts the tome back on the shelf.
func close_tome() -> void:
	Sfx.cue("library", "book_close")
	_tome = ""
	_reading.visible = false
	_shelf.visible = true


func _turn(by: int) -> void:
	if _tome == "":
		return
	var last := ceili(_pages_of(_tome).size() / 2.0) - 1
	var turned := clampi(_spread + by, 0, last)
	if turned == _spread:
		return
	Sfx.cue("library", "page")
	_spread = turned
	_writing.visible = false
	_book.play(Spellbook.turn_frames(by > 0), func() -> void:
		_show_spread()
		_writing.visible = true)


func _show_spread() -> void:
	var pages := _pages_of(_tome)
	for side in 2:
		var area := _areas[side]
		for child in area.get_children():
			if child != _numbers[side]:
				child.queue_free()
		var index := _spread * 2 + side
		_numbers[side].text = str(index + 1) if index < pages.size() else ""
		if index < pages.size():
			_write_page(area, pages[index])


## One page of the tome: its name, its drawing and what it says if it is known, with the counts in
## the margin; blank and torn if not.
func _write_page(area: Control, page: String) -> void:
	if page.begins_with("credits:"):
		_write_credits(area, int(page.get_slice(":", 1)))
		return
	if page == "chronicle:summary":
		_write_summary(area)
		return
	if page.begins_with("chronicle:match:"):
		_write_match(area, int(page.get_slice(":", 2)))
		return
	if not _known(page):
		var blank := BlankPage.new()
		blank.size = area.size
		blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		area.add_child(blank)
		return
	var column := VBoxContainer.new()
	column.size = area.size
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(column)
	var chant := page.begins_with("chant:")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# a name sits on one line: a size smaller if it would not fit the page, and on two if no size fits
	# (a long chant's name), since a line wider than the page would widen all that is under it
	var fitted := Lettering.size_near(38)
	while fitted > Lettering.GRID and Lettering.FACE.get_string_size(Pages.title_of(page),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x > area.size.x:
		fitted -= Lettering.GRID
	heading.add_child(_ink(Pages.title_of(page), fitted, Spellbook.TEXT_INK, true, true))
	top.add_child(heading)
	column.add_child(top)
	if chant:
		var id := page.trim_prefix("chant:")
		column.add_child(_ink("\"%s\"" % RitualInput.RITUALS[id]["text"], 26, Spellbook.TEXT_INK, false,
			true))
		column.add_child(_ink(Spellbook.ritual_effect(id), 20, Spellbook.SUBTLE, false, true))
	else:
		var spell: Spell = SpellData.spells[page]
		var gesture: String = spell.gesture
		var picture := StrokePreview.new(GestureTemplates.preview_points(gesture),
			GestureTemplates.preview_ground(gesture), 176.0, true)
		column.add_child(picture)
		column.add_child(_ink(spell.effect, 22, Spellbook.TEXT_INK, false, true))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	var rows := [["Found", "pages"], ["Cast", "casts"], ["Won with", "won_with"]]
	if not chant:
		rows.append(["Accuracy", "accuracy"])
	# the counts, with the page's mouse or key at their right, as the spellbook's foot has it
	var figures := VBoxContainer.new()
	figures.add_theme_constant_override("separation", 6)
	figures.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry in rows:
		var row := HBoxContainer.new()
		row.add_child(_ink(entry[0], 20, Spellbook.SUBTLE))
		var count := _ink(_figure(page, entry[1]), 22, Spellbook.HEADING)
		count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)
		figures.add_child(row)
	var corner: Control = (KeyCap.new("Enter") if chant
		else MouseIcon.new(SpellData.spells[page].buttons,
			SpellData.SCHOOL_COLORS[SpellData.spells[page].school]))
	corner.size_flags_vertical = Control.SIZE_SHRINK_END
	var base := HBoxContainer.new()
	base.add_theme_constant_override("separation", 14)
	base.add_child(figures)
	base.add_child(corner)
	column.add_child(base)
	var foot := Control.new()  # room above the page number
	foot.custom_minimum_size = Vector2(0.0, 40.0)
	column.add_child(foot)


## One page of the credits: names under their headings, or, past the names, a page of license
## notices that is scrolled with the wheel.
func _write_credits(area: Control, index: int) -> void:
	var column := VBoxContainer.new()
	column.size = area.size
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(column)
	if index < Credits.PAGES.size():
		for section: Array in Credits.PAGES[index]:
			column.add_child(_ink(section[0], Lettering.size_near(38), Spellbook.TEXT_INK, true))
			for line: String in section[1]:
				column.add_child(_ink(line, 19, Spellbook.SUBTLE, false, true))
		return
	var notice: Array = Credits.notices()[index - Credits.PAGES.size()]
	column.add_child(_ink(notice[0], Lettering.size_near(38), Spellbook.TEXT_INK, true))
	var text := RichTextLabel.new()
	text.custom_minimum_size = Vector2(0.0, area.size.y - 120.0)
	text.add_theme_font_override("normal_font", Lettering.PIXEL)
	text.add_theme_font_size_override("normal_font_size", 16)
	text.add_theme_color_override("default_color", Spellbook.TEXT_INK)
	text.add_text(notice[1])
	column.add_child(text)


## One match of the Chronicle: how it ended, when, where it went and what was done, with the damage
## dealt and taken drawn out over its length.
func _write_match(area: Control, index: int) -> void:
	var told := Library.history(_world)
	if index >= told.size():
		return
	var m: Dictionary = told[index]
	var won := int(m.get("place", 0)) == 1
	var column := VBoxContainer.new()
	column.size = area.size
	column.add_theme_constant_override("separation", 5)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(column)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	heading.add_child(_ink("Victory" if won else "Eliminated", Lettering.size_near(40),
		Spellbook.HEADING if won else Spellbook.TEXT_INK, true))
	column.add_child(heading)
	var online := " with friends" if bool(m.get("online", false)) else ""
	column.add_child(_ink("%s of %d%s, %s" % [_ordinal(int(m.get("place", 0))), int(m.get("field", 0)),
		online, _date(int(m.get("when", 0)))], 20, Spellbook.SUBTLE, false, true))
	# each world of the match, where it began (as a share of the whole) and what it is called
	var sections: Array = []
	var total := maxf(float(m.get("seconds", 0)), 1.0)
	for stage: Array in m.get("stages", []):
		var biome := str(stage[0])
		var title := (str(SurfaceGen.LOOKS[biome]["title"]).trim_prefix("The ")
			if SurfaceGen.LOOKS.has(biome) else biome)
		sections.append([title, clampf(float(stage[1]) / total, 0.0, 1.0)])
	var trace := MatchTrace.new(m.get("dealt_line", []), m.get("taken_line", []), sections)
	trace.custom_minimum_size = Vector2(0.0, 120.0)
	column.add_child(trace)
	var favorite := ""
	for entry: Array in m.get("favourites", []):
		favorite = "%s, %d" % [entry[0], int(entry[1])]
		break
	var rows := [
		["Time survived", _clock(int(m.get("seconds", 0)))],
		["Kills", str(int(m.get("kills", 0)))],
		["Damage dealt", str(int(m.get("dealt", 0)))],
		["Damage taken", str(int(m.get("taken", 0)))],
		["Spells cast", str(int(m.get("casts", 0)))],
		["Accuracy", "%d%%" % roundi(float(m.get("accuracy", 0.0)) * 100.0)],
		["Pages held", str(int(m.get("pages", 0)))],
	]
	if favorite != "":
		rows.append(["Favorite", favorite])
	for entry in rows:
		var row := HBoxContainer.new()
		row.add_child(_ink(entry[0], 19, Spellbook.SUBTLE))
		var value := _ink(entry[1], 20, Spellbook.HEADING)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		column.add_child(row)


## A time as minutes and seconds.
static func _clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func _ordinal(n: int) -> String:
	var tail: String = "th" if (n % 100) in [11, 12, 13] else {1: "st", 2: "nd", 3: "rd"}.get(n % 10,
		"th")
	return "%d%s" % [n, tail]


## The day by the player's own clock, not UTC's. (The engine has only the zone's offset as it is
## today, so a match within an hour of midnight on the other side of a clock change is a day out.)
static func _date(unix: int) -> String:
	var bias: int = Time.get_time_zone_from_system()["bias"]  # minutes
	var d := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d" % [d["day"], months[int(d["month"]) - 1], d["year"]]


## One count in a page's margin: a number, or for accuracy the average as a percentage ("-" before
## any cast could be judged).
func _figure(page: String, table: String) -> String:
	if table == "accuracy":
		var average := Library.average_accuracy(page)
		return "-" if average < 0.0 else "%d%%" % roundi(average * 100.0)
	return str(int(_data[table].get(page, 0)))


## A label in the small hand, or with `title` in the heading hand.
func _ink(text: String, size: int, color: Color, title := false, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Lettering.FACE if title else Lettering.PIXEL)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
