extends Node

## Things seen going wrong for an AI wizard in a room (docs/handoff/23_movement_planning.md, section 21): it did not see that an obstacle in a room was gone,
## it called a falling spell down on its own head, it pictured a throw wrongly where the way up skims a ledge, and once it had fallen nothing could touch it again.

var _bad := 0


## Walks only the way its brain has set out on over the pit, and sets out when there is none.
class CrossingBrain extends WizardBrain:
	var mind: WizardBrain
	var crossing := {}
	var gave_up := false

	func think(delta: float) -> void:
		mind.go.tick_thought(delta)
		if mind.go.active():
			wizard.walk(mind.go.go(delta))
			return
		wizard.walk(0.0)
		mind.react = 0.0
		if mind.gates.cannot.has(crossing["key"]):
			gave_up = true
		elif not gave_up and wizard.is_on_floor() and not wizard.pen.active():
			mind.gates.cross_by_plan(crossing)


## Level ground with one ledge five rows up, and nothing in the way: the tutorial's room with its own things left out.
class LedgeRoom extends Tutorial:
	const LEDGE_COL := 580   # from this column the ground stands higher
	const LOW := 1.0         # rows below the flat line, before the ledge
	const HIGH := -4.0       # and on it

	func _build_map() -> Variant:
		var heights := PackedFloat32Array()
		heights.resize(ArenaGen.right_wall - ArenaGen.FIRST_COL)
		for col in range(ArenaGen.FIRST_COL, ArenaGen.right_wall):
			heights[col - ArenaGen.FIRST_COL] = HIGH if col >= LEDGE_COL else LOW
		return ArenaGen.build(_rng, heights)

	func _add_ponds() -> void:
		pass

	func _add_targets() -> void:
		pass


class HeldBrain extends WizardBrain:
	var dir := 0.0

	func think(_delta: float) -> void:
		wizard.walk(dir * 3000.0)


