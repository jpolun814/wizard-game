class_name DebugPanel
extends CanvasLayer

## A testing panel, opened and closed with F1. Each button summons one enemy kind on the far side of
## the screen;
## the last row clears the enemies or fills you back up.

var arena: Arena
var panel: PanelContainer
var _world_buttons: Array[Button] = []
var _net_label: Label
var _net_poll := 0.0


func _ready() -> void:
	layer = 20
	visible = false
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.03, 0.1, 0.88)
	style.border_color = Color(0.6, 0.45, 0.9, 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(16, 104)
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "Summon (F1 hides this)"
	title.add_theme_font_size_override("font_size", 13)
	column.add_child(title)
	if Net.online():
		title.text = "Debug (F1 hides this)"
		var note := Label.new()
		note.text = "Cheats disabled online."
		note.add_theme_font_size_override("font_size", 12)
		column.add_child(note)
		_net_label = Label.new()
		_net_label.add_theme_font_size_override("font_size", 12)
		column.add_child(_net_label)
		_refresh_net_stats()
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	for kind in Mob.kinds:
		if not Mob.kinds[kind].summonable:
			continue
		grid.add_child(_button(Mob.kinds[kind].display_name, _summon.bind(kind)))
	var tools := HBoxContainer.new()
	column.add_child(tools)
	tools.add_child(_button("Clear enemies", func() -> void: ArenaDebug.clear_enemies(arena)))
	tools.add_child(_button("Refill", _refill))
	tools.add_child(_button("All spells", func() -> void: ArenaDebug.learn_every_page(arena)))
	_levels_row(column)
	_familiar_row(column)
	var world := arena as World  # only a match has worlds and an ending
	if world == null:
		return
	tools.add_child(_button("The ending", func() -> void: world.match_end.go_to_epilogue()))
	# the match ends: every other wizard falls, or the person does
	tools.add_child(_button("Win game", func() -> void: _end_the_match(true)))
	tools.add_child(_button("Lose game", func() -> void: _end_the_match(false)))
	if not Net.online():  # in a network game the host's clock moves everyone together
		var heading := Label.new()
		heading.text = "Go to a world of the match"
		heading.add_theme_font_size_override("font_size", 13)
		column.add_child(heading)
		var worlds := GridContainer.new()
		worlds.columns = 2
		worlds.add_theme_constant_override("h_separation", 4)
		worlds.add_theme_constant_override("v_separation", 4)
		column.add_child(worlds)
		for stage in MatchState.STAGES.size():
			var button := _button("", world.stages.go_to_stage.bind(stage))
			button.custom_minimum_size = Vector2(160, 0)
			worlds.add_child(button)
			_world_buttons.append(button)
		visibility_changed.connect(_name_worlds)
		_name_worlds()
		var any := Label.new()
		any.text = "Go to any biome"
		any.add_theme_font_size_override("font_size", 13)
		column.add_child(any)
		var biomes := GridContainer.new()
		biomes.columns = 2
		biomes.add_theme_constant_override("h_separation", 4)
		biomes.add_theme_constant_override("v_separation", 4)
		column.add_child(biomes)
		for biome: String in SurfaceGen.BIOMES:
			var button := _button(SurfaceGen.LOOKS[biome]["title"], world.stages.go_to_biome.bind(biome))
			button.custom_minimum_size = Vector2(160, 0)
			biomes.add_child(button)


## The spell levels row (docs/handoff/32b_levels_build.md step 9): a spell, a level from 1 to 60,
## and what it sets: the person's own ledger, or every AI wizard's (only where they know the
## spell). Not shown in a network game, where the server decides levels.
## Gives the person's wizard, or every AI wizard, a familiar of a school, or none (33_familiars.md).
## Hidden
## in a network game, as the level row is.
func _familiar_row(column: VBoxContainer) -> void:
	if Net.online():
		return
	var heading := Label.new()
	heading.text = "Familiar (test)"
	heading.add_theme_font_size_override("font_size", 13)
	column.add_child(heading)
	var row := HFlowContainer.new()
	column.add_child(row)
	for school: String in Pages.SCHOOLS:
		row.add_child(_button(SpellData.school_name(school) + " for me",
			_set_familiar.bind(school, true)))
	row.add_child(_button("No familiar for me", _set_familiar.bind("", true)))
	row.add_child(_button("Familiars for AI", _set_familiar.bind(Pages.SCHOOLS[0], false)))
	row.add_child(_button("No familiars for AI", _set_familiar.bind("", false)))


## Bonds the person's wizard (or every AI wizard) with a familiar of this school, or sends it away.
func _set_familiar(school: String, mine: bool) -> void:
	if mine:
		arena.player.ledger.set_familiar(school)
		arena.spellbook.refresh()
		return
	for wizard: Wizard in get_tree().get_nodes_in_group(&"wizards"):
		if wizard != arena.player and wizard.ledger != null:
			wizard.ledger.set_familiar(school)


func _levels_row(column: VBoxContainer) -> void:
	if Net.online():
		return
	var heading := Label.new()
	heading.text = "Spell level (test)"
	heading.add_theme_font_size_override("font_size", 13)
	column.add_child(heading)
	var row := HBoxContainer.new()
	column.add_child(row)
	var picker := OptionButton.new()
	var names: Array[String] = []
	for spell_name: String in SpellData.spells:
		if SpellData.spells[spell_name].gesture != "":  # the spells that are drawn
			names.append(spell_name)
	names.sort()
	for spell_name in names:
		picker.add_item(spell_name)
	picker.select(0)
	row.add_child(picker)
	var number := SpinBox.new()
	number.min_value = 1
	number.max_value = 60
	number.step = 1
	number.value = 1
	row.add_child(number)
	row.add_child(_button("Set mine", func() -> void:
		set_level(picker.get_item_text(picker.selected), int(number.value), true)))
	row.add_child(_button("Set AI", func() -> void:
		set_level(picker.get_item_text(picker.selected), int(number.value), false)))


## Sets a spell's level for the person (mine) or for every AI wizard that knows it. A spell the
## person does not know is not given a level: the panel says so over their wizard.
func set_level(spell_name: String, level: int, mine: bool) -> void:
	if mine:
		if arena.player.ledger.knows(spell_name):
			arena.player.ledger.set_test_level(spell_name, level)
		else:
			FloatText.spawn(arena, arena.player.center() + Vector2(0.0, -24.0), "Not known",
				Color("#ff6b7a"), 1.0)
		return
	for wizard: Wizard in get_tree().get_nodes_in_group(&"wizards"):
		if wizard != arena.player and wizard.ledger != null \
				and wizard.ledger.knows(spell_name):
			wizard.ledger.set_test_level(spell_name, level)


## Puts the panel away and ends the match for real: the person wins (every other wizard is beaten)
## or loses (they are), and what follows is what the game does.
func _end_the_match(won: bool) -> void:
	visible = false
	var world := arena as World
	if won:
		world.match_end.debug_win()
	else:
		world.match_end.debug_lose()


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 12)
	button.custom_minimum_size = Vector2(104, 0)
	button.focus_mode = Control.FOCUS_NONE  # so Space or Enter cannot fire the same button again
	button.pressed.connect(action)
	return button


## The buttons that go to a world say which it is: its number and its biome, which the match's seed
## decides.
func _name_worlds() -> void:
	for stage in _world_buttons.size():
		_world_buttons[stage].text = "%d: %s" % [stage + 1,
			SurfaceGen.LOOKS[arena.state.biome_of(stage)]["title"]]


func _summon(kind: String) -> void:
	ArenaDebug.summon_far_side(arena, kind)


func _refill() -> void:
	arena.player.max_stamina = arena.player.MAX_STAMINA
	arena.player.stamina = arena.player.max_stamina


func _process(delta: float) -> void:
	if _net_label == null or not visible:
		return
	_net_poll -= delta
	if _net_poll <= 0.0:
		_net_poll = 0.5
		_refresh_net_stats()


func _refresh_net_stats() -> void:
	if _net_label == null:
		return
	_net_label.text = "Ping: %d ms | Tick: %.1f ms | Up/Down: %d/%d B/s" % [
		Net.telemetry.ping_ms,
		Net.telemetry.server_tick_ms,
		Net.telemetry.sent_bytes,
		Net.telemetry.received_bytes,
	]
