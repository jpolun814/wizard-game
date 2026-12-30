class_name Hud
extends CanvasLayer

## Everything drawn over the game: the stamina bar, a banner, messages, an arrow to the portal, the
## pause screen with the controls,
## and the screen you see when you fall.


signal stats_requested  # the person asked to see the story of their match again

const HEALTH := Color("#b3122e")
# the bar before anything has been cast; after that it takes the color of the last school cast
const STAMINA := Color("#d9a233")
const INK := Color(0.07, 0.04, 0.1)
const CONTROLS := [
	["W A S D", "Move"], ["Space", "Jump"],
	["Mouse buttons", "Hold mouse buttons and draw a spell"], ["Tab", "Open the spellbook"],
	["Enter", "Speak an incantation"], ["P", "Punch"], ["M", "Mute sound"],
	["F1", "Open the debug menu"], ["Esc", "Pause the game"],
]

var player: Wizard
var host: MatchHost  # the scene's host, for leaving the game (see MatchHost)
var spell_strip: SpellStrip
var _feedback_time := 0.0
var _banner_fades: Array[Tween] = []  # what is fading the banner's two lines

@onready var stamina_bar: HudBar = $StaminaBar
@onready var _feedback: Label = $Feedback
@onready var _title_label: Label = $Title
@onready var _banner: Label = $Banner
@onready var _banner_sub: Label = $BannerSub
@onready var _game_over: Control = $GameOver
@onready var _pause: Control = $Pause
@onready var _pause_note: Label = $Pause/Box/Note


## The list of controls is data, so its rows are filled in here; the rest of the screen is laid out
## in scenes/hud.tscn.
func _ready() -> void:
	add_to_group(&"hud")  # the wand cursor asks whether the game is paused
	$Pause/Box/Leave.pressed.connect(_on_leave)
	$Pause/Box/Settings.pressed.connect(_on_settings)
	$StatsButton.pressed.connect(_on_stats)
	$Pause/Box/Quit.pressed.connect(func() -> void: get_tree().quit())
	spell_strip = SpellStrip.new()
	spell_strip.name = "SpellStrip"
	spell_strip.stamina_bar = stamina_bar
	add_child(spell_strip)
	move_child(spell_strip, stamina_bar.get_index() + 1)
	var rows: GridContainer = $Pause/Box/Controls
	_lay_on_parchment(rows)
	for row in CONTROLS:
		if row[0] == "F1" and not OS.is_debug_build():
			continue  # the summon menu is a testing tool
		var key := Label.new()
		key.text = row[0]
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		key.add_theme_color_override("font_color", Color("#6e1420"))  # the crimson of the book's headings
		key.add_theme_font_size_override("font_size", 27)
		rows.add_child(key)
		var what := Label.new()
		# a network game goes on while it is open
		what.text = row[1] if not (row[0] == "Esc" and Net.online()) else "Open the menu"
		what.add_theme_color_override("font_color", Color("#3a1d1a"))
		what.add_theme_font_size_override("font_size", 27)
		rows.add_child(what)


## The controls are written on a sheet of the book's parchment, in the book's ink and lettering, as
## the home screen is.
func _lay_on_parchment(rows: GridContainer) -> void:
	var sheet := PanelContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sheet.theme_type_variation = &"Parchment"  # (the look is the theme's: ui/theme_gothic.tres)
	var box: Node = rows.get_parent()
	box.add_child(sheet)
	box.move_child(sheet, rows.get_index())
	rows.reparent(sheet, false)


## The color of the school of the spell the wizard cast last (gold until the first one).
func _color_of_last_spell() -> Color:
	var data = SpellData.spells.get(player.last_spell)
	return SpellData.SCHOOL_COLORS.get(data.school, STAMINA) if data else STAMINA


func _process(delta: float) -> void:
	if spell_strip != null:
		spell_strip.player = player
	if player:
		var unlimited: bool = player.infinite_time > 0.0
		# (a color change eases in)
		stamina_bar.fill = stamina_bar.fill.lerp(_color_of_last_spell(), minf(1.0, delta * 8.0))
		stamina_bar.sheen = move_toward(stamina_bar.sheen, 1.0 if unlimited else 0.0, delta * 3.0)
		stamina_bar.set_value(player.stamina, player.max_stamina, player.MAX_STAMINA)
	_feedback_time -= delta
	_feedback.modulate.a = clampf(_feedback_time / 0.6, 0.0, 1.0)


## A message along the bottom of the screen that fades after a few seconds.
func show_message(text: String, color: Color) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", color)
	_feedback_time = 3.0


## Writes any words at the top of the screen.
func set_title(text: String) -> void:
	_title_label.text = text


## A large title that fades in, holds, and fades out.
func banner(title: String, subtitle := "") -> void:
	_banner.text = title
	_banner_sub.text = subtitle
	for fade in _banner_fades:
		fade.kill()  # the last banner's, which would take these words off with it
	_banner_fades.clear()
	for label in [_banner, _banner_sub]:
		var tween: Tween = label.create_tween()
		_banner_fades.append(tween)
		label.modulate.a = 0.0
		tween.tween_property(label, "modulate:a", 1.0, 0.35)
		tween.tween_interval(1.6)
		tween.tween_property(label, "modulate:a", 0.0, 0.6)


func point_to_portal(portal: Node2D) -> void:
	portal.add_to_group(&"portals")  # the PortalArrow points at everything in this group


## The arrow that names the sparring room's portal, in the portal's own color (the LevelArrow points
## at everything in its group).
func point_to_level(portal: Node2D, color: Color) -> void:
	portal.add_to_group(&"level_portals")
	$LevelArrow.color = color


func show_game_over() -> void:
	_game_over.visible = true
	_game_over.modulate.a = 0.0
	var tween := _game_over.create_tween()
	tween.tween_interval(0.8)
	tween.tween_property(_game_over, "modulate:a", 1.0, 0.8)


func hide_game_over() -> void:
	_game_over.visible = false


func is_game_over() -> bool:
	return _game_over.visible


## Opens or closes the menu. Playing alone it stops the world; in a network game the world goes on
## for the others.
func toggle_pause() -> void:
	_pause.visible = not _pause.visible
	keep_menu_on_top()
	# over the spellbook (5) while paused, under the ritual box (10)
	layer = 8 if _pause.visible else 3
	if Net.offline_fallback:
		Net.set_local_pause(_pause.visible)
	get_tree().paused = _pause.visible and (not Net.online() or Net.offline_fallback)


## The menu stays over the stats screen, which would take its clicks, also when the stats come up
## while the menu is open (as they can in a network game).
func keep_menu_on_top() -> void:
	move_child(_pause, -1)


## Back to the first screen, out of the game (a network game goes on without you; one you host ends
## for everyone).
func _on_leave() -> void:
	Sfx.cue("hud", "click")
	Net.leave()
	get_tree().paused = false
	host.go(Net.MENU)


## The match is over for the person: a button stays on the screen to pull its stats up again.
func offer_stats() -> void:
	$StatsButton.visible = true


func _on_stats() -> void:
	Sfx.cue("hud", "click")
	stats_requested.emit()


## The Settings button on the pause screen opens the page of settings over it.
func _on_settings() -> void:
	Sfx.cue("hud", "click")
	$Pause.add_child(SettingsPanel.new())


func set_pause_note(text: String) -> void:
	_pause_note.text = text


func is_paused() -> bool:
	return _pause.visible


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and _pause.visible:
		toggle_pause()  # the game is paused, so only the HUD hears Esc: it resumes
		get_viewport().set_input_as_handled()


