class_name LikenessPanel
extends CanvasLayer

## The wizard maker, opened in the waiting room by the words at the glowing spot on the hill: a
## wizard is made of parts, and each is chosen here (see PartsLook).
## Docked compactly on the left edge so the real wizard stays visible in the center of the screen
## while you try out parts, colors, and casts.
## What is chosen is put on the wizard at once, kept for next time (see GameSettings) and told to
## everyone else in the game.

signal closed

const MAGIC_SHADER := preload("res://scripts/fx/magic_ramp.gdshader")
const BODY_SHADER := preload("res://scripts/fx/wizard_body.gdshader")

const TABS := ["skin", "hair", "beard", "outfit", "hat", "weapon", "extra", "voice", "favorites"]
const TAB_TITLES := {
	"skin": "Skin", "hair": "Hair", "beard": "Beard",
	"outfit": "Outfit", "hat": "Hat", "weapon": "Weapon", "extra": "Extras", "voice": "Voice",
	"favorites": "Saved",
}
## Color swatch rows shown under the grid on each tab. (Beard shares hair_color: PartsLook.tied.)
const TAB_COLORS := {
	"skin": [],
	"hair": ["hair_color"],
	"beard": ["hair_color"],
	"outfit": ["color", "trim", "boots"],
	"hat": ["hat_color"],
	"weapon": [],
	"extra": [],
	"voice": [],
	"favorites": [],
}
const MAX_FAVORITES := 12
## Which part slots compose the live thumbnail for each tab.
const TAB_SLOTS := {
	"skin": ["head"],
	"hair": ["hair_back", "head", "hair_front"],
	"beard": ["head", "beard"],
	"outfit": [
		"far_sleeve", "far_arm", "far_cuff", "far_leg", "far_bare_leg", "far_boot",
		"back_coat", "back_trim", "torso_skin", "torso", "near_leg", "near_bare_leg",
		"near_boot", "front_coat", "belt", "body_trim", "near_sleeve", "near_arm", "near_cuff",
	],
	"hat": ["head", "hat", "hat_trim"],
	"weapon": ["weapon", "magic"],
	"extra": ["head", "torso", "extra", "extra_skin"],
}
## What each value is called to the person choosing.
const NAMES := {
	"coat": "Coat", "robe": "Robe", "tunic": "Tunic", "cloak": "Cloak", "rags": "Rags",
		"gothic": "Gothic coat", "armored": "Armor",
	"vest": "Vest", "pelt": "Pelt", "sash": "Sash", "toga": "Toga", "vampire": "Vampire cape",
		"tuxedo": "Tuxedo", "waistcoat": "Waistcoat", "trench": "Trench coat", "doublet": "Doublet",
		"alchemist": "Alchemist's apron", "habit": "Monk's habit", "desert": "Desert wrap",
		"parka": "Fur parka", "plague_coat": "Plague coat", "witch_dress": "Witch dress",
			"druid": "Leaf tunic", "shaman": "Shaman's garb",
		"slicked": "Slicked back", "pompadour": "Pompadour", "undercut": "Undercut", "bangs": "Bangs",
			"curls": "Curls", "afro": "Afro", "dreadlocks": "Dreadlocks", "topknot": "Topknot",
			"space_buns": "Space buns", "braid_long": "Long braid",
		"pencil": "Pencil mustache", "van_dyke": "Van Dyke", "mutton_chops": "Mutton chops",
			"dwarf": "Braided beard",
		"top_hat": "Top hat", "bowler": "Bowler", "fez": "Fez", "bard_cap": "Feathered cap",
			"tricorn": "Tricorn", "jester": "Jester cap", "plague_mask": "Plague mask",
			"antlers": "Antlers", "headdress": "Feather headdress", "devil_horns": "Devil horns",
			"ram_horns": "Ram horns", "halo": "Halo",
		"classic_wand": "Magic wand", "cane": "Cane", "athame": "Athame", "rapier": "Rapier",
			"scythe": "Scythe", "ankh": "Ankh", "tarot_fan": "Tarot cards", "skull_hand": "Skull",
			"broom": "Broom", "trident": "Trident", "lightsaber": "Lightsaber",
			"censer": "Censer", "bare_hands": "Bare hands", "candelabra": "Candle",
			"bone_flute": "Bone flute",
		"glasses": "Glasses", "goggles": "Goggles", "eyepatch": "Eyepatch", "blindfold": "Blindfold",
			"monocle": "Monocle", "scar": "Scar", "third_eye": "Third eye",
			"amulet": "Amulet", "pipe": "Pipe", "elf_ears": "Elf ears",
	"none": "None", "short": "Short", "long": "Long", "ponytail": "Ponytail", "bun": "Bun",
		"goatee": "Goatee", "mohawk": "Mohawk", "braids": "Braid", "balding": "Balding", "wild": "Wild",
	"handlebar": "Handlebar", "stubble": "Stubble",
	"pointy": "Pointed hat", "wide": "Witch hat", "hood": "Hood", "circlet": "Circlet",
		"horned": "Horned helm", "skull": "Skull crown", "laurel": "Laurel", "turban": "Turban",
		"mushroom": "Mushroom cap", "crown": "Crown",
	"voice_1": "Man 1", "voice_3": "Man 2", "voice_4": "Woman 1", "voice_5": "Woman 2",
	"staff_orb": "Orb staff", "staff_crystal": "Crystal staff", "staff_branch": "Branch staff",
		"wand": "Wand", "scepter": "Scepter",
	"gown": "Gown", "bodice": "Bodice", "bob": "Bob", "pigtails": "Pigtails", "wavy": "Wavy",
		"updo": "Updo", "tonsure": "Tonsure", "tiara": "Tiara", "flower_crown": "Flower crown",
		"headscarf": "Headscarf", "staff_flower": "Flower staff",
	"staff_skull": "Skull staff",
		"crook": "Crook", "book": "Spellbook", "orb_hand": "Orb",
}
## The color shown beside a value that is a color (the middle shade of the parts' own).
const SWATCHES := {
	"pale": "#f0cdbc", "light": "#c99870", "tan": "#9c6438", "brown": "#624430", "deep": "#4c2c1c",
		"violet": "#9a68e0", "silver": "#b8c0d0", "frost": "#c4e8f8",
	"fair": "#d8aa8a", "olive": "#a88050", "bronze": "#80502a", "ebony": "#36201a", "blue": "#3f60c8",
		"purple": "#7e58b6", "crimson": "#b02a3a", "emerald": "#34b070",
	"charcoal": "#4a4a60", "ivory": "#d6cdb4", "rose": "#d0607e", "lavender": "#a688d6",
		"gold": "#f0c040", "teal": "#2a9ca0", "rust": "#b85a2c", "white": "#d4cecd",
	"gray": "#86848f", "black": "#30303c", "auburn": "#9a3e26", "blonde": "#d8b868",
		"ginger": "#cc6a2e", "chestnut": "#7a4630", "midnight": "#38447c", "orc": "#667e3e",
	"zombie": "#7c8a6c", "duergar": "#78748c", "vampire": "#bcc6da", "frostborn": "#86b2d6",
		"infernal": "#a03a38", "spectral": "#6ee0d0", "bone": "#f1ecde",
	"ember": "#ff8a30", "aqua": "#60e8d8", "umber": "#76502f", "fawn": "#c29a64",
}
## Boots are colored apart from the cloth and the hair, and share some of their names ("brown",
## "black"), so they have squares of their own. (Trim is colored like the cloth.)
const BOOT_SWATCHES := {"brown": "#4b2c18", "black": "#2c2c36", "tan": "#a06e3c", "gray": "#6e6e7c",
	"red": "#8a2e3a", "green": "#466a3c"}
