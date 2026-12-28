class_name SpellStrip
extends Control

## Compact HUD strip showing every spell and chant the player currently holds.
## Reuses MouseIcon for school button combos and GestureTemplates.preview_points in the school's
## color for drawn spells; chants show their name. Wraps cleanly onto additional rows when full.
## Supports layouts "A", "B", and "C" so the owner can compare placement screenshots.

const GRID_COLS := 4
const H_GAP := 10.0
const CHIP_W := 96.0
const CHIP_H := 48.0
const ROW_W := float(GRID_COLS) * CHIP_W + float(GRID_COLS - 1) * H_GAP
const GESTURE_SIZE := 26.0
const CARD_TEX: Texture2D = preload("res://art/ui/spell_card.png")
const SCHOOLS := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood"]
## Draft one-word chant labels for the compact HUD strip (full names stay in the spellbook).
const CHANT_SHORT := {
	"minimap": "Map",
	"insight": "Insight",
	"boundless": "Wellspring",
	"double_jump": "Skystep",
	"rift": "Rift",
	"haste": "Haste",
	"deep_breath": "Breath",
	"dowsing": "Dowsing",
	"scrying_eye": "Scrying",
	"darkvision": "Darkvision",
	"mending": "Mending",
	"rest": "Rest",
	"recovery": "Recovery",
	"stitch": "Needle",
	"gamble": "Gamble",
	"long_rest": "Sleep",
	"second_chance": "Revive",
	"restoration": "Restore",
}

var player: Wizard
var stamina_bar: HudBar
var placement := "A"
var _last_version := -1
var _last_ledger_id := -1

var _flow: GridContainer
var _count_label: Label
var _cap_line: ColorRect
var _over_boxes: Array[Control] = []
var _over_base: Array[Vector2] = []
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flow = GridContainer.new()
	_flow.columns = GRID_COLS
	_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flow.add_theme_constant_override("h_separation", int(H_GAP))
	_flow.add_theme_constant_override("v_separation", 10)
	add_child(_flow)
	_count_label = Label.new()
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.add_theme_font_override("font", Lettering.PIXEL)
	_count_label.add_theme_font_size_override("font_size", 16)
	_count_label.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.08))
	_count_label.add_theme_constant_override("outline_size", 4)
	add_child(_count_label)
	# Subtle horizontal rule directly beneath the second row (8 spells = SOFT_CAP).
	_cap_line = ColorRect.new()
	_cap_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap_line.color = Color("#b88f72", 0.55)
	_cap_line.size = Vector2(ROW_W, 2.0)
	add_child(_cap_line)
	get_viewport().size_changed.connect(func() -> void: apply_layout(placement))
	apply_layout(placement)


func _process(delta: float) -> void:
	_t += delta
	if player == null or player.ledger == null:
		visible = false
		return
	var ledger := player.ledger
	if ledger.everything:
		visible = false
		return
	visible = true
	var lid := ledger.get_instance_id()
	if lid != _last_ledger_id or ledger.version != _last_version:
		_last_ledger_id = lid
		_last_version = ledger.version
		_rebuild(ledger)
	_animate_overload(SpellbookCap.over_cap(ledger))


## Rattles and pulses the counter & excess boxes when holding more than SOFT_CAP unique spells.
func _animate_overload(over: int) -> void:
	if over <= 0:
		_count_label.modulate.a = 1.0
		return
	var strength := clampf(float(over) / 8.0, 0.2, 1.0)
	var pulse := 0.55 + 0.45 * sin(_t * (4.0 + strength * 7.0))
	_count_label.modulate.a = 0.6 + 0.4 * pulse
	for i in _over_boxes.size():
		var box := _over_boxes[i]
		if not is_instance_valid(box):
			continue
		var jitter := Vector2(
			sin(_t * 37.0 + float(i) * 2.1),
			cos(_t * 43.0 + float(i) * 3.3)) * (0.9 + strength * 2.2)
		var card := box.get_node_or_null("Card") as CanvasItem
		if card != null:
			card.modulate = Color.WHITE.lerp(Color("#ffb0a8"), 0.25 + 0.35 * pulse)
		box.position = _over_base[i] + jitter


