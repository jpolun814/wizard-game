class_name Cauldron
extends Node2D

## The world's brewing cauldron (replaces VoidPortal, #478).
## It stands in every world (grounded in normal worlds, floating in open air in flying worlds).
## When a wizard sacrifices a page, it flies visibly in a high, fast arc toward the cauldron mouth.
## Sacrificed copies of the same spell merge into one stack (`{"page": String, "copies": int}`).
## Every `SIMMER_SECONDS`, the cauldron picks one stack at random via `Dice`, brews it to
## `copies + 1`, and hovers it directly above the pot for `HOVER_SECONDS`. If nobody reads it in
## time, it sinks back into the pot with its brewed `copies` (so it comes out another `+1` stronger
## next time).

enum {COLD, SIMMERING, HOVERING}

const SIMMER_SECONDS := 12.0
const HOVER_SECONDS := 8.0
const HOVER_HEIGHT := 112.0
const POT_MOUTH_OFFSET := Vector2(0.0, -28.0)
const BREW_OFFSET := Vector2(0.0, -31.0)
const BREW_FRAMES := 4
const BREW_FPS := 6.0

const TEX := preload("res://art/props/cauldron.png")
const BREW_TEX := preload("res://art/props/cauldron_brew.png")
const COLD_BREW := Color(0.28, 0.26, 0.34, 0.55)
const CHANT_BREW := PagePickup.CHANT_COLOR

var world: World
var state := COLD
var timer := 0.0
var active_page := ""
var active_copies := 0
var placed := false
var _pot: Array[Dictionary] = []  # [{"page": String, "copies": int}]
var _serial := 0
var _hover_pickup: PagePickup
var _t := 0.0
var _sprite: Sprite2D
var _brew: Sprite2D
var _light: PointLight2D
var _sparks: CPUParticles2D
var _label: Label


func _init(owner_world: World = null) -> void:
	world = owner_world