const TITLES := {"skin": "Skin", "outfit": "Outfit", "color": "Outfit color", "trim": "Trim",
	"hair": "Hair", "hair_color": "Hair color", "beard": "Beard", "hat": "Hat",
	"hat_color": "Hat color", "boots": "Boots", "weapon": "Weapon", "voice": "Voice"}

const CELL_SIZE := Vector2(110.0, 90.0)
const THUMB_SIZE := Vector2(96.0, 62.0)
const DYE_STRIP := [
	"#4a121b", "#7a1925", "#a6262f", "#c9413a", "#b55429", "#c97430",
	"#8c5a2b", "#a9845c", "#997a28", "#c99d3b", "#e0be68", "#687a30",
	"#2a5738", "#2a734a", "#4f9159", "#1e525c", "#236b73", "#368d94",
	"#223866", "#2f4f8f", "#4f6eb0", "#3d2861", "#5e3782", "#8d72ab",
	"#702b54", "#a84d6c", "#d4cbb8", "#7d7a82", "#454552", "#1e1c24",
]
const DYE_W := 13
const DYE_H := 26.0
const INK := Color("#f0e6d0")
const DIM := Color("#a89cc0")
const EDGE := Color(0.36, 0.26, 0.5)
const MIRROR_GLOW := Color("#7fe8cc")
const CELL_BG := Color(0.06, 0.04, 0.10, 0.94)
const CELL_BG_ON := Color(0.14, 0.10, 0.22, 0.98)