func _verdict(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good:
		_bad += 1


func _frames(count: int) -> void:
	for k in count:
		await get_tree().physics_frame


func _ready() -> void:
	await _seen()
	_supposed()
	await _over_the_unseen()
	await _two_tolls()
	await _cornered()
	await _gates()
	await _throw()
	await _fallen()
	await _orphan()
	print("%d failed" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


## In a room as in a world, it knows of an obstacle only once it has had it on its screen; and a room's list holds no creatures, as a world's holds none.
func _seen() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(20)
	var wizard := room.player
	wizard.human = false
	wizard.ensure_caster()
	room.read_room(Vector2i(floori(wizard.global_position.x / 32.0), floori(wizard.global_position.y / 32.0)))
	wizard.nav = room.nav
	var brain := WizardBrain.new(wizard)
	wizard.brain = HeldBrain.new(wizard)
	var walls := room.closed_gates().filter(func(gate: Dictionary) -> bool: return gate["kind"] == "wall")
	var is_wall := func(gate: Dictionary) -> bool: return gate["kind"] == "wall"
	wizard.eyes.snap()
	brain.notice.look()
	_verdict(walls.size() == 1 and not brain.notice.gates().any(is_wall), "a wall far off the screen is not known of")
	_verdict(not room.closed_gates().any(func(gate: Dictionary) -> bool: return gate.has("mob") or gate["kind"] in ["creature", "giant"]), "a room lists no creatures")
	if walls.size() == 1:
		wizard.global_position = Vector2(walls[0]["target"].x - 200.0, walls[0]["target"].y)
		wizard.velocity = Vector2.ZERO
		await _frames(2)
		wizard.eyes.snap()
		brain.notice.look()
		_verdict(brain.notice.gates().any(is_wall), "and is once it has been on the screen")
		wizard.global_position += Vector2(-2000.0, 0.0)
		await _frames(2)
		wizard.eyes.snap()
		brain.notice.look()
		_verdict(brain.notice.gates().any(is_wall), "and is remembered when it has gone from the screen")
	room.queue_free()
	await _frames(5)


## What it supposes lies past what it has seen has nothing in it of what really lies there.
func _supposed() -> void:
	var cells := TileGrid.new(Vector2i(40, 10))
	for c in 40:
		cells.put(Vector2i(c, 8), ArenaGen.STONE)
	cells.put(Vector2i(30, 2), ArenaGen.STONE)  # something that stands where it has not looked
	var map := MoveMap.new(cells, 10)
	var supposed := map.supposing(Rect2i(0, 0, 40, 10), func(tile: Vector2i) -> bool: return tile.x < 12, 1, 24, 6)
	_verdict(supposed.solid(Vector2i(5, 8)) and not supposed.solid(Vector2i(30, 2)), "what it supposes past what it has seen holds nothing of what is really there")
	_verdict(supposed.solid(Vector2i(30, 7)) and not supposed.solid(Vector2i(30, 6)), "and there is ground to come down on, at the row it began from")


## A pit far wider than it can see across: it sets out over it all the same, looking for the landing on the way, and what it drew in a fall it does not draw again.
func _over_the_unseen() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(20)
	var wizard := room.player
	wizard.human = false
	wizard.ensure_caster()
	wizard.ledger = Ledger.new()
	for page in ["Rocket Jump", "Featherfall", "Push"]:
		wizard.ledger.learn(page)
	var edge := Tutorial.GAP_SPAN.x - 4
	var down := PhysicsRayQueryParameters2D.create(Vector2(ArenaGen.column_x(edge), -3000.0), Vector2(ArenaGen.column_x(edge), 3000.0), 1)  # the floor at the pit's near edge
	wizard.global_position = wizard.get_world_2d().direct_space_state.intersect_ray(down)["position"] + Vector2(0.0, -4.0)
	wizard.velocity = Vector2.ZERO
	await _frames(20)
	var from := Vector2i(edge, floori((wizard.global_position.y - 4.0) / 32.0))
	room.read_room(from)
	wizard.nav = room.nav
	var held := CrossingBrain.new(wizard)
	held.mind = WizardBrain.new(wizard)
	wizard.brain = held
	var to := wizard.nav.nearest(Vector2i(Tutorial.GAP_SPAN.y + 4, from.y), true)
	held.mind.route.set_path(wizard.nav.path(wizard.nav.nearest(from, true), to))
	var left := (Tutorial.GAP_SPAN.x * 32.0)
	for crossing: Dictionary in room.crossings():
		if crossing.has("span") and (crossing["span"] as Rect2).position.x < left + 64.0 and (crossing["span"] as Rect2).end.x > left + 64.0:
			held.crossing = crossing
	_verdict(not held.crossing.is_empty() and not wizard.eyes.rect().has_point(MoveMap.feet(to)), "the far side of the wide pit is off its screen")
	if not held.crossing.is_empty():
		wizard.eyes.snap()
		held.mind.explore.note_sights(0.0)
		var before := wizard.casts_made
		var farthest := wizard.global_position.x
		var over := (Tutorial.GAP_SPAN.y + 1) * 32.0  # the far brink
		for k in 1800:
			await get_tree().physics_frame
			farthest = maxf(farthest, wizard.global_position.x)
			if wizard.global_position.x > over and wizard.is_on_floor():
				break
		_verdict(wizard.casts_made > before and wizard.global_position.x > over and wizard.is_on_floor(), "it sets out over it by its spells and gets across (farthest column %.1f, brink %.0f, %s)" % [farthest / 32.0, over / 32.0, held.mind.go.last_miss])
		held.mind.go.fell()
		_verdict(not held.mind.go.failed.is_empty() and not held.mind.go.active(), "and after a fall does not trust again to what it drew")
	room.queue_free()
	await _frames(5)


## Statues watch the way up to a pit: one leap of the way passes over both, and both are known by it.
func _two_tolls() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(20)
	var wizard := room.player
	room.read_room(Vector2i(Tutorial.PIT_THREE.x - 24, 5))
	wizard.nav = room.nav
	var brain := WizardBrain.new(wizard)
	var from := wizard.nav.nearest(Vector2i(Tutorial.PIT_THREE.x - 3, 5), true)
	var to := wizard.nav.nearest(Vector2i(Tutorial.PIT_THREE.x + 6, 5), true)
	var keys := brain.gates.tolls_between(from, to)
	_verdict(keys.size() >= 2, "a leap over a watched pit names the watch and the pit (%s)" % [keys])
	room.queue_free()
	await _frames(5)


## Nearly beaten, a rival close and a wall at its back: it runs out past the rival, and does not push and hop at the wall.
func _cornered() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(30)
	var wizard := room.player
	wizard.human = false
	wizard.ensure_caster()
	wizard.ledger = Ledger.new()
	var foe := room.add_wizard(PartsLook.seeded_look(11), wizard.global_position)
	foe.brain = HeldBrain.new(foe)
	wizard.global_position += Vector2(140.0, 0.0)
	var held := HeldBrain.new(wizard)
	wizard.brain = held
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(32.0, 400.0)
	wall.add_child(shape)
	wall.position = wizard.global_position + Vector2(40.0, -190.0)
	room.add_child(wall)
	await _frames(10)
	var mind := WizardBrain.new(wizard)
	mind.opponent = foe
	mind.strength = 0.1
	wizard.max_stamina = 30.0
	var farthest := INF  # how far past the rival it got, the way out (negative is past)
	for k in 240:
		wizard.brain = held
		var run := mind.combat.footwork(1.0 / 60.0, foe.center() - wizard.center(), true)
		held.dir = run / 3000.0
		await get_tree().physics_frame
		farthest = minf(farthest, wizard.global_position.x - foe.global_position.x)
	_verdict(farthest < -40.0, "cornered and nearly beaten, it gets out past its rival (nearest it came to the way out: %.0f px, below 0 is past them)" % farthest)
	room.queue_free()
	await _frames(5)


func _gates() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(20)
	var wizard := room.player
	wizard.human = false
	wizard.ensure_caster()
	room.read_room(Vector2i(floori(wizard.global_position.x / 32.0), floori(wizard.global_position.y / 32.0)))
	wizard.nav = room.nav
	var brain := WizardBrain.new(wizard)
	var walls := room.closed_gates().filter(func(gate: Dictionary) -> bool: return gate["kind"] == "wall")
	_verdict(walls.size() == 1 and not brain.gates.gate_open(walls[0]["entry"]), "a wall that stands is a gate")
	var near: Vector2 = wizard.global_position + Vector2(50.0, 0.0)
	var far: Vector2 = wizard.global_position + Vector2(300.0, 0.0)
	_verdict(brain.gates.stand_clear(SpellData.SPELLS["Stonefall"], near) < 0.0, "it steps back before it drops a boulder close to itself")
	_verdict(brain.gates.stand_clear(SpellData.SPELLS["Stonefall"], far) == 0.0, "and drops it from well off")
	_verdict(brain.gates.stand_clear(SpellData.SPELLS["Ignite"], near) == 0.0, "a bolt needs no such room")
	if walls.size() == 1:
		for node: Node in walls[0]["entry"]["nodes"]:
			node.queue_free()
		await _frames(2)
		_verdict(brain.gates.gate_open(walls[0]["entry"]), "a wall that has come down is seen to be down")
		_verdict(not room.closed_gates().any(func(gate: Dictionary) -> bool: return gate["kind"] == "wall"), "and is no longer a gate")
	room.queue_free()
	await _frames(5)


## A throw up a ledge that skims the lip of the ledge: where the AI pictures it coming down, and where it does.
func _throw() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	room.set_script(LedgeRoom)
	add_child(room)
	await _frames(30)
	var wizard := room.player
	wizard.human = false
	wizard.ensure_caster()
	room.read_room(Vector2i(571, 6))
	wizard.nav = room.nav
	var held := HeldBrain.new(wizard)
	wizard.brain = held
	var from := Vector2(18300.0, MoveMap.feet(Vector2i(571, 6)).y)  # (from here the feet pass just under the lip)
	var effect := {}
	for part: Dictionary in SpellData.SPELLS["Push"].parts:
		for one: Dictionary in part["does"]:
			if one["do"] == "throw":
				effect = one
	var impulse := Motion.thrown(effect, Vector2(1.0, -1.0).normalized())
	wizard.global_position = from + Vector2(0.0, -20.0)
	await _frames(20)
	held.dir = 1.0
	await _frames(1)
	var start := wizard.global_position
	var body := MoveBody.new()
	body.map = room.nav.ground()
	body.at = Vector2(start.x, from.y)
	body.grounded = true  # (it stands, walking, as the wizard does when the throw takes it)
	body.thrown(impulse)
	body.fly(1.0, 0.7)
	wizard.push(impulse)
	await _frames(42)
	var real := wizard.global_position
	_verdict(body.at.distance_to(real) < 48.0 and real.x > from.x + 400.0, "a throw that skims a ledge is pictured going where it does (at column %.1f, pictured %.1f)" % [real.x / 32.0, body.at.x / 32.0])


## Brought back after a fall, a wizard a brain plays is still there to be touched.
func _fallen() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(20)
	var wizard := room.player
	wizard.human = false
	wizard.ensure_caster()  # (a brain's wizard draws, so it has one)
	wizard.brain = HeldBrain.new(wizard)
	var layer := wizard.collision_layer
	for fall in 2:
		wizard.take_damage(1000, false)
		await _frames(30)
		_verdict(not wizard.dead and wizard.collision_layer == layer, "after fall %d it can still be touched (layer %d)" % [fall + 1, wizard.collision_layer])
	room.queue_free()
	await _frames(5)


## A shot flies on after the one who fired it has gone from the world (a fallen AI wizard fades away). Any error it prints fails this check.
func _orphan() -> void:
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	await _frames(20)
	var shooter := room.add_wizard(PartsLook.seeded_look(7), room.player.global_position + Vector2(0.0, -200.0))
	var shot: Projectile = load(SpellData.SPELLS["Ignite"].effect_path).new()
	shot.caster = shooter
	room.add_child(shot)
	shot.setup("Ignite", shooter.center(), 0.0)
	shooter.queue_free()
	await _frames(10)
	_verdict(true, "a shot whose caster has gone flies on")
	room.queue_free()
	await _frames(5)