## Positions the spell strip (and StaminaBar for layout B).
## "A": StaminaBar top-left, strip directly underneath.
## "B": StaminaBar bottom-center, strip beside it wrapping upward.
## "C": StaminaBar top-left, strip along bottom-center full width.
func apply_layout(mode: String) -> void:
	placement = mode
	var view := get_viewport().get_visible_rect().size
	if view.x < 10.0:
		view = Vector2(1280.0, 720.0)
	match mode:
		"A":
			_place_stamina(20.0, 18.0, ROW_W)
			position = Vector2(20.0, 68.0)
			size = Vector2(ROW_W, 260.0)
			_flow.position = Vector2(0.0, 22.0)
			_flow.size = Vector2(ROW_W, 238.0)
			_count_label.position = Vector2(0.0, 0.0)
		"B":
			var bar_w := 300.0
			var strip_w := minf(view.x - bar_w - 60.0, 820.0)
			var total_w := bar_w + 16.0 + strip_w
			var start_x := (view.x - total_w) * 0.5
			_place_stamina(start_x, view.y - 56.0, bar_w)
			position = Vector2(start_x + bar_w + 16.0, view.y - 160.0)
			size = Vector2(strip_w, 148.0)
			_flow.position = Vector2(0.0, 22.0)
			_flow.size = Vector2(strip_w, 126.0)
			_count_label.position = Vector2(0.0, 0.0)
		_:
			_place_stamina(20.0, 18.0, 380.0)
			var strip_w := maxf(320.0, view.x - 160.0)
			position = Vector2((view.x - strip_w) * 0.5, view.y - 126.0)
			size = Vector2(strip_w, 114.0)
			_flow.position = Vector2(0.0, 22.0)
			_flow.size = Vector2(strip_w, 92.0)
			_count_label.position = Vector2(strip_w * 0.5 - 32.0, 0.0)
	_anchor_bottom_up()


func _anchor_bottom_up() -> void:
	if placement == "A" or _flow == null:
		return
	var need_h := _flow.get_combined_minimum_size().y
	var view := get_viewport().get_visible_rect().size
	if view.y < 10.0:
		view = Vector2(1280.0, 720.0)
	var bottom_y := view.y - 14.0
	_flow.size.y = maxf(CHIP_H, need_h)
	_flow.position.y = size.y - _flow.size.y
	position.y = bottom_y - size.y
	_count_label.position.y = maxf(0.0, _flow.position.y - 22.0)


func _place_stamina(x: float, y: float, w: float) -> void:
	if stamina_bar == null:
		return
	stamina_bar.position = Vector2(x, y)
	stamina_bar.size = Vector2(w, 40.0)


func _rebuild(ledger: Ledger) -> void:
	for child in _flow.get_children():
		child.free()
	_over_boxes.clear()
	_over_base.clear()
	var count := SpellbookCap.unique_count(ledger)
	_count_label.text = "%d/%d" % [count, Ledger.SOFT_CAP]
	var over := SpellbookCap.over_cap(ledger)
	_count_label.add_theme_color_override("font_color",
		Color("#ff5a52") if over > 0 else Color("#f0e4c8"))
	if _cap_line != null:
		var cap_rows := ceili(float(Ledger.SOFT_CAP) / float(GRID_COLS))
		_cap_line.color = Color("#ff5a52", 0.72) if over > 0 else Color("#c9a982", 0.45)
		_cap_line.position = Vector2(0.0,
			_flow.position.y + CHIP_H * float(cap_rows) + 10.0 * float(cap_rows - 1) + 4.0)
		_cap_line.size = Vector2(ROW_W, 2.0)
		_cap_line.visible = count > Ledger.SOFT_CAP - GRID_COLS
	var items: Array[Control] = []
	# Group drawn spells by school order, then chants.
	for school in SCHOOLS:
		for page: String in ledger.pages:
			if SpellData.spells.has(page) and SpellData.spells[page].school == school:
				items.append(_spell_chip(page))
	for page: String in ledger.pages:
		if page.begins_with("chant:"):
			items.append(_chant_chip(page.trim_prefix("chant:")))
	for i in items.size():
		_flow.add_child(items[i])
	_anchor_bottom_up()
	# Record resting grid coordinates after layout so excess boxes can rattle cleanly in place.
	call_deferred(&"_capture_over_boxes", over)