var wizard: Wizard  # the one the person plays, which wears what is chosen
var _plate: PanelContainer
var _active_tab := "hair"
var _tab_buttons: Dictionary = {}  # tab id -> Button
var _grid_scroll: ScrollContainer
var _grid_host: VBoxContainer
var _colors_host: VBoxContainer
var _slots_by_name: Dictionary = {}
var _magic_mat: ShaderMaterial
var _thumb_mats: Dictionary = {}  # "option:value" -> cached ShaderMaterial


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	for slot: Dictionary in PartFrames.manifest()["slots"]:
		_slots_by_name[slot["name"]] = slot
	_build_magic_material()

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(side)

	_plate = PanelContainer.new()
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if ThemeDB.get_project_theme().has_stylebox("panel", "Plate"):
		var skin: StyleBox = ThemeDB.get_project_theme().get_stylebox("panel", "Plate").duplicate()
		skin.set_content_margin_all(14.0)
		_plate.add_theme_stylebox_override("panel", skin)
	else:
		_plate.add_theme_stylebox_override("panel",
			_box(Color(0.08, 0.05, 0.13, 0.96), Lettering.GOLD, 3, 12))
	side.add_child(_plate)

	var inner := PanelContainer.new()
	inner.add_theme_stylebox_override("panel",
		_box(Color(0, 0, 0, 0), Color(Lettering.GOLD, 0.30), 1, 8))
	_plate.add_child(inner)

	var page := VBoxContainer.new()
	page.custom_minimum_size = Vector2(440.0, 500.0)
	page.add_theme_constant_override("separation", 8)
	inner.add_child(page)
	page.add_child(_title())
	page.add_child(_make_tabs())
	page.add_child(_rule())

	_grid_scroll = ScrollContainer.new()
	_grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	page.add_child(_grid_scroll)

	_grid_host = VBoxContainer.new()
	_grid_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_host.add_theme_constant_override("separation", 8)
	_grid_scroll.add_child(_grid_host)

	_colors_host = VBoxContainer.new()
	_colors_host.add_theme_constant_override("separation", 6)
	page.add_child(_colors_host)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.add_child(_button("Random", _randomize))
	buttons.add_child(_button("Done", close))
	page.add_child(buttons)

	_select_tab(_active_tab)


func _build_magic_material() -> void:
	_magic_mat = ShaderMaterial.new()
	_magic_mat.shader = MAGIC_SHADER
	var color: Color = SpellData.SCHOOL_COLORS["Fire"]
	_magic_mat.set_shader_parameter("dark", color.darkened(0.55))
	_magic_mat.set_shader_parameter("mid", color)
	_magic_mat.set_shader_parameter("bright", color.lightened(0.35))
	_magic_mat.set_shader_parameter("core", color.lightened(0.75))


func _box(fill: Color, edge: Color, width: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_content_margin_all(margin)
	return box


func _title() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var label := Label.new()
	label.text = "Magic Mirror"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Lettering.FACE)
	label.add_theme_font_size_override("font_size", Lettering.size_near(44))
	label.add_theme_color_override("font_color", Color(0.9, 0.8, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0.18, 0.65, 0.58, 0.5))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	column.add_child(label)
	var flourish := Control.new()
	flourish.custom_minimum_size = Vector2(0.0, 10.0)
	flourish.draw.connect(func() -> void:
		var middle := flourish.size.x * 0.5
		var y := flourish.size.y * 0.5
		flourish.draw_line(Vector2(0.0, y), Vector2(middle - 12.0, y), Color(MIRROR_GLOW, 0.45), 2.0)
		flourish.draw_line(Vector2(middle + 12.0, y), Vector2(flourish.size.x, y),
			Color(MIRROR_GLOW, 0.45), 2.0)
		flourish.draw_colored_polygon(PackedVector2Array([Vector2(middle - 5.0, y),
			Vector2(middle, y - 4.0), Vector2(middle + 5.0, y), Vector2(middle, y + 4.0)]),
			Color(MIRROR_GLOW, 0.8)))
	column.add_child(flourish)
	return column


