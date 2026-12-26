class_name Mudslide
extends Node2D

## Mudslide: a U drawn over the ground, the shape of a pit. The ground under it turns to churning
## sand. Anyone who
## walks into it is dragged down: slowed to a crawl and unable to jump.
## A wider U makes a wider pit.

const LIFE := 99999.0  # the mud stays
const TICK := 0.5
const MIN_WIDTH := 60.0
const MAX_WIDTH := 240.0
const DRY_SECONDS := 2.5  # fire beside the pit this long bakes it dry
# how long a pit that rewets stays dry once no fire is beside it
const REWET_SECONDS := 2.5
const GROW_SECONDS := 0.3  # a cast pit spreads out this long, and is drawn once after that
const DEPTH := 18.0  # how far above the surface feet can be and still be caught

const SAND := preload("res://art/props/quicksand.png")
const SCROLL := preload("res://scripts/spells/mud_scroll.gdshader")
const SAMPLES := 17  # ground heights taken across the pit, so the mud follows the slope
const SINK_DEPTH := 14.0  # how deep the mud is drawn under its surface
# and how deep in a pit the world has dug, which fades into the dark of the ground
const DUG_SINK_DEPTH := 30.0


var width := 100.0
var custom_texture: Texture2D
# the jungle's floor: fire bakes it dry only for a while, and then it is mud again
var rewets := false
# for a pit the world digs (the jungle's): the ground's height at SAMPLES points across it, relative
# to its middle, so it need not look at the ground
var planted_ground := PackedFloat32Array()
var _age := 0.0
var _dried := 0.0
var _wet_in := 0.0  # above zero while a pit that rewets lies dry
var _tick := 0.0
# where the pool begins and ends, across it (it stops at a wall and at the edge of a drop, and does
# not hang past them)
var _left := 0.0
var _right := 0.0
# the ground's height under the pit, sampled across it, relative to the pit
var _surface := PackedFloat32Array()
var _peril_box := Rect2()  # worked out once: a pit does not move or change shape
func _ready() -> void:
	var dug := not planted_ground.is_empty()
	if not dug:
		width = clampf(width, MIN_WIDTH, MAX_WIDTH)
	if dug:
		_surface = planted_ground
		_left = -width * 0.5
		_right = width * 0.5
		_age = 1.0  # already there: no growing in
	else:
		global_position = SpellTargets.drawn_ground(get_world_2d(), global_position)
		_lay_on_ground()
	add_to_group("danger")
	add_to_group("lasting")
	add_to_group("touchers")
	z_index = -10 if custom_texture != null else 1
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var churn := ShaderMaterial.new()
	churn.shader = SCROLL
	material = churn
	if not dug:
		Sfx.cue("Mudslide", "mud", global_position, -4.0)
		Fx.debris(get_parent(), global_position, Color("#c8a46a"), 10, 160.0)
	if custom_texture != null:
		return
	# Grains of sand bubbling up from the pit.
	var p := CPUParticles2D.new()
	p.amount = maxi(int((_right - _left) / 6.0), 3)
	p.lifetime = 0.8
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.position.x = (_left + _right) * 0.5
	p.emission_rect_extents = Vector2((_right - _left) * 0.42, 2)
	p.direction = Vector2.UP
	p.spread = 25.0
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 50.0
	p.gravity = Vector2(0, 120)
	p.texture = Fx.tex("dirt_01")
	p.scale_amount_min = 4.0 / Fx.TEX_SIZE
	p.scale_amount_max = 8.0 / Fx.TEX_SIZE
	p.color = Color(0.85, 0.7, 0.45, 0.9)
	add_child(p)
	p.emitting = true
	# Bubbles of sand rising and popping across the pit.
	var bubble_count := maxi(1, int((_right - _left) / 50.0))
	for i in bubble_count:
		var bubbles := PixelFx.sprite("bubbles", 16.0 + i * 2.5)
		bubbles.position = Vector2(_left + (i + 0.5) * (_right - _left) / bubble_count,
			_surface_at(_left + (i + 0.5) * (_right - _left) / bubble_count) - 10.0)
		bubbles.frame = (i * 17) % 32
		add_child(bubbles)


## Reads the ground the pool lies on and trims the pool to the part of it that is ground: see
## OpenGround.run.
func _lay_on_ground() -> void:
	var run := OpenGround.run(get_world_2d(), global_position, width, SAMPLES)
	var first := SAMPLES / 2
	var last := SAMPLES / 2
	for i in SAMPLES:
		if not is_nan(run[i]):
			first = mini(first, i)
			last = maxi(last, i)
	_surface.resize(SAMPLES)
	for i in SAMPLES:
		# what lies past either end is the end's height, so the pool's edge is level
		_surface[i] = run[clampi(i, first, last)]
	_left = lerpf(-width * 0.5, width * 0.5, float(first) / (SAMPLES - 1))
	_right = lerpf(-width * 0.5, width * 0.5, float(last) / (SAMPLES - 1))
	if _right - _left < 24.0:  # nowhere to lie: a small patch where it was cast
		_left = -12.0
		_right = 12.0


## What standing here does to a wizard's walk (the group "touchers"): a person's machine asks again
## for every tick it plays over, since this node does not run in a replay.
func touch(body: Wizard) -> void:
	if _caught(body):
		body.apply_debuff("slow", 0.3)  # you walk slowly ...
		body.apply_debuff("sink", 0.3)  # ... and cannot jump out