func _capture_over_boxes(over: int) -> void:
	_over_boxes.clear()
	_over_base.clear()
	if over <= 0:
		return
	var total := _flow.get_child_count()
	var first_over := maxi(0, total - over)
	for i in range(first_over, total):
		var box := _flow.get_child(i) as Control
		if box != null:
			_over_boxes.append(box)
			_over_base.append(box.position)


func _wrap_box(content: Control) -> Control:
	var outer := PanelContainer.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.custom_minimum_size = Vector2(CHIP_W, CHIP_H)
	outer.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var card := TextureRect.new()
	card.name = "Card"
	card.texture = CARD_TEX
	card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	card.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_child(card)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.add_child(content)
	outer.add_child(margin)
	return outer


func _spell_chip(spell_name: String) -> Control:
	var s: Spell = SpellData.spells[spell_name]
	var color: Color = SpellData.SCHOOL_COLORS.get(s.school, Color.WHITE)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var mouse := MouseIcon.new(s.buttons, color, 0.65)
	mouse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mouse)
	var icon_color := color.darkened(0.35) if color.get_luminance() > 0.55 else color.darkened(0.1)
	var glyph := CompactGesture.new(GestureTemplates.preview_points(s.gesture), icon_color,
		GESTURE_SIZE)
	glyph.custom_minimum_size = Vector2(GESTURE_SIZE, GESTURE_SIZE)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	return _wrap_box(row)


func _chant_chip(ritual_id: String) -> Control:
	var name_str: String = String(CHANT_SHORT.get(ritual_id, RitualInput.RITUALS[ritual_id]["name"]))
	var label := Label.new()
	label.text = name_str
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Spellbook.TEXT_FACE)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Spellbook.INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return _wrap_box(label)


## Static compact gesture glyph drawn from GestureTemplates.preview_points in the school's color.
class CompactGesture extends Control:
	var _points := PackedVector2Array()
	var _color := Color.WHITE

	func _init(pts: PackedVector2Array, color: Color, side: float) -> void:
		_points = pts
		_color = color
		custom_minimum_size = Vector2.ONE * side
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if _points.size() < 2:
			return
		var bounds := GestureTemplates.bounds(_points)
		var extent := maxf(maxf(bounds.size.x, bounds.size.y), 1.0)
		var mid := bounds.get_center()
		var room := minf(size.x, size.y) - 4.0
		var scale_to := room / extent
		var center := size * 0.5
		var drawn := PackedVector2Array()
		for p in _points:
			drawn.append((p - mid) * scale_to + center)
		# Dark ink under-stroke so glowing runes read over bright biomes.
		draw_polyline(drawn, Color(0.04, 0.02, 0.06, 0.72), 4.2, true)
		# Soft outer school bloom + crisp bright core.
		draw_polyline(drawn, Color(_color.r, _color.g, _color.b, 0.4), 3.4, true)
		draw_polyline(drawn, _color.lightened(0.25), 1.8, true)
		draw_circle(drawn[0], 2.2, Color(0.04, 0.02, 0.06, 0.7))
		draw_circle(drawn[0], 1.6, _color.lightened(0.35))