func _rule() -> Control:
	var line := ColorRect.new()
	line.color = Color(EDGE, 0.55)
	line.custom_minimum_size = Vector2(0.0, 1.0)
	return line


func _caption(text: String, color := DIM, font_size := 18) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Lettering.PIXEL)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func plate_rect() -> Rect2:
	return _plate.get_global_rect()


func close() -> void:
	Sfx.cue("likeness_panel", "click")
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = &"Choice"
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button


func _make_tabs() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	for tab: String in TABS:
		var btn := Button.new()
		btn.text = TAB_TITLES[tab]
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_override("font", Lettering.PIXEL)
		btn.add_theme_font_size_override("font_size", 18)
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.pressed.connect(_select_tab.bind(tab))
		bar.add_child(btn)
		_tab_buttons[tab] = btn
	return bar


func _paint_tabs() -> void:
	for tab: String in _tab_buttons:
		var btn: Button = _tab_buttons[tab]
		var on := tab == _active_tab
		for state in ["normal", "hover", "pressed", "focus"]:
			var fill := Color(0.14, 0.11, 0.22, 0.98) if on else (
				Color(0.11, 0.08, 0.18, 0.95) if state == "hover" else Color(0.06, 0.04, 0.10, 0.90))
			var edge := MIRROR_GLOW if on else (Color(0.72, 0.62, 0.92) if state == "hover" else EDGE)
			var box := _box(fill, edge, 2 if on else 1, 4)
			btn.add_theme_stylebox_override(state, box)
		btn.add_theme_color_override("font_color", Color(0.95, 1.0, 0.98) if on else DIM)


func _select_tab(tab: String) -> void:
	_active_tab = tab
	_paint_tabs()
	_rebuild_tab()
	_grid_scroll.scroll_vertical = 0


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _rebuild_tab() -> void:
	_clear(_grid_host)
	_clear(_colors_host)
	var config := PartsLook.decode(_current())

	if _active_tab == "voice":
		_build_voice_list(config)
		return
	if _active_tab == "favorites":
		_build_favorites_list()
		return

	var options: Array = PartsLook.options_of_all()[_active_tab]
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_grid_host.add_child(grid)

	for value: String in options:
		grid.add_child(_make_cell(_active_tab, value, config, value == config[_active_tab]))

	var color_opts: Array = TAB_COLORS[_active_tab]
	if not color_opts.is_empty():
		var visible_any := false
		for opt: String in color_opts:
			if opt == "hat_color" and PartsLook.HAT_NO_COLOR.has(config["hat"]):
				continue
			if not visible_any:
				_colors_host.add_child(_rule())
				visible_any = true
			_colors_host.add_child(_make_squares(opt, TITLES[opt], config))


func _build_voice_list(config: Dictionary) -> void:
	var note := _caption("Click a voice to hear it", DIM, 17)
	_grid_host.add_child(note)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	_grid_host.add_child(list)
	for value: String in PartsLook.options_of_all()["voice"]:
		var on: bool = value == config["voice"]
		var btn := Button.new()
		btn.text = NAMES.get(value, value.capitalize())
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0.0, 44.0)
		btn.add_theme_font_override("font", Lettering.PIXEL)
		btn.add_theme_font_size_override("font_size", 22)
		for state in ["normal", "hover", "pressed", "focus"]:
			var fill := CELL_BG_ON if on else (
				Color(0.11, 0.08, 0.18, 0.96) if state == "hover" else CELL_BG)
			var edge := Lettering.GOLD if on else (Color(0.72, 0.62, 0.92) if state == "hover" else EDGE)
			btn.add_theme_stylebox_override(state, _box(fill, edge, 2 if on else 1, 8))
		btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80) if on else INK)
		btn.pressed.connect(_choose.bind("voice", value))
		list.add_child(btn)


