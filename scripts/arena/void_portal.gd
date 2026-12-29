class_name VoidPortal
extends Node2D

## Manages the current world's shared void for sacrificed pages.
## When the first page enters an empty void, a wait timer starts (`WAIT_SECONDS`). When it ends, a
## portal opens above a random open spot with a countdown (`COUNTDOWN_SECONDS`) and an edge arrow.
## Anything sacrificed while the countdown runs joins that eruption. When the countdown ends, every
## sacrificed spell erupts upward and outward as one stack. The void clears when the world ends.

enum {IDLE, WAITING, OPEN}

## Tunable timers (starting values from #468).
const WAIT_SECONDS := 15.0
const COUNTDOWN_SECONDS := 15.0
const PORTAL_HEIGHT := 280.0
const ERUPT_SPEED_MIN := 180.0
const ERUPT_SPEED_MAX := 380.0
const ERUPT_HALF_ANGLE := deg_to_rad(68.0)

var world: World
var state := IDLE
var timer := 0.0
var _void: Array[Dictionary] = []  # [{"page": String, "copies": int}]
var _serial := 0
var _portal: Portal
var _label: Label


func _init(owner_world: World) -> void:
	world = owner_world


func _exit_tree() -> void:
	clear()


## Empties the void and closes any open portal. Called when the world ends.
func clear() -> void:
	_void.clear()
	state = IDLE
	timer = 0.0
	_close_visual()


## How many distinct stacks are currently waiting in the void.
func stack_count() -> int:
	return _void.size()


## Adds a sacrificed spell and all its copies as a single stack (merging with an existing stack of
## the same spell if one is already waiting).
func add_to_void(page: String, copies: int) -> void:
	if copies <= 0 or page == "":
		return
	var found := false
	for entry: Dictionary in _void:
		if entry["page"] == page:
			entry["copies"] = int(entry["copies"]) + copies
			found = true
			break
	if not found:
		_void.append({"page": page, "copies": copies})
	if state == IDLE:
		state = WAITING
		timer = WAIT_SECONDS


func _physics_process(delta: float) -> void:
	if state == IDLE:
		return
	timer = maxf(timer - delta, 0.0)
	if state == OPEN and _label != null:
		_label.text = "%ds" % ceili(timer)
	if Net.online() and not Net.is_host():
		return
	if timer > 0.0:
		return
	if state == WAITING:
		var spot := _pick_spot()
		open_at(spot)
		Net.send(world, &"_open_void_portal", [spot])
	elif state == OPEN:
		var launches := _build_launches()
		erupt(launches)
		Net.send(world, &"_erupt_void_portal", [launches])


## Opens the void portal visual and begins the countdown at `spot`.
func open_at(spot: Vector2) -> void:
	_close_visual()
	state = OPEN
	timer = COUNTDOWN_SECONDS
	global_position = spot
	add_to_group(&"void_portals")
	_portal = Portal.new()
	_portal.scale = Vector2.ONE * 0.2
	_portal.z_index = 5
	_portal.rotation = PI * 0.5
	_portal.collision_mask = 0
	add_child(_portal)
	_portal.open()
	var tw := create_tween()
	tw.tween_property(_portal, "scale", Vector2.ONE * 1.6, 0.45) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_label = Label.new()
	_label.add_theme_font_override("font", Lettering.PIXEL)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color("#d8b4ff"))
	_label.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.14))
	_label.add_theme_constant_override("outline_size", 5)
	_label.position = Vector2(-60.0, -70.0)
	_label.size = Vector2(120.0, 30.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.text = "%ds" % ceili(timer)
	add_child(_label)
	Sfx.cue("arrival_portal", "portal_open", global_position, -4.0)
	var hud := world.get_node_or_null("Hud") as Hud if world != null else null
	if hud != null:
		hud.banner("Void Portal", "Erupts in %ds" % roundi(COUNTDOWN_SECONDS))


## Erupts all queued stacks using the provided deterministic launch list from the host.
func erupt(launches: Array) -> void:
	var origin := global_position
	_void.clear()
	state = IDLE
	timer = 0.0
	if _portal != null:
		Fx.burst(world, origin, Color("#b880ff"), 28, 240.0, 0.8, true)
		Sfx.cue("arrival_portal", "portal_open", origin, -2.0)
	_close_visual()
	for item: Dictionary in launches:
		var land_at: Vector2 = item.get("to", Vector2.INF)
		VoidPage.launch(world, String(item["name"]), String(item["page"]),
			int(item["copies"]), origin, item["vel"] as Vector2, land_at)


func _build_launches() -> Array:
	var rng := Dice.at(world).of(["void_erupt", world.state.stage, _serial])
	var out: Array = []
	for entry: Dictionary in _void:
		_serial += 1
		var angle := rng.randf_range(-ERUPT_HALF_ANGLE, ERUPT_HALF_ANGLE) - PI * 0.5
		var speed := rng.randf_range(ERUPT_SPEED_MIN, ERUPT_SPEED_MAX)
		var vel := Vector2.from_angle(angle) * speed
		out.append({
			"name": "VoidPage%d" % _serial,
			"page": entry["page"],
			"copies": entry["copies"],
			"vel": vel,
			"to": VoidPage.predict_landing(world, global_position, vel),
		})
	return out


func _pick_spot() -> Vector2:
	var rng := Dice.at(world).of(["void_spot", world.state.stage, _serial])
	if world.flies():
		var box := world.fly_box().grow(-120.0)
		return Vector2(rng.randf_range(box.position.x, box.end.x),
			rng.randf_range(box.position.y, box.end.y))
	var floors: PackedInt32Array = world.graph.surface["floor"]
	var first := SurfaceGen.MARGIN + 10
	var last := maxi(first + 1, floors.size() - SurfaceGen.MARGIN - 10)
	var col := rng.randi_range(first, last)
	var ground := world.floor_under(Vector2((col + 0.5) * World.TILE,
		floors[clampi(col, 0, floors.size() - 1)] * World.TILE - 40.0))
	var height := 0.0
	while height < PORTAL_HEIGHT and not world.in_rock(ground + Vector2(0.0, -height - 32.0)):
		height += 16.0
	height = maxf(height, 96.0)
	return ground + Vector2(0.0, -height)


func _close_visual() -> void:
	if is_in_group(&"void_portals"):
		remove_from_group(&"void_portals")
	if _portal != null and is_instance_valid(_portal):
		var old := _portal
		_portal = null
		var tw := create_tween()
		tw.tween_property(old, "scale", Vector2.ONE * 0.05, 0.35)
		tw.tween_callback(old.queue_free)
	if _label != null and is_instance_valid(_label):
		_label.queue_free()
		_label = null
