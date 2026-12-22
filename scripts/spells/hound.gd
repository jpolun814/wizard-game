class_name Hound
extends Mob

## Bloodhound: it runs to the nearest page that would teach its master something, takes it up and
## brings it back to their feet, to be read as any page is. It is a creature like any other to the
## world's laws (the group "mobs"): it has no attack and no protection, and where it dies the page
## it carried stays. It runs a map of its own (`WorldNav.for_leaps`: longer leaps than a wizard's,
## and water it swims), jumping each move on an arc worked out for it. A page it cannot find a way
## to it passes over for the next.
##
## The master's machine drives it and says where it is; the others show it.

const RUN := 400.0
const LEAP := Vector3i(5, 7, 12)  # its leaps in tiles: rows, columns, columns on the level
const OVER := 36.0             # pixels a leap rises over the higher of its two ends
const BODY := Vector2(30.0, 22.0)
const TILE := float(ArenaGen.TILE)
const GIVE_UP := 3.0           # seconds for one move before it looks for a way again
const TRIES := 3               # ways it tries before it passes a page over
const NEAR_PAGE := Vector2(24.0, 48.0)
const HOME := 40.0             # as near to its master as it brings the page
const HOME_MOVED := 96.0       # its master gone this far, it looks for a new way back
const LOOK_AGAIN := 0.5        # seconds between searches for a way
const PLATFORMS := 5           # the physics layer of the floors one can drop through
const DROP_SECONDS := 0.35     # how long it lets go of one to fall through it
const DANGER_TOLL := 40.0      # tiles of walking it would sooner go than through a danger
const DANGER_SPAN := 6         # tiles round a danger's middle that are asked about
const WATCH_AHEAD := 4         # moves of its way it keeps an eye on for new danger
const PORTAL_REACH := Vector2(48.0, 64.0)
const MOUTH := Vector2(21.0, -15.0)  # where it holds a page, from its feet, facing right
const PADDLE := 140.0          # how fast it comes up to the surface
const FADE := 0.6
const FRAMES := 4
const RUN_RATE := 12.0
const PICTURE := preload("res://art/mobs/hound.png")
const SCENE := "res://scenes/hound.tscn"

var caster: Wizard
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var page: PagePickup       # the page it is after or holds
var carrying := false
var _nav: WorldNav         # the map it runs, as it was at its last search
var _danger := {}          # tile -> true, the dangers it knew of at its last search
var _path: Array[Vector2i] = []
var _next := 0
var _goal := Vector2.ZERO  # what the path leads to
var _leg := 0.0            # seconds on this move
var _leapt := false
var _fails := 0
var _passed := {}          # pages it can find no way to
var _wait := 0.0
var _gone := 0.0           # above zero once it is leaving
var _dropping := 0.0       # above zero while it falls through a platform
var _share := 0.0


## The nearest page to a point that would teach this wizard something and that no other hound is
## after, or null. A false page is not one, nor is a page already at its master's feet.
static func pick(tree: SceneTree, master: Wizard, point: Vector2, passed := {}) -> PagePickup:
	var taken := {}
	for other in tree.get_nodes_in_group("hounds"):
		if is_instance_valid(other.page):
			taken[other.page] = true
	return SpellTargets.nearest_to(tree.get_nodes_in_group("pages").filter(
		func(each: PagePickup) -> bool:
			return (not each is Mirage and not each.is_queued_for_deletion() and not taken.has(each)
				and not passed.has(each) and each.gives(master.ledger)
				and not each.is_under(master))), point) as PagePickup


## The tiles of water a map lets it stand on: all that lies under the surface of each pool.
static func water_tiles(tree: SceneTree) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if pond.lava:
			continue
		var box := pond.region()
		for column in range(floori(box.position.x / TILE), ceili(box.end.x / TILE)):
			var x := (column + 0.5) * TILE
			for row in range(floori(box.position.y / TILE), ceili(box.end.y / TILE)):
				if pond.wet_at(Vector2(x, (row + 0.75) * TILE)):
					out.append(Vector2i(column, row))
	return out


## The map a hound runs in this place, or null where there is none. It is made when first asked
## for (a world asks as it loads, so no cast has to wait for it), and again once the ground has
## been dug.
static func map_of(arena: Arena) -> WorldNav:
	var ways := arena.nav
	if ways == null or not ways.has_ground():
		return null
	var tree := arena.get_tree()
	return ways.for_leaps(LEAP, func() -> Array[Vector2i]: return water_tiles(tree))


