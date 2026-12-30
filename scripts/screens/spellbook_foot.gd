class_name SpellbookFoot
extends RefCounted

## Footer widgets shared by spellbook pages: the row of status icons a page applies or removes,
## and the burning-page button that sacrifices a known page for max stamina.


## The states a page puts on someone (a picture each), and the ones it takes off (the same picture
## with a red cross over it). The mouse resting on one says what the state does.
static func status_row(applies: Array, removes: Array, icon_size: int) -> HFlowContainer:
	# a row of icons across the foot, so a spell with many states still leaves room for the mouse,
	# running on to a second row when one will not hold them
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	for name: String in applies:
		row.add_child(status_icon(name, false, icon_size))
	for name: String in removes:
		row.add_child(status_icon(name, true, icon_size))
	return row


static func status_icon(name: String, removed: bool, icon_size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = status_picture(name)
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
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
		cross.texture = status_picture("cross")
		cross.set_anchors_preset(Control.PRESET_FULL_RECT)
		cross.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cross.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cross.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(cross)
	return icon


static func status_picture(name: String) -> AtlasTexture:
	var picture := AtlasTexture.new()
	picture.atlas = StatusBubbles.ICONS
	var size := StatusBubbles.ICON
	picture.region = Rect2(StatusBubbles.ORDER.find(name) * size, 0.0, size, size)
	return picture


## One-click burning-page icon button to sacrifice a spell or chant page.
static func sacrifice_button(icon_tex: Texture2D, on_press: Callable) -> TextureButton:
	var btn := TextureButton.new()
	btn.texture_normal = icon_tex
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
	btn.pressed.connect(on_press)
	return btn