func _physics_process(delta: float) -> void:
	_age += delta
	var heated := FireQueries.fire_heat_near(get_tree(),
		Rect2(global_position + Vector2(_left, -DEPTH),
		Vector2(_right - _left, DEPTH * 2.0)), 10.0) > 0.0
	if _wet_in > 0.0:
		_stay_dry(delta, heated)
		return
	if heated:
		_dried += delta  # fire bakes the mud hard
		if _dried >= DRY_SECONDS:
			_bake()
			return
	elif rewets:
		_dried = 0.0  # a wide floor is not baked by one brief flame after another
	_tick -= delta
	if _age - delta < GROW_SECONDS:
		queue_redraw()  # only while it is still spreading: the churn is the shader's
	var hurt_tick := _tick <= 0.0
	if hurt_tick:
		_tick = TICK
	for body in SpellTargets.all(get_tree()):
		if not _caught(body):
			continue
		if body is Mob:
			body.apply_slow(0.3)
			body.apply_no_jump(0.3)  # the sand holds them down: slowed, and unable to jump
		elif not body is Wizard:
			touch(body)  # (a wizard is touched by WizardStep, on every tick: see touch)
	if _age >= LIFE:
		queue_free()


## Baked hard: the pit is gone, or for one that rewets, gone for a while.
func _bake() -> void:
	Fx.smoke(get_parent(), global_position, Color(0.75, 0.62, 0.42, 0.6), 6, 26.0, 40.0)
	if not rewets:
		queue_free()
		return
	_wet_in = REWET_SECONDS
	hide()


## A dry pit waits until no fire has been beside it for a while, then is mud again.
func _stay_dry(delta: float, heated: bool) -> void:
	_wet_in = REWET_SECONDS if heated else _wet_in - delta
	if _wet_in <= 0.0:
		_dried = 0.0
		show()


## True for anyone standing in the pit.
func _caught(body: Node2D) -> bool:
	if _wet_in > 0.0:
		return false
	var feet := body.global_position
	var local_x := feet.x - global_position.x
	if local_x < _left or local_x > _right:
		return false
	var surface := global_position.y + _surface_at(local_x)
	return feet.y >= surface - DEPTH and feet.y <= surface + 6.0


## The ground's height (relative to the pit) at a point across it, from the samples taken when the
## pit was made.
func _surface_at(local_x: float) -> float:
	var count := _surface.size()
	var t := clampf((local_x + width * 0.5) / width, 0.0, 1.0) * (count - 1)
	var i := mini(int(t), count - 2)
	return lerpf(_surface[i], _surface[i + 1], t - i)


func danger_at(point: Vector2) -> bool:
	var local_x := point.x - global_position.x
	return (_wet_in <= 0.0 and local_x >= _left - 10.0 and local_x <= _right + 10.0
			and absf(point.y - (global_position.y + _surface_at(local_x))) < 50.0)


## The ground turned to pixel-art sand. The mud is drawn as a band that follows the sampled slope of
## the ground; the
## shader slides its sand sideways, so this runs only when the pit changes shape.
func _draw() -> void:
	if _surface.is_empty():
		return
	var grow := clampf(_age / GROW_SECONDS, 0.0, 1.0)
	var fade := clampf((LIFE - _age) / 0.6, 0.0, 1.0)
	var tex: Texture2D = custom_texture if custom_texture != null else SAND
	var count := _surface.size()
	var sink := DUG_SINK_DEPTH if not planted_ground.is_empty() else SINK_DEPTH
	var bottom_shade := Color(0.35, 0.3, 0.25, fade) if sink > SINK_DEPTH else Color(1, 1, 1, fade)
	var top_shade := Color(1, 1, 1, fade)
	var v_bottom := minf(sink, tex.get_height()) / tex.get_height()
	# Each straight run of the ground is its own convex quad, so concave hills never warp polygon
	# UVs and a flat floor, however wide, is a single one.
	var x0 := _left * grow
	var y0 := _surface_at(x0) - 1.0
	for i in range(1, count):
		var x1 := lerpf(_left * grow, _right * grow, float(i) / maxf(float(count - 1), 1.0))
		var y1 := _surface_at(x1) - 1.0
		if i < count - 1:
			var next := lerpf(_left * grow, _right * grow, float(i + 1) / float(count - 1))
			if is_equal_approx(lerpf(y0, _surface_at(next) - 1.0, (x1 - x0) / (next - x0)), y1):
				continue  # the run goes on straight
		var u0 := x0 / tex.get_width()
		var u1 := x1 / tex.get_width()
		draw_polygon(
			PackedVector2Array([Vector2(x0, y0), Vector2(x1, y1), Vector2(x1, y1 + sink),
				Vector2(x0, y0 + sink)]),
			PackedColorArray([top_shade, top_shade, bottom_shade, bottom_shade]),
			PackedVector2Array([Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, v_bottom),
				Vector2(u0, v_bottom)]),
			tex)
		x0 = x1
		y0 = y1


## Mud slows and holds, but takes nothing from anyone (without this, a thing in "danger" is
## taken to hurt).
func harm_a_second() -> float:
	return 0.0


## What going through it does (see Perils).
func peril_at(point: Vector2) -> Dictionary:
	return {"harm": 0.0, "pace": BodyStates.pace("mired"),
		"jump": BodyStates.jumps("mired")} if danger_at(point) else {}


func peril_box() -> Rect2:
	if _surface.is_empty():
		return Rect2(global_position - Vector2(160.0, 60.0), Vector2(320.0, 120.0))
	if _peril_box.has_area():
		return _peril_box
	var lo := INF
	var hi := -INF
	for h: float in _surface:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	var min_x := global_position.x + _left - 16.0
	var max_x := global_position.x + _right + 16.0
	_peril_box = Rect2(min_x, global_position.y + lo - 60.0, max_x - min_x, (hi - lo) + 120.0)
	return _peril_box


func undone_by() -> Array:
	return []


## Rewind: its place and reach are fixed, and a replay reads whether it is dry as it is now.


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_dried", "_wet_in"])
