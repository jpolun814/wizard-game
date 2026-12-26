class_name Tutorial
extends Lab

## The tutorial room: one tight, linear run through every core skill — moving, reading pages,
## casting shapes, countering real creatures and world hazards, typing a chant, leveling a spell
## with duplicates, bonding a familiar — ending in a short gauntlet with no new pages. The book
## starts empty, as in a match, and each stop lays only the pages needed for what stands ahead
## (duplicates stay when a lesson needs higher levels). Only movement keys are shown at the start;
## the spellbook shows every gesture. Taking a hit inside a guarded zone resets you to that stop.

const CHUNKS := 75
const WORDS := Color("#efe3cf")
const MENU := "res://scenes/menu.tscn"
const HINT_UNTIL := -21.0  # movement keys hide once the wizard walks past this column
const DARK_COLOR := Color(0.002, 0.002, 0.004)  # genuinely pitch-dark without a light source
const THICKET_LAYERS := 10
# the view rests lower so the spikes at the bottom of a pit stay on screen from its edge
const PIT_VIEW := 70.0

# Stop 1: basic combat against a real skeleton
const SKELETON_COL := -7

# Stop 2: block projectiles from turrets
const TURRETS := [22, 30]  # (turrets see 15 columns, so the page at 4 lies out of sight)
const TURRET_ZONE := Vector2i(14, 36)

# Stop 3: cross a piranha pond, then burn through brambles
const POND_SPAN := Vector2i(48, 62)
const POND_ROWS := 2.0
const THICKET_SPAN := Vector2i(74, 90)

# Stop 4: climb a cliff with Liana, then double-jump chant across a spiked gap
const CLIFF_COL := 102
const CLIFF_ROWS := 7.0
const CHANT_GAP := Vector2i(116, 130)
const CHANT_GAP_ROWS := 4.0

# Stop 5: light up a dark tunnel hiding spikes
const DARK_SPAN := Vector2i(138, 174)
const SPIKE_STRIPS := [152, 160, 168]

# Stops 6-7: spell levels (Rocket Jump) and familiar (+3 Fire levels from the drake).
# Rocket Jump gains +10% drive speed per level ("5%" * LEVEL_STEP_SCALE = 2.0):
#   Level 1 = 600 px/s (~15.1 rows; clears Wall A's 12 rows)
#   Level 3 = 720 px/s (~19.5 rows with 2 duplicates; clears Wall B's 17 rows, L1 falls short)
#   Level 6 = 900 px/s (~27.0 rows with the drake; clears Wall C's 23 rows, L3 falls short)
# Each wall is solid bedrock rising from the flat floor and dropping back down to the next stop.
const ROCKET_A_PAGE := 178
const ROCKET_A_WALL := Vector2i(184, 189)
const ROCKET_A_ROWS := 12.0
const ROCKET_B_PAGE := 195
const ROCKET_B_WALL := Vector2i(201, 206)
const ROCKET_B_ROWS := 17.0
const ROCKET_C_BELL := 212
const ROCKET_C_WALL := Vector2i(218, 223)
const ROCKET_C_ROWS := 23.0

# Stop 8: more real-world counters (giant, brick wall, poison gas)
const GIANT_COL := 242
const GIANT_HP := 10000  # too tough to fight head-on: Faint is the way past
const GIANT_ZONE := Vector2i(237, 247)
const WALL_COL := 260
const WALL_ROWS := 26  # too tall to rocket-jump over: quake or boulder brings it down
const GAS_SPAN := Vector2i(274, 289)
const GAS_HEIGHT := 7

# Stop 9: compact final gauntlet (no new pages)
const GAUNTLET_GAP := Vector2i(308, 322)
const TURRETS_TWO := [326, 332]
const TURRET_ZONE_TWO := Vector2i(306, 338)
const POND_TWO := Vector2i(342, 354)
const THICKET_TWO := Vector2i(357, 367)
const GAUNTLET_SKELETONS := [360, 364]
const DARK_GAUNTLET := Vector2i(372, 400)
const GAUNTLET_SPIKES := [378, 388]
const GAUNTLET_KNIGHT := 394
const GAUNTLET_THICKETS := [THICKET_TWO]
const GAUNTLET_PITS := [[GAUNTLET_GAP, CHANT_GAP_ROWS]]
const GAUNTLET_ZONES := [TURRET_ZONE_TWO, POND_TWO, THICKET_TWO, DARK_GAUNTLET]