## One clickable thumbnail cell in the visual grid, showing the real pixel-art part layers.
func _make_cell(option: String, value: String, base_config: Dictionary, chosen: bool) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = CELL_SIZE
	for state in ["normal", "hover", "pressed", "focus"]:
		var fill := CELL_BG_ON if chosen else (
			Color(0.11, 0.08, 0.18, 0.96) if state == "hover" else CELL_BG)
		var edge := Lettering.GOLD if chosen else (
			Color(0.784, 0.659, 1.0) if state == "hover" else Color(EDGE, 0.75))
		btn.add_theme_stylebox_override(state, _box(fill, edge, 2 if chosen else 1, 4))
	btn.pressed.connect(_choose.bind(option, value))

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 2)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(box)

	var preview_cfg := base_config.duplicate()
	preview_cfg[option] = value
	if option == "beard" or option == "hair":
		preview_cfg["beard_color"] = preview_cfg["hair_color"]

	var holder := Control.new()
	holder.custom_minimum_size = THUMB_SIZE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)

	_fill_thumb(holder, option, value, preview_cfg)

	var label := Label.new()
	label.text = _display_name(option, value)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", Lettering.PIXEL)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72) if chosen else INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	return btn


func _display_name(option: String, value: String) -> String:
	if option == "skin" and value == "vampire":
		return "Vampire"
	return NAMES.get(value, value.capitalize())


func _fill_thumb(holder: Control, option: String, _value: String, config: Dictionary) -> void:
	# Centers measured from idle frame 0 (feet-relative coords, OFFSET = (0, -68)).
	var focus := Vector2(0.0, -60.5)
	var zoom := 2.0
	match option:
		"skin":
			focus = Vector2(1.0, -60.5)
			zoom = 3.0
		"hair":
			focus = Vector2(0.0, -60.0)
			zoom = 2.0
		"beard":
			focus = Vector2(2.0, -56.0)
			zoom = 2.0
		"hat":
			focus = Vector2(0.0, -68.0)
			zoom = 2.0
		"extra":
			focus = Vector2(1.5, -56.5)
			zoom = 2.2
		"outfit":
			focus = Vector2(0.0, -28.0)
			zoom = 1.0
		"weapon":
			focus = Vector2(14.0, -32.0)
			zoom = 1.0
		"favorites":
			focus = Vector2(0.0, -36.0)
			zoom = 0.85

	var root := Node2D.new()
	root.position = THUMB_SIZE * 0.5 - focus * zoom
	root.scale = Vector2.ONE * zoom
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.add_child(root)

	var anim := "idle"
	var frame_idx := 0

	var slot_names: Array = []
	if option == "favorites":
		var magic_slot: String = PartFrames.manifest()["magic"]["slot"]
		for s: Dictionary in PartFrames.manifest()["slots"]:
			if s["name"] != magic_slot:
				slot_names.append(s["name"])
	else:
		slot_names = TAB_SLOTS[option]
	var used_box := Rect2()
	var has_box := false
	for sname: String in slot_names:
		if not _slots_by_name.has(sname):
			continue
		var slot: Dictionary = _slots_by_name[sname]
		var path := PartFrames.layer_path(slot, config)
		if path == "":
			continue
		var sf: SpriteFrames = load(path)
		if sf == null or not sf.has_animation(anim) or sf.get_frame_count(anim) == 0:
			continue
		var tex: Texture2D = sf.get_frame_texture(anim, mini(frame_idx, sf.get_frame_count(anim) - 1))
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = true
		sp.offset = PartFrames.OFFSET
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if sname == "magic":
			sp.material = _magic_mat
		else:
			var pal := PartFrames.slot_palette(sname, config)
			if pal.size() == 4:
				sp.material = _thumb_palette_mat(sname, pal)
		root.add_child(sp)
		if option == "weapon" and tex != null:
			var img := tex.get_image()
			if img != null:
				var r := img.get_used_rect()
				if r.size.x > 0 and r.size.y > 0:
					var top_left := PartFrames.OFFSET - tex.get_size() * 0.5
					var margin_pos := ((tex as AtlasTexture).margin.position
						if tex is AtlasTexture else Vector2.ZERO)
					var world_r := Rect2(top_left + margin_pos + Vector2(r.position), Vector2(r.size))
					used_box = world_r if not has_box else used_box.merge(world_r)
					has_box = true

	if option == "weapon" and has_box:
		focus = used_box.get_center()
		var pad := Vector2(10.0, 10.0)
		var fit_x := THUMB_SIZE.x / maxf(used_box.size.x + pad.x, 16.0)
		var fit_y := THUMB_SIZE.y / maxf(used_box.size.y + pad.y, 16.0)
		zoom = clampf(minf(fit_x, fit_y), 0.75, 2.2)
		root.scale = Vector2.ONE * zoom
		root.position = THUMB_SIZE * 0.5 - focus * zoom