func _ready() -> void:
	kind = "hound"
	shared = true  # its fall is said to every machine
	add_child(_status)
	for group: String in ["mobs", "hounds", "danger"]:
		add_to_group(group)
	max_hp = roundi(Spell.grown_for("Bloodhound", "health", (kinds[kind] as MobKind).hp, level))
	hp = max_hp
	_spawn = 0.0
	_overlay = Node2D.new()
	_overlay.z_index = 10
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", RUN_RATE)
	var wide := float(PICTURE.get_width()) / FRAMES
	for k in FRAMES:
		var frame := AtlasTexture.new()
		frame.atlas = PICTURE
		frame.region = Rect2(k * wide, 0.0, wide, PICTURE.get_height())
		frames.add_frame("default", frame)
	_visual.sprite_frames = frames
	_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_visual.offset = Vector2(0.0, -PICTURE.get_height() * 0.5)
	_set_walker_body(BODY)
	_apply_material()
	_visual.play("default")
	net_position = global_position
	Sfx.cue("Bloodhound", "bark", global_position, -4.0)


func _physics_process(delta: float) -> void:
	if _gone > 0.0:
		_gone += delta
		modulate.a = 1.0 - _gone / FADE
		if _gone >= FADE:
			queue_free()
		return
	Substances.live(self, delta)
	if _dead:
		return
	if puppet:
		velocity = (net_position - global_position) / maxf(delta, 0.001) * 0.25
		facing = net_facing
		global_position = global_position.lerp(net_position, 0.25)
		_hold_the_page()
		return
	if not is_instance_valid(caster) or caster.dead:
		_leave()
		return
	if not _held(delta):
		_run(delta)
	_hold_the_page()
	_share -= delta
	if _share <= 0.0:
		_share = 0.05
		Net.send(self, &"_at", [global_position, facing])


## Ice, or a Faint, holds it where it is: it only falls and slides, as any creature does. True while
## it does.
func _held(delta: float) -> bool:
	_drift = _drift.move_toward(Vector2.ZERO, 900.0 * delta)
	if _fainted:
		_faint_left -= delta
		if _faint_left <= 0.0 and not faint_stays:
			_fainted = false
			stamina = GET_UP
	if not (is_frozen() or _fainted):
		return false
	_fall(delta)
	velocity.x = _knock_x + _drift.x
	move_and_slide()
	_knock_x = move_toward(_knock_x, 0.0, KNOCK_DECAY * delta)
	_leg = 0.0  # being held is not being stuck
	return true


## One tick of the errand: what it is after, the way there, and the move of the way it is on.
func _run(delta: float) -> void:
	_wait -= delta
	if carrying and not is_instance_valid(page):
		_leave()  # read out of its mouth
		return
	if not carrying and not _after_a_page():
		return
	if carrying and global_position.distance_to(caster.global_position) < HOME:
		_put_down(_arena().ground_below(caster.global_position + Vector2(0.0, -8.0)))
		_leave()
		return
	if not carrying and _at_the_page():
		carrying = true
		_path.clear()
		Sfx.cue("Bloodhound", "take", global_position, -6.0)
		Net.send(self, &"_took", [page.get_path()])
		return
	var to := caster.global_position if carrying else page.global_position
	if _wait <= 0.0 and (_next >= _path.size() or _goal.distance_to(to) > HOME_MOVED
			or _danger_ahead()):
		_search(to)
	_move(delta, to)


## Whether it has a page to go for; with none left it goes.
func _after_a_page() -> bool:
	if is_instance_valid(page) and not page.is_queued_for_deletion():
		return true
	page = pick(get_tree(), caster, global_position, _passed)
	_path.clear()
	_fails = 0
	if page == null:
		_leave()
		return false
	return true


func _at_the_page() -> bool:
	var off := page.global_position - global_position
	return absf(off.x) < NEAR_PAGE.x and absf(off.y) < NEAR_PAGE.y


## A way to a point. A page no way leads near is passed over.
func _search(to: Vector2) -> void:
	_wait = LOOK_AGAIN
	_goal = to
	_next = 1
	_leg = 0.0
	_leapt = false
	_path.clear()
	_nav = map_of(_arena())
	if _nav == null or _nav.size() == 0:
		_leave()  # a place with no map of its ways: there is nothing it can do
		return
	var from := _nav.nearest(_tile(global_position), true)
	var end := _nav.nearest(_tile(to))
	if from == WorldNav.NONE:
		return
	if not carrying and _feet(end).distance_to(to) > TILE * 2.5:
		_pass_over()
		return
	_mark_danger()
	_path = _nav.path(from, end, [], [], _toll)
	if _path.is_empty() and not carrying:
		_pass_over()