const THICKETS := [THICKET_SPAN]

## Pages laid along the run: [column, [page names]]. Fans are trimmed automatically once the
## wizard already owns a page; lesson stacks (added in _begin_encounter) are always kept.
const PAGE_SPOTS := [
	[-17, ["Ignite", "Frostbolt", "Stonefall"]],
	[4, ["Barrier", "Stone Wall", "Smoke Screen"]],
	[41, ["Frost Bridge", "Lily Pads", "Spark"]],
	[67, ["Ignite", "Fire Breath"]],
	[96, ["Liana"]],
	[110, ["chant:double_jump"]],
	[135, ["Flare", "Glowcap"]],
	[232, ["Faint"]],
	[252, ["Earthquake", "Stonefall"]],
	[268, ["Gust", "Tornado"]],
]

## Checkpoints: whoever falls respawns at the last start column at or before where they fell.
const STARTS := [
	-31, -22, 0, 38, 64, 93, 107, 132,
	176, 192, 209,
	229, 249, 265,
	298, 339, 369,
]

var _guide: CanvasLayer
var _hint: PanelContainer
var _thickets: Array[Bramble] = []
var _gauntlet_thorns: Array[Bramble] = []
var _giant: Mob
var _backdrop: Backdrop
var _void: ColorRect  # black backing behind the world so clear_color does not silhouette dark spikes
var _darkness := 0.0
var _wall: RockWall
var _gas: Array[GasBank] = []
var _spikes: SpikeBed
var _pit_spikes: SpikeBed


func _init() -> void:
	super()
	# the spellbook finds the tutorial by this group, not by its class
	add_to_group(&"tutorial")
	heals_wounds = false
	gen.chunk_count = CHUNKS
	gen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * CHUNKS


func _backdrop_ground_y() -> float:
	return Backdrop.FLOOR + CLIFF_ROWS * ArenaGen.TILE


func _build_map() -> Variant:
	var heights := PackedFloat32Array()
	heights.resize(gen.right_wall - ArenaGen.FIRST_COL)
	for col in range(ArenaGen.FIRST_COL, CLIFF_COL):
		heights[col - ArenaGen.FIRST_COL] = CLIFF_ROWS
	_dig_into(heights, POND_SPAN, CLIFF_ROWS, POND_ROWS)
	_dig_into(heights, CHANT_GAP, 0.0, CHANT_GAP_ROWS)
	for wall: Array in [[ROCKET_A_WALL, ROCKET_A_ROWS], [ROCKET_B_WALL, ROCKET_B_ROWS],
		[ROCKET_C_WALL, ROCKET_C_ROWS]]:
		var span: Vector2i = wall[0]
		for col in range(span.x, span.y + 1):
			heights[col - ArenaGen.FIRST_COL] = -float(wall[1])
	for pit: Array in GAUNTLET_PITS:
		_dig_into(heights, pit[0], 0.0, pit[1])
	_dig_into(heights, POND_TWO, 0.0, POND_ROWS)
	var cells: Dictionary = gen.build(_rng, heights)
	for span: Vector2i in [DARK_SPAN, DARK_GAUNTLET]:
		for col in range(span.x, span.y + 1):
			for row in range(ArenaGen.WALL_TOP, -1):
				cells[Vector2i(col, row)] = ArenaGen.STONE
	return cells


func _begin_encounter(camera: Camera2D) -> void:
	super(camera)
	camera.limit_bottom += int(CLIFF_ROWS * ArenaGen.TILE)
	camera.limit_top = mini(camera.limit_top, int(-28.0 * ArenaGen.TILE))
	var view := camera as GameCamera
	view.set_rest_offset(view.rest_offset() + Vector2(0.0, PIT_VIEW))
	player.infinite_time = 0.0
	player.damaged.connect(_on_player_hurt)
	player.ledger = Ledger.of([])
	spellbook.refresh()
	for child in get_children():
		if child is Backdrop:
			_backdrop = child
	var back := CanvasLayer.new()
	back.layer = -2
	add_child(back)
	_void = ColorRect.new()
	_void.set_anchors_preset(Control.PRESET_FULL_RECT)
	_void.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_void.color = Color(0.0, 0.0, 0.0, 0.0)
	back.add_child(_void)
	_guide = CanvasLayer.new()
	_guide.layer = 4
	add_child(_guide)
	_show_keys()
	for spot: Array in PAGE_SPOTS:
		_lay_pages(Vector2(ArenaGen.column_x(spot[0]), ArenaGen.surface_y(_cells, spot[0])), spot[1],
			spot == PAGE_SPOTS[0])
	# spell level lessons: one Rocket Jump before Wall A, two duplicates before Wall B (always kept)
	_lay_pages(Vector2(ArenaGen.column_x(ROCKET_A_PAGE), ArenaGen.surface_y(_cells, ROCKET_A_PAGE)),
		["Rocket Jump"], false, true)
	_lay_pages(Vector2(ArenaGen.column_x(ROCKET_B_PAGE), ArenaGen.surface_y(_cells, ROCKET_B_PAGE)),
		["Rocket Jump", "Rocket Jump"], false, true)
	# familiar lesson: one Fire bell (drake) before Wall C (endless so retries never lose it)
	_lay_bell(ROCKET_C_BELL, "Fire")