func _thumb_palette_mat(sname: String, pal: Array[Color]) -> ShaderMaterial:
	var key := "%s:%s:%s:%s:%s" % [sname, pal[0].to_html(false), pal[1].to_html(false),
		pal[2].to_html(false), pal[3].to_html(false)]
	if _thumb_mats.has(key):
		return _thumb_mats[key]
	var mat := ShaderMaterial.new()
	mat.shader = BODY_SHADER
	mat.set_shader_parameter("use_palette", true)
	mat.set_shader_parameter("pal_0", pal[0])
	mat.set_shader_parameter("pal_1", pal[1])
	mat.set_shader_parameter("pal_2", pal[2])
	mat.set_shader_parameter("pal_3", pal[3])
	_thumb_mats[key] = mat
	return mat


func _make_squares(option: String, title: String, config: Dictionary) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.add_child(_caption(title, DIM, 16))
	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 6)
	row.add_child(strip_row)

	var flow := HBoxContainer.new()
	flow.add_theme_constant_override("separation", 0)
	strip_row.add_child(flow)
	var current_hex := _swatch_of(option, config[option], config).to_html(false).to_lower()
	var is_bare: bool = option == "boots" and config[option] == "bare"
	for hex_c: String in DYE_STRIP:
		var chosen: bool = (not is_bare) and (
			hex_c.substr(1).to_lower() == current_hex or hex_c == config[option])
		var rect := Button.new()
		rect.focus_mode = Control.FOCUS_NONE
		rect.custom_minimum_size = Vector2(DYE_W, DYE_H + (4 if chosen else 0))
		rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_paint_strip_swatch(rect, Color.html(hex_c), chosen)
		rect.pressed.connect(_choose.bind(option, hex_c))
		flow.add_child(rect)

	if option == "boots":
		var bare := Button.new()
		bare.text = "Bare"
		bare.focus_mode = Control.FOCUS_NONE
		bare.custom_minimum_size = Vector2(40, DYE_H)
		bare.add_theme_font_override("font", Lettering.PIXEL)
		bare.add_theme_font_size_override("font_size", 14)
		_paint_strip_swatch(bare, Color(0.14, 0.11, 0.22, 0.96), is_bare)
		bare.pressed.connect(_choose.bind(option, "bare"))
		strip_row.add_child(bare)
	return row


func _swatch_of(option: String, value: String, config: Dictionary) -> Color:
	if value.begins_with("#") and value.length() == 7:
		return Color.html(value)
	if option == "boots":
		return (Color(BOOT_SWATCHES[value]) if BOOT_SWATCHES.has(value)
			else Color(SWATCHES[config["skin"]]))
	return Color(SWATCHES[value])


func _paint_strip_swatch(btn: Button, color: Color, chosen: bool) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var fill := color.lightened(0.12 if state == "hover" else 0.0)
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.set_content_margin_all(0)
		if chosen:
			box.set_border_width_all(2)
			box.border_color = Lettering.GOLD
		elif state == "hover":
			box.set_border_width_all(1)
			box.border_color = Color(0.9, 0.85, 1.0, 0.9)
		else:
			box.set_border_width_all(0)
		btn.add_theme_stylebox_override(state, box)


func _current() -> String:
	return Net.looks.look_of(Net.my_id())