## The tiles where something would harm it now: asked of everything dangerous, round where it is,
## and of the open portals, which would carry it off its way.
func _mark_danger() -> void:
	_danger.clear()
	for thing in get_tree().get_nodes_in_group("danger"):
		if thing == self or not thing is Node2D:
			continue
		var middle := _tile(thing.global_position)
		for x in range(middle.x - DANGER_SPAN, middle.x + DANGER_SPAN + 1):
			for y in range(middle.y - DANGER_SPAN, middle.y + DANGER_SPAN + 1):
				var tile := Vector2i(x, y)
				if thing.danger_at(_feet(tile) + Vector2(0.0, -12.0)):
					_danger[tile] = true
	for tile in _portal_tiles():
		_danger[tile] = true


## The tiles the open portals stand over.
func _portal_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for portal: Node2D in get_tree().get_nodes_in_group("field_portals"):
		var feet := portal.global_position + Vector2(0.0, Portal.RY)
		for x in range(_tile(feet - PORTAL_REACH).x, _tile(feet + PORTAL_REACH).x + 1):
			for y in range(_tile(feet - PORTAL_REACH).y, _tile(feet).y + 1):
				out.append(Vector2i(x, y))
	return out


## What a move costs it besides its length: much, where it passes through a danger. A leap is
## asked about a tile up, where its arc goes, so that a low danger is leapt rather than walked into.
func _toll(from: Vector2i, to: Vector2i) -> float:
	var row := mini(from.y, to.y) - (1 if absi(to.x - from.x) >= 2 else 0)
	for x in range(mini(from.x, to.x) + 1, maxi(from.x, to.x)):
		if _danger.has(Vector2i(x, row)):
			return DANGER_TOLL
	return DANGER_TOLL if _danger.has(to) else 0.0


## Whether a danger it did not know of (a portal that has opened since) lies on the next few moves
## of its way.
func _danger_ahead() -> bool:
	var portals := _portal_tiles()
	for k in range(_next, mini(_next + WATCH_AHEAD, _path.size())):
		if _danger.has(_path[k]):
			continue
		if portals.has(_path[k]):
			return true
		var point := _feet(_path[k]) + Vector2(0.0, -12.0)
		for thing in get_tree().get_nodes_in_group("danger"):
			if thing != self and thing.danger_at(point):
				return true
	return false


func _pass_over() -> void:
	_passed[page] = true
	page = null


## The move it is on: a walk to the next column, a fall off an edge, or a leap.
func _move(delta: float, to: Vector2) -> void:
	var wet := _wet()
	var pace := 0.0 if _root_time > 0.0 else (RUN * 0.5 if _slow_time > 0.0 else RUN)
	var may_leap := _root_time <= 0.0 and _nojump_time <= 0.0
	var grounded := is_on_floor() or wet
	while _next < _path.size() and grounded and (_reached(_path[_next]) or _over(_path[_next])):
		_next += 1
		_leg = 0.0
		_leapt = false
		_fails = 0
	var target := _feet(_path[_next]) if _next < _path.size() else to
	var off := target - global_position
	if absf(off.x) > (LEAP.z + 2) * TILE or -off.y > (LEAP.x + 2) * TILE:
		# something has carried it off its way (a portal, a blow, a lift): it looks again from here
		# rather than leap farther than it can
		_path.clear()
		_wait = 0.0
		_leg = 0.0
		off = Vector2.ZERO
		target = global_position
	if _next < _path.size():
		_leg += delta
	var from := _path[_next - 1] if _next < _path.size() else _tile(global_position)
	var across := absi(_tile(target).x - from.x)
	var down := _tile(target).y - from.y
	var leaps := _next < _path.size() and ((across >= 2 and down < across) or down <= -2)
	_dropping -= delta
	if grounded and not wet and off.y > TILE * 1.25:
		_dropping = DROP_SECONDS  # the way down lies through what it stands on, if that lets it by
	set_collision_mask_value(PLATFORMS, _dropping <= 0.0)
	if grounded:
		if leaps and not _leapt and may_leap:
			velocity = _arc(off)
			_leapt = true
		else:
			velocity.x = 0.0 if absf(off.x) < 6.0 else signf(off.x) * pace
			_leapt = false
			velocity.y += _gravity * delta
			if is_on_wall() and off.y < -8.0 and may_leap:
				velocity = _arc(off)
	else:
		velocity.y = minf(velocity.y + _gravity * delta, TERMINAL_FALL)
		if not leaps:  # off an edge: straight down onto the tile
			velocity.x = clampf(off.x * 8.0, -pace, pace)
	if wet:
		var surface := _surface()
		if not _leapt:
			velocity.y = clampf((surface - global_position.y) * 8.0, -PADDLE, PADDLE)
	if absf(velocity.x) > 10.0:
		facing = signf(velocity.x)
	velocity.y += _drift.y * delta * 4.0
	var pushed := _knock_x + _drift.x
	velocity.x += pushed
	move_and_slide()
	velocity.x -= pushed
	_knock_x = move_toward(_knock_x, 0.0, 900.0 * delta)
	if _leg > GIVE_UP:
		_path.clear()
		_leg = 0.0
		_fails += 1
		if _fails >= TRIES and not carrying:
			_pass_over()
	var deep := ArenaGen.of(self).world_size.y
	if deep > 0 and global_position.y > deep * TILE:
		_die()  # off the bottom of the world