## A familiar's bell lying on the ground at a column (the tutorial's own, not one of a world's).
func _lay_bell(col: int, school: String) -> void:
	var bell := FamiliarBell.new()
	bell.school = school
	bell.name = "TutorialBell%d" % col
	bell.home = Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col))
	bell.rate = 0.0
	bell.endless = false  # disappears once bonded, just like a bell in a real match
	bell.position = bell.home
	add_child(bell)


## Lays pages on the ground at a point: one page, or several fanned out like cards.
func _lay_pages(at: Vector2, names: Array, hinted := false, lesson := false) -> void:
	var page := PagePickup.new()
	page.always_hint = hinted
	page.page = names[0]
	if names.size() > 1:
		page.spoils.assign(names)
		page.fan = true
	if lesson:
		page.set_meta(&"lesson_page", true)
	page.position = at
	add_child(page)


## Removes pages the wizard already knows, unless they belong to the duplicate-level lesson.
func _clear_spare_pages() -> void:
	for pickup: PagePickup in get_tree().get_nodes_in_group("pages"):
		if pickup.is_queued_for_deletion() or pickup.has_meta(&"lesson_page"):
			continue
		if pickup.new_pages(player.ledger).is_empty():
			pickup.queue_free()


## Re-lays a fan with only the pages the wizard does not already own.
func _trim_fans() -> void:
	for pickup: PagePickup in get_tree().get_nodes_in_group("pages"):
		if pickup.is_queued_for_deletion() or pickup.spoils.is_empty() or pickup.has_meta(&"lesson_page"):
			continue
		var fresh := pickup.new_pages(player.ledger)
		if not fresh.is_empty() and fresh.size() < pickup.spoils.size():
			var at := pickup.position
			var hinted := pickup.always_hint
			pickup.queue_free()
			_lay_pages(at, fresh, hinted)


func _dig_into(heights: PackedFloat32Array, span: Vector2i, base: float, rows: float) -> void:
	for col in range(span.x, span.y + 1):
		var edge := mini(col - span.x, span.y - col)
		var t := clampf((edge + 0.5) / 3.0, 0.0, 1.0)
		heights[col - ArenaGen.FIRST_COL] = base + rows * t * t * (3.0 - 2.0 * t)


func _place_bells() -> void:
	pass


func _add_ponds() -> void:
	_add_pond(POND_SPAN, CLIFF_ROWS)
	_add_pond(POND_TWO, 0.0)


func _add_pond(span: Vector2i, level: float) -> Piranhas:
	var pond := Pond.new()
	pond.width = (span.y - span.x + 1) * float(ArenaGen.TILE)
	pond.depth = POND_ROWS * ArenaGen.TILE + 16.0
	pond.position = Vector2(span.x * float(ArenaGen.TILE), ArenaGen.GROUND_Y + level * ArenaGen.TILE)
	pond.ground = _ground
	add_child(pond)
	var shoal := Piranhas.new()
	shoal.water = Rect2(pond.position, Vector2(pond.width, pond.depth))
	shoal.pond = pond
	shoal.count = 6
	for col in range(span.x, span.y + 1):
		shoal.bed.append(roundi(ArenaGen.surface_y(_cells, col) / float(ArenaGen.TILE)))
	shoal.bed_x = span.x * float(ArenaGen.TILE)
	add_child(shoal)
	return shoal