func _choose(option: String, value: String) -> void:
	Sfx.cue("likeness_panel", "click")
	GameSettings.set_value("look", PartsLook.with_option(_current(), option, value))
	_changed()
	if option == "voice":
		Sfx.play(WizardLook.jump_sound(_current()))


func _randomize() -> void:
	Sfx.cue("likeness_panel", "click")
	var rng := RandomNumberGenerator.new()
	rng.seed = Dice.fresh()
	GameSettings.set_value("look", PartsLook.encode(PartsLook.random_config(rng)))
	_changed()


func _build_favorites_list() -> void:
	var saved := _favorites()
	var current := _current()
	var already_saved := saved.has(current)
	var at_cap := saved.size() >= MAX_FAVORITES

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var save_btn := _button("Save current look", _save_favorite)
	save_btn.disabled = already_saved or at_cap
	if already_saved:
		save_btn.text = "Current look saved"
	elif at_cap:
		save_btn.text = "Saved list full (%d)" % MAX_FAVORITES
	top.add_child(save_btn)
	_grid_host.add_child(top)

	if saved.is_empty():
		_grid_host.add_child(_caption("No saved looks yet.", DIM, 17))
		return

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_grid_host.add_child(grid)
	for look: String in saved:
		grid.add_child(_make_favorite_cell(look, look == current))


func _make_favorite_cell(look: String, chosen: bool) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = CELL_SIZE

	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for state in ["normal", "hover", "pressed", "focus"]:
		var fill := CELL_BG_ON if chosen else (
			Color(0.11, 0.08, 0.18, 0.96) if state == "hover" else CELL_BG)
		var edge := Lettering.GOLD if chosen else (
			Color(0.784, 0.659, 1.0) if state == "hover" else Color(EDGE, 0.75))
		btn.add_theme_stylebox_override(state, _box(fill, edge, 2 if chosen else 1, 4))
	btn.pressed.connect(_apply_favorite.bind(look))
	wrap.add_child(btn)

	var holder := Control.new()
	holder.custom_minimum_size = THUMB_SIZE
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	holder.position = (CELL_SIZE - THUMB_SIZE) * 0.5
	holder.size = THUMB_SIZE
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(holder)

	_fill_thumb(holder, "favorites", "", PartsLook.decode(look))

	var del := Button.new()
	del.text = "x"
	del.focus_mode = Control.FOCUS_NONE
	del.custom_minimum_size = Vector2(20.0, 20.0)
	del.size = Vector2(20.0, 20.0)
	del.position = Vector2(CELL_SIZE.x - 22.0, 2.0)
	del.add_theme_font_override("font", Lettering.PIXEL)
	del.add_theme_font_size_override("font_size", 14)
	del.add_theme_color_override("font_color", Color(0.95, 0.70, 0.70))
	for state in ["normal", "hover", "pressed", "focus"]:
		var fill := Color(0.28, 0.08, 0.12, 0.95) if state == "hover" else Color(0.12, 0.06, 0.14, 0.85)
		del.add_theme_stylebox_override(state, _box(fill, Color(EDGE, 0.65), 1, 0))
	del.pressed.connect(_delete_favorite.bind(look))
	wrap.add_child(del)
	return wrap


func _favorites() -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = GameSettings.get_value("favorite_looks")
	if raw is Array:
		for item in raw:
			var look := str(item)
			if PartsLook.is_valid(look) and not out.has(look):
				out.append(look)
	return out


func _save_favorite() -> void:
	Sfx.cue("likeness_panel", "click")
	var saved := _favorites()
	var current := _current()
	if saved.has(current) or saved.size() >= MAX_FAVORITES or not PartsLook.is_valid(current):
		return
	saved.append(current)
	GameSettings.set_value("favorite_looks", saved)
	_rebuild_tab()


func _apply_favorite(look: String) -> void:
	if not PartsLook.is_valid(look):
		return
	Sfx.cue("likeness_panel", "click")
	GameSettings.set_value("look", look)
	_changed()


func _delete_favorite(look: String) -> void:
	Sfx.cue("likeness_panel", "click")
	var saved := _favorites()
	saved.erase(look)
	GameSettings.set_value("favorite_looks", saved)
	_rebuild_tab()


func _changed() -> void:
	wizard.look = _current()
	Net.say_style()
	_rebuild_tab()