## The speed that carries it on an arc to a point `off` from it.
func _arc(off: Vector2) -> Vector2:
	var up := maxf(-off.y, 0.0) + OVER
	var seconds := sqrt(2.0 * up / _gravity) + sqrt(2.0 * maxf(up + off.y, 0.0) / _gravity)
	return Vector2(off.x / seconds, -sqrt(2.0 * _gravity * up))


func _wet() -> bool:
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava and pond.wet_at(global_position + Vector2(0.0, -6.0)):
			return true
	return false


func _surface() -> float:
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava and pond.wet_at(global_position + Vector2(0.0, -6.0)):
			return pond.surface_at(global_position.x) + 8.0
	return global_position.y


func _tile(point: Vector2) -> Vector2i:
	return Vector2i((point + Vector2(0.0, -4.0)) / TILE)


func _feet(tile: Vector2i) -> Vector2:
	return Vector2(tile.x + 0.5, tile.y + 1) * TILE


func _reached(tile: Vector2i) -> bool:
	var off := _feet(tile) - global_position
	return absf(off.x) < 14.0 and absf(off.y) < 30.0


## Whether it has stood right over a tile for a while, on ground a little off the tile's floor (a
## ridge or a root the map has not got): that is the tile reached, as a wizard's way has it
## (`WizardRoute.RIDGE_OVER`).
func _over(tile: Vector2i) -> bool:
	var off := _feet(tile) - global_position
	return _leg > 1.0 and absf(off.x) < 14.0 and absf(off.y) < WizardRoute.RIDGE_OVER


func _arena() -> Arena:
	return get_parent() as Arena


func _hold_the_page() -> void:
	if carrying and is_instance_valid(page):
		page.set_carried(true)
		var mouth := global_position + MOUTH * Vector2(facing, 1.0)
		page.global_position = mouth + Vector2(0.0, PagePickup.FLOAT)


func _put_down(at: Vector2) -> void:
	if not carrying:
		return
	carrying = false
	if is_instance_valid(page):
		page.set_carried(false)
		page.global_position = at
		Net.send(self, &"_dropped", [at])
	page = null


## It goes: whatever it holds is left on the ground under it.
func _leave() -> void:
	if _gone > 0.0:
		return
	if not puppet and carrying:
		_put_down(_arena().ground_below(global_position + Vector2(0.0, -8.0)))
	page = null
	_gone = 0.001
	for group: String in ["mobs", "hounds", "danger"]:
		remove_from_group(group)
	collision_layer = 0
	if not puppet:
		Net.send(self, &"_left")


@rpc("authority", "call_remote", "unreliable")
func _at(at: Vector2, face: float) -> void:
	net_position = at
	net_facing = face


@rpc("authority", "call_remote", "reliable")
func _took(path: NodePath) -> void:
	page = get_node_or_null(path) as PagePickup
	carrying = page != null


@rpc("authority", "call_remote", "reliable")
func _dropped(at: Vector2) -> void:
	if is_instance_valid(page):
		page.set_carried(false)
		page.global_position = at
	carrying = false
	page = null


@rpc("authority", "call_remote", "reliable")
func _left() -> void:
	_leave()


## A punch thrown on a machine where it is only shown is passed to the one that drives it (see
## `Eagle.take_damage`).
func take_damage(amount: int, school := "", _shot := false, by: Node = null) -> void:
	if puppet and school == "" and by is Wizard and not (by as Wizard).is_likeness():
		Net.send(self, &"_punched", [amount])
		return
	super.take_damage(amount, school, _shot, by)


@rpc("any_peer", "call_remote", "reliable")
func _punched(amount: int) -> void:
	take_damage(amount)


func _die() -> void:
	if not puppet:
		_put_down(_arena().ground_below(global_position + Vector2(0.0, -8.0)))
	remove_from_group("hounds")
	remove_from_group("danger")
	super._die()


func _animate(_delta: float) -> void:
	_visual.flip_h = facing < 0.0
	_visual.speed_scale = clampf(absf(velocity.x) / RUN, 0.0, 1.0)
	var material := _visual.material as ShaderMaterial
	material.set_shader_parameter("flash", _flash)
	material.set_shader_parameter("flash_color", Color.WHITE)
	material.set_shader_parameter("frozen", 1.0 if is_frozen() else 0.0)


func danger_at(_point: Vector2) -> bool:
	return false