func _add_targets() -> void:
	# Stop 1: real basic skeleton standing guard
	var skeleton := ArenaSpawns.add_mob(self, "basic",
		Vector2(ArenaGen.column_x(SKELETON_COL), ArenaGen.surface_y(_cells, SKELETON_COL))) as Mob
	skeleton.facing = -1.0
	skeleton.guards = true
	skeleton.post_x = skeleton.global_position.x

	# Stop 8a: real giant pinned in place so Faint is the way past
	_giant = ArenaSpawns.add_mob(self, "giant",
		Vector2(ArenaGen.column_x(GIANT_COL), ArenaGen.surface_y(_cells, GIANT_COL))) as Mob
	_giant.facing = -1.0
	_giant.faint_stays = true
	_giant.max_hp = GIANT_HP
	_giant.hp = GIANT_HP
	_giant.smash_windup = 0.25  # swings quickly enough that you cannot just jump past him

	for span: Vector2i in THICKETS:
		_plant_thicket(span, _thickets)
	for span: Vector2i in GAUNTLET_THICKETS:
		_plant_thicket(span, _gauntlet_thorns)

	_lay_spikes()
	_lay_pit_spikes()
	_wall = _raise_wall(WALL_COL)
	_spread_gas(GAS_SPAN, _gas)

	for col: int in GAUNTLET_SKELETONS:
		var guard := ArenaSpawns.add_mob(self, "earth_melee",
			Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col))) as Mob
		guard.guards = true
		guard.post_x = guard.global_position.x

	var knight := ArenaSpawns.add_mob(self, "knight",
		Vector2(ArenaGen.column_x(GAUNTLET_KNIGHT), ArenaGen.surface_y(_cells, GAUNTLET_KNIGHT))) as Mob
	knight.facing = -1.0
	knight.guards = true
	knight.post_x = knight.global_position.x

	for col: int in TURRETS + TURRETS_TWO:
		var turret := ArenaSpawns.add_mob(self, "turret",
			Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col)))
		turret.facing = -1.0


func _raise_wall(at: int) -> RockWall:
	var columns := []
	for k in 3:
		var floor_row := roundi(ArenaGen.surface_y(_cells, at + k) / float(ArenaGen.TILE))
		columns.append({"x": at + k, "top": floor_row - WALL_ROWS, "bottom": floor_row})
	var wall := RockWall.new()
	wall.columns = columns
	add_child(wall)
	return wall


func _spread_gas(span: Vector2i, into: Array[GasBank]) -> void:
	for k in range(0, span.y - span.x + 1, 8):
		var floors := PackedInt32Array()
		var tops := PackedInt32Array()
		for j in 8:
			var row := roundi(ArenaGen.surface_y(_cells, span.x + k + j) / float(ArenaGen.TILE))
			floors.append(row)
			tops.append(row - GAS_HEIGHT)
		var bank := GasBank.new()
		bank.column = span.x + k
		bank.floors = floors
		bank.tops = tops
		add_child(bank)
		into.append(bank)


func _lay_spikes() -> void:
	var strips := []
	for col: int in SPIKE_STRIPS + GAUNTLET_SPIKES:
		var floors := PackedInt32Array()
		for k in 3:
			floors.append(roundi(ArenaGen.surface_y(_cells, col + k) / float(ArenaGen.TILE)))
		strips.append({"x": col, "width": 3, "floors": floors})
	_spikes = SpikeBed.new()
	_spikes.rock = earth_texture()
	_spikes.strips = strips
	add_child(_spikes)


func _lay_pit_spikes() -> void:
	var strips := []
	for pit: Array in all_pits():
		var span: Vector2i = pit[0]
		var first := span.x + 1
		var width := span.y - span.x - 1
		if width <= 0:
			continue
		var floors := PackedInt32Array()
		for k in width:
			floors.append(roundi(ArenaGen.surface_y(_cells, first + k) / float(ArenaGen.TILE)))
		strips.append({"x": first, "width": width, "floors": floors})
	_pit_spikes = SpikeBed.new()
	_pit_spikes.rock = earth_texture()
	_pit_spikes.always_seen = true
	_pit_spikes.strips = strips
	add_child(_pit_spikes)


static func all_pits() -> Array:
	return [[CHANT_GAP, 0.0]] + GAUNTLET_PITS.map(func(pit: Array) -> Array: return [pit[0], 0.0])