func _ready() -> void:
	z_index = 2
	_sprite = Sprite2D.new()
	_sprite.texture = TEX
	# Feet sit on the bottom rows of the 48x44 sprite, so offset by -half height.
	_sprite.position = Vector2(0.0, -TEX.get_height() * 0.5 + 1.0)
	add_child(_sprite)

	_brew = Sprite2D.new()
	_brew.texture = BREW_TEX
	_brew.hframes = BREW_FRAMES
	_brew.position = BREW_OFFSET
	_brew.modulate = COLD_BREW
	_brew.z_index = 1
	add_child(_brew)

	_light = PointLight2D.new()
	_light.texture = Fx.glow("light_01")
	_light.texture_scale = 340.0 / Fx.TEX_SIZE
	_light.color = CHANT_BREW
	_light.energy = 0.0
	_light.position = BREW_OFFSET
	add_child(_light)

	_sparks = Fx.trail(CHANT_BREW, 16, 1.5, 34.0, Vector2(0.0, -34.0), "star_04", 7.0)
	_sparks.local_coords = true
	_sparks.position = BREW_OFFSET
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_sparks.emission_rect_extents = Vector2(12.0, 2.0)
	_sparks.material = Fx.additive()
	_sparks.emitting = false
	add_child(_sparks)

	_label = Label.new()
	_label.add_theme_font_override("font", Lettering.PIXEL)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color("#ffe9a0"))
	_label.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.12))
	_label.add_theme_constant_override("outline_size", 4)
	_label.position = Vector2(-40.0, -HOVER_HEIGHT - 58.0)
	_label.size = Vector2(80.0, 24.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.visible = false
	add_child(_label)
	_refresh_visual()


func _exit_tree() -> void:
	clear()


## Where flying sacrificed pages aim and splash into the pot.
func pot_mouth() -> Vector2:
	return global_position + POT_MOUTH_OFFSET


## Chooses the world's cauldron spot deterministically from the world seed.
func pick_spot() -> Vector2:
	if world == null:
		return global_position
	var rng := Dice.at(world).of(["cauldron_spot", world.state.stage])
	if world.flies():
		var box := world.fly_box().grow(-140.0)
		return Vector2(rng.randf_range(box.position.x, box.end.x),
			rng.randf_range(box.position.y, box.end.y))
	var floors: PackedInt32Array = world.graph.surface["floor"]
	var first := SurfaceGen.MARGIN + 10
	var last := maxi(first + 1, floors.size() - SurfaceGen.MARGIN - 10)
	var col := rng.randi_range(first, last)
	var ground_y := float(floors[clampi(col, 0, floors.size() - 1)] * World.TILE - 40.0)
	return world.floor_under(Vector2((col + 0.5) * World.TILE, ground_y))


## Places the cauldron at `spot` and logs its position for replay viewers.
func place_at(spot: Vector2) -> void:
	global_position = spot
	placed = true
	visible = true
	if world != null:
		MatchRecorder.event(world, "cauldron",
			{"kind": "spawn", "x": int(spot.x), "y": int(spot.y)})


## Empties the pot and clears any hovering brewed page. Called when the world ends.
func clear() -> void:
	_pot.clear()
	_free_hover_pickup()
	active_page = ""
	active_copies = 0
	state = COLD
	timer = 0.0
	_refresh_visual()


## How many distinct spell/chant stacks are currently simmering in the pot.
func stack_count() -> int:
	return _pot.size()


## How many copies of `page` are currently sitting inside the pot.
func copies_of(page: String) -> int:
	for entry: Dictionary in _pot:
		if entry["page"] == page:
			return int(entry["copies"])
	return 0


## Merges `copies` of `page` into the pot. If `start_timer` is true and the pot was cold,
## begins simmering toward the first release.
func add_to_pot(page: String, copies: int, start_timer := true) -> void:
	if copies <= 0 or page == "":
		return
	var found := false
	for entry: Dictionary in _pot:
		if entry["page"] == page:
			entry["copies"] = int(entry["copies"]) + copies
			found = true
			break
	if not found:
		_pot.append({"page": page, "copies": copies})
	if start_timer and state == COLD:
		state = SIMMERING
		timer = SIMMER_SECONDS
	_refresh_visual()


## Launches a visible high, fast arc from the sacrificing wizard to the cauldron mouth.
func launch_sacrifice(wizard_name: String, wizard_id: int, page: String, copies: int,
		from: Vector2) -> void:
	if copies <= 0 or page == "":
		return
	var target := pot_mouth()
	if world != null:
		_serial += 1
		var arc := SacrificedPage.launch(world, self, wizard_name, page, copies, from, target)
		arc.name = "SacrificedPage%d" % _serial
		MatchRecorder.event(world, "cauldron", {
			"kind": "fed",
			"wizard_id": wizard_id,
			"page": page,
			"copies": copies,
			"from": [int(from.x), int(from.y)],
			"to": [int(target.x), int(target.y)],
		})
	else:
		add_to_pot(page, copies)


## Called when a flying sacrificed page lands in the cauldron mouth.
func on_page_arrived(page: String, copies: int) -> void:
	add_to_pot(page, copies)
	var color := _color_of(page)
	if world != null:
		Fx.burst(world, pot_mouth(), color, 16, 130.0, 0.55, true)
		Sfx.cue("page_pickup", "rustle", pot_mouth(), -6.0)


## Called when a wizard intercepts a flying sacrificed page in mid-air.
## Grants pre-brew `copies` (no +1) and does not enter the pot.
func on_page_intercepted(wizard: Wizard, page: String, copies: int, at: Vector2) -> void:
	if wizard != null and not wizard.dead:
		var before := wizard.ledger.level(page)
		for _i in maxi(1, copies):
			wizard.ledger.learn(page)
		if before > 0 and SpellData.spells.has(page):
			var c: Color = SpellData.SCHOOL_COLORS[SpellData.spells[page].school]
			FloatText.spawn(world, wizard.global_position + Vector2(0.0, -90.0),
				"%s %d" % [page, wizard.ledger.level(page)], c)
		var color := _color_of(page)
		if world != null:
			Fx.burst(world, at, color, 14, 120.0, 0.45, true)
			Sfx.cue("page_pickup", "rustle", at, -6.0)
			MatchRecorder.event(world, "cauldron", {
				"kind": "intercepted",
				"wizard_id": wizard.get_instance_id(),
				"page": page,
				"copies": copies,
				"x": int(at.x),
				"y": int(at.y),
			})


## Picks a stack index randomly via `Dice`.
func pick_next_index() -> int:
	if _pot.size() <= 1:
		return 0
	var rng: RandomNumberGenerator = (Dice.at(world).of(["cauldron_pick", world.state.stage, _serial])
		if world != null else Dice.looks)
	return rng.randi_range(0, _pot.size() - 1)


## Removes one random stack from the pot and returns it brewed at `copies + 1`.
func brew_next() -> Dictionary:
	if _pot.is_empty():
		return {}
	var idx := pick_next_index()
	var entry: Dictionary = _pot[idx]
	_pot.remove_at(idx)
	_serial += 1
	return {
		"name": "CauldronPage%d" % _serial,
		"page": String(entry["page"]),
		"copies": int(entry["copies"]) + 1,
	}


## Releases a brewed page so it hovers directly above the cauldron, pickable with Tab.
func release_page(pickup_name: String, page: String, copies: int) -> void:
	_free_hover_pickup()
	active_page = page
	active_copies = maxi(1, copies)
	state = HOVERING
	timer = HOVER_SECONDS
	# Remove matching stack on clients where brew_next() was not called locally.
	if Net.online() and not Net.is_host():
		for i in _pot.size():
			if _pot[i]["page"] == page:
				_pot.remove_at(i)
				break
	if world != null:
		var held: Array[String] = []
		for _i in active_copies:
			held.append(page)
		var hover_pos := global_position + Vector2(0.0, -(HOVER_HEIGHT - PagePickup.FLOAT))
		var pickup: PagePickup
		if world.flies():
			var fp := FallingPage.new()
			fp.home = hover_pos
			fp.rate = 0.0
			fp.box = world.fly_box()
			world.scenery.timed.append(fp)
			pickup = fp
		else:
			pickup = PagePickup.new()
		pickup.name = pickup_name
		pickup.page = page
		pickup.sealed = ""
		if active_copies > 1:
			pickup.spoils.assign(held)
			pickup.fan = true
		pickup.position = hover_pos
		pickup.picked_up.connect(_on_hover_picked_up)
		world.add_child(pickup)
		_hover_pickup = pickup
		var color := _color_of(page)
		Fx.burst(world, global_position + Vector2(0.0, -HOVER_HEIGHT), color, 18, 130.0, 0.55, true)
		Sfx.cue("page_pickup", "rustle", pot_mouth(), -4.0)
		MatchRecorder.event(world, "cauldron", {
			"kind": "brewed",
			"page": page,
			"copies": active_copies,
			"x": int(global_position.x),
			"y": int(global_position.y),
		})
	_refresh_visual()


## Sinks an unclaimed hovering page back into the cauldron with its brewed `copies`.
func sink_active() -> void:
	if state != HOVERING and active_page == "":
		return
	var page := active_page
	var copies := active_copies
	_free_hover_pickup()
	active_page = ""
	active_copies = 0
	if page != "" and copies > 0:
		add_to_pot(page, copies, false)
	state = SIMMERING if not _pot.is_empty() else COLD
	timer = SIMMER_SECONDS if state == SIMMERING else 0.0
	if world != null:
		Fx.burst(world, pot_mouth(), _color_of(page), 12, 95.0, 0.45, true)
		MatchRecorder.event(world, "cauldron", {
			"kind": "sunk",
			"page": page,
			"copies": copies,
			"x": int(global_position.x),
			"y": int(global_position.y),
		})
	_refresh_visual()


## Marks the hovering brewed page as claimed by `wizard_id`.
func mark_taken(wizard_id: int) -> void:
	if state != HOVERING:
		return
	var page := active_page
	var copies := active_copies
	_free_hover_pickup()
	active_page = ""
	active_copies = 0
	state = SIMMERING if not _pot.is_empty() else COLD
	timer = SIMMER_SECONDS if state == SIMMERING else 0.0
	if world != null:
		MatchRecorder.event(world, "cauldron", {
			"kind": "taken",
			"wizard_id": wizard_id,
			"page": page,
			"copies": copies,
			"x": int(global_position.x),
			"y": int(global_position.y),
		})
	_refresh_visual()


func _on_hover_picked_up(wizard_id: int) -> void:
	mark_taken(wizard_id)
	if Net.online() and Net.is_host() and world != null:
		Net.send(world, &"_cauldron_taken", [wizard_id])


func _free_hover_pickup() -> void:
	if _hover_pickup != null and is_instance_valid(_hover_pickup):
		if _hover_pickup.picked_up.is_connected(_on_hover_picked_up):
			_hover_pickup.picked_up.disconnect(_on_hover_picked_up)
		if not _hover_pickup.is_queued_for_deletion():
			_hover_pickup.queue_free()
	_hover_pickup = null


func _physics_process(delta: float) -> void:
	_t += delta
	if _brew != null:
		_brew.frame = int(_t * BREW_FPS) % BREW_FRAMES
	if state == COLD:
		return
	if _light != null:
		var pulse := 0.85 + 0.15 * sin(_t * (5.0 if state == HOVERING else 3.0))
		_light.energy = (1.05 if state == HOVERING else 0.65) * pulse
	timer = maxf(timer - delta, 0.0)
	if _label != null:
		_label.visible = state == HOVERING
		if state == HOVERING:
			_label.text = "%ds" % ceili(timer)
	if Net.online() and not Net.is_host():
		return
	if timer > 0.0:
		return
	if state == SIMMERING:
		if _pot.is_empty():
			state = COLD
			_refresh_visual()
			return
		var brewed := brew_next()
		release_page(String(brewed["name"]), String(brewed["page"]), int(brewed["copies"]))
		if world != null:
			Net.send(world, &"_cauldron_release",
				[String(brewed["name"]), String(brewed["page"]), int(brewed["copies"])])
	elif state == HOVERING:
		sink_active()
		if world != null:
			Net.send(world, &"_cauldron_sink", [])


func _refresh_visual() -> void:
	if _brew == null or _light == null or _sparks == null:
		return
	if state == COLD:
		_brew.modulate = COLD_BREW
		_light.energy = 0.0
		_sparks.emitting = false
		if _label != null:
			_label.visible = false
		return
	var shown_page := active_page if active_page != "" else (
		String(_pot[0]["page"]) if not _pot.is_empty() else "")
	var color := _color_of(shown_page)
	_brew.modulate = color.lightened(0.2)
	_light.color = color
	_sparks.color = color.lightened(0.15)
	_sparks.emitting = true
	if _label != null:
		_label.visible = state == HOVERING


func _color_of(page: String) -> Color:
	if SpellData.spells.has(page):
		return SpellData.SCHOOL_COLORS[SpellData.spells[page].school]
	return CHANT_BREW
