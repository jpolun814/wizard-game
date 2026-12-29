class_name VoidPage
extends Node2D

## A page (or stack of copies of one page) erupting out of the void portal. It tumbles upward and
## outward under gravity, lands on the floor, and turns into a normal known PagePickup (gesture in
## the school's color for spells, text-line look for chants).

const GRAVITY := 680.0
const TUMBLE_RATE := 14.0
const MAX_FLIGHT := 6.0

var pickup_name := ""
var page := ""
var copies := 1
var vel := Vector2.ZERO
var target_spot := Vector2.INF
var _t := 0.0
var _sprite: Sprite2D
var _world: World


## Deterministically simulates the landing spot on the server so clients settle at the exact same
## world position regardless of packet latency or terrain changes mid-flight (#475 Phase C).
static func predict_landing(world: World, from: Vector2, velocity: Vector2) -> Vector2:
	var pos := from
	var v := velocity
	var t := 0.0
	var dt := 1.0 / 60.0
	while t < MAX_FLIGHT:
		t += dt
		v.y += GRAVITY * dt
		var next := pos + v * dt
		if world != null and world.flies():
			var box := world.fly_box()
			if t > 1.1 or not box.grow(-32.0).has_point(next):
				return next.clamp(box.position + Vector2(40.0, 40.0), box.end - Vector2(40.0, 40.0))
		elif world != null and v.y > 0.0 and world.in_rock(next + Vector2(0.0, 8.0)):
			return world.floor_under(pos)
		pos = next
	return world.floor_under(pos) if world != null else pos


static func launch(world: World, p_name: String, p_page: String, p_copies: int,
		from: Vector2, velocity: Vector2, land_at := Vector2.INF) -> VoidPage:
	var vp := VoidPage.new()
	vp.pickup_name = p_name
	vp.page = p_page
	vp.copies = maxi(1, p_copies)
	vp.vel = velocity
	vp.target_spot = land_at
	vp._world = world
	vp.position = from
	world.add_child(vp)
	return vp


func _ready() -> void:
	z_index = 4
	_sprite = Sprite2D.new()
	_sprite.texture = PagePickup.TUMBLE
	_sprite.hframes = PagePickup.TUMBLE_FRAMES
	if SpellData.spells.has(page):
		var glow: Color = SpellData.SCHOOL_COLORS[SpellData.spells[page].school]
		var mat := ShaderMaterial.new()
		mat.shader = PagePickup.OUTLINE
		mat.set_shader_parameter("outline_color", glow.lightened(0.2))
		_sprite.material = mat
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	_t += delta
	_sprite.frame = int(_t * TUMBLE_RATE) % PagePickup.TUMBLE_FRAMES
	vel.y += GRAVITY * delta
	var next := position + vel * delta
	var landed := false
	if _world != null and _world.flies():
		var box := _world.fly_box()
		if _t > 1.1 or not box.grow(-32.0).has_point(next):
			next = next.clamp(box.position + Vector2(40.0, 40.0), box.end - Vector2(40.0, 40.0))
			landed = true
	elif _world != null and vel.y > 0.0 and _world.in_rock(next + Vector2(0.0, 8.0)):
		next = _world.floor_under(position)
		landed = true
	elif _t >= MAX_FLIGHT:
		if _world != null:
			next = _world.floor_under(next)
		landed = true
	position = next
	if landed:
		if target_spot != Vector2.INF:
			position = target_spot
		_settle()


func _settle() -> void:
	if _world == null or not is_instance_valid(_world):
		queue_free()
		return
	var held: Array[String] = []
	for _i in copies:
		held.append(page)
	if _world.flies():
		var fp := FallingPage.new()
		fp.name = pickup_name
		fp.page = page
		fp.sealed = ""
		if copies > 1:
			fp.spoils.assign(held)
			fp.fan = true
		fp.home = position
		fp.rate = 0.0
		fp.box = _world.fly_box()
		_world.scenery.timed.append(fp)
		_world.add_child(fp)
	else:
		var pickup := PagePickup.new()
		pickup.name = pickup_name
		pickup.page = page
		pickup.sealed = ""
		if copies > 1:
			pickup.spoils.assign(held)
			pickup.fan = true
		pickup.position = position
		_world.add_child(pickup)
	Fx.burst(_world, position + Vector2(0.0, -PagePickup.FLOAT * 0.5),
		PagePickup.CHANT_COLOR if not SpellData.spells.has(page)
		else SpellData.SCHOOL_COLORS[SpellData.spells[page].school],
		8, 80.0, 0.4, true)
	queue_free()