func _plant_thicket(span: Vector2i, into: Array[Bramble]) -> void:
	var points := PackedVector2Array()
	for col in range(span.x, span.y + 1):
		for half in 2:
			var x := (col + half * 0.5) * float(ArenaGen.TILE)
			points.append(Vector2(x, ArenaGen.surface_y(_cells, col)))
	for layer in THICKET_LAYERS:
		var thorns := Bramble.new()
		thorns.planted_ground = points
		add_child(thorns)
		into.append(thorns)


func _title() -> String:
	return "Tutorial"


func _scene_name() -> String:
	return "tutorial"


func _on_book_touched(body: Node2D) -> void:
	_on_portal_entered(body)


func _on_portal_entered(body: Node2D) -> void:
	if body != player or _leaving:
		return
	_leaving = true
	Sfx.cue("tutorial", "portal_enter")
	var fade := create_tween()
	fade.tween_property(player, "modulate:a", 0.0, 0.25)
	fade.tween_callback(host.go.bind(MENU))


func _on_player_died() -> void:
	var column := player.global_position.x / float(ArenaGen.TILE)
	var back: int = STARTS[0]
	for start: int in STARTS:
		if start <= column:
			back = start
	super()
	_return_to.call_deferred(back)


func _return_to(column: int) -> void:
	player.global_position = Vector2(ArenaGen.column_x(column),
		ArenaGen.surface_y(_cells, column) - 20.0)
	player.velocity = Vector2.ZERO


func thorns_left() -> int:
	var left := 0
	for thorns in _thickets:
		if is_instance_valid(thorns) and not thorns.is_queued_for_deletion():
			left += 1
	return left


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("night_toggle"):
		return
	super(event)


func _process(delta: float) -> void:
	super(delta)
	var column := player.global_position.x / float(ArenaGen.TILE)
	_rescue_from_pits(column)
	_hold_the_giant()
	_clear_spare_pages()
	_trim_fans()
	var under := [DARK_SPAN,
		DARK_GAUNTLET].any(func(span: Vector2i) -> bool: return column >= span.x - 2 and column <= span.y)
	_darkness = move_toward(_darkness, 1.0 if under else 0.0, delta * 6.0)
	_night.visible = _darkness > 0.0
	_night.color = Color.WHITE.lerp(DARK_COLOR, _darkness)
	if _void != null:
		_void.color.a = _darkness
	if _backdrop != null:
		_backdrop.set_opacity(1.0 - _darkness)
	_player_light.enabled = false
	if _hint != null and column > HINT_UNTIL:
		_hint.queue_free()
		_hint = null


func _rescue_from_pits(column: float) -> void:
	for pit: Array in [[CHANT_GAP, CHANT_GAP_ROWS]] + GAUNTLET_PITS:
		var span: Vector2i = pit[0]
		var edge := span.x - 3
		if column >= span.x and column <= span.y and player.global_position.y > ArenaGen.surface_y(_cells,
			edge) + (float(pit[1]) - 1.0) * ArenaGen.TILE:
			player.global_position = Vector2(ArenaGen.column_x(edge),
				ArenaGen.surface_y(_cells, edge) - 20.0)
			player.velocity = Vector2.ZERO


func _hold_the_giant() -> void:
	if is_instance_valid(_giant) and not _giant.is_dead() and not _giant.is_fainted():
		_giant.apply_root(0.5)


func _on_player_hurt(_amount: int) -> void:
	_strike_down.call_deferred()


func _strike_down() -> void:
	var column := player.global_position.x / float(ArenaGen.TILE)
	if player.dead:
		return
	var pits := all_pits().map(func(pit: Array) -> Vector2i: return pit[0])
	for zone: Vector2i in [TURRET_ZONE, GIANT_ZONE, POND_SPAN, DARK_SPAN,
		GAS_SPAN] + THICKETS + GAUNTLET_ZONES + pits:
		if column >= zone.x and column <= zone.y:
			player.take_damage(1000, false)
			return


func _show_keys() -> void:
	_hint = PanelContainer.new()
	_hint.theme_type_variation = &"Hint"
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	_hint.add_child(lines)
	for key: Array in [["A D", "Move."], ["W Space", "Jump."]]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		for cap: String in String(key[0]).split(" ", false):
			line.add_child(KeyCap.new(cap))
		var words := Label.new()
		words.text = key[1]
		words.add_theme_font_size_override("font_size", 20)
		words.add_theme_color_override("font_color", WORDS)
		line.add_child(words)
		lines.add_child(line)
	_guide.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 84)
