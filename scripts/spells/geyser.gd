class_name Geyser
extends Node2D

## Geyser: a jet of water bursts from the ground under the middle of the peak you drew. The ground
## bubbles first, so there is
## time to step off; whoever is standing on it when it bursts is thrown high into the air. That is
## anyone: you
## included. The water is scalding, so whoever is in the column is hurt a little each second, and
## steam pours off it while it stands. Then it sinks, rests, bubbles and bursts again, for as long
## as the world lasts.
## The water is real (see LiquidGrid): a burst lifts what water there is at its foot, and it falls
## back as the column sinks. On dry ground the
## first burst brings a little up from below, which then runs over the ground and is lifted again.

const LIFE := 1.8  # one burst, from the first bubble to the column gone
# how far off the ground still shakes under a wizard (a faint tremor: it once shook the screen like
# a quake, owner 2026-11-15)
const SHAKE_REACH := 300.0
const SCALD_GAP := 1.0   # seconds between scalds of one body
# the hissing jets before a burst: how many drops, and their speeds at their strongest
const HISS_DROPS := 56
const HISS_SLOWEST := 70.0
const HISS_FASTEST := 150.0
const RISE := 0.2   # how fast the column shoots up
const LIFT := 1.6     # how much liquid a burst lifts (a cell holds 1)
const SPRING := 1.6   # and how much comes up from below the first time, where there was none
const SCALD := 1      # damage a second to whoever is in the column

# the spell's level when cast (SpellCast.add sets it)
var level := 1
var jet: Dictionary = {}
var warning := 0.0
var rest := 0.0  # the quiet before the ground starts to bubble again
var width := 0.0
var throw_gap := 0.0  # and between throws
var column_height := 0.0
var narrows := 1.0  # how much of its width the column has at the top
var sink_start := 0.0  # when the column starts to sink
var ground: Terrain  # the ground the geyser stands in; the water it spills runs over it
var _age := 0.0
# the game seconds since it was cast (its age begins again with each burst); it stands still while
# the game is paused
var _clock := 0.0
var _burst := false
var _lifted := 0.0   # water in the column, on its way back down
var _sprung := false # true once water has come up from below
var _hiss: CPUParticles2D
var _scalded := {}  # body -> when the water last scalded it
var _steam: CPUParticles2D
# body -> when the column last threw it up, so a body that stays in the water is not thrown every
# frame
var _riders := {}


func _ready() -> void:
	jet = Motion.of_level("Geyser", "throw", level)
	warning = jet["after"]
	rest = jet["again"] - LIFE
	width = jet["wide"]
	throw_gap = jet["every"]
	column_height = jet["high"]
	narrows = jet["narrows"]
	sink_start = warning + jet["for"]
	global_position = SpellTargets.drawn_ground(get_world_2d(), global_position)
	add_to_group("lasting")
	add_to_group("danger")
	add_to_group("waters")
	add_to_group("timed")
	z_index = 3
	add_to_group("covers")
	material = ShaderMaterial.new()  # shaded in dithered bands, like the pools
	(material as ShaderMaterial).shader = preload("res://scripts/terrain/pixel_liquid.gdshader")
	(material as ShaderMaterial).set_shader_parameter("levels", 14.0)
	# Small jets hiss up out of the cracking ground.
	_hiss = CPUParticles2D.new()
	_hiss.amount = HISS_DROPS
	_hiss.lifetime = 0.45
	_hiss.direction = Vector2.UP
	_hiss.spread = 25.0
	_grow_hiss(0.0)
	_hiss.gravity = Vector2(0, 520)
	_hiss.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_hiss.emission_rect_extents = Vector2(width * 0.4, 2)
	_hiss.texture = Fx.pixel_drop()
	_hiss.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hiss.scale_amount_min = 1.0
	_hiss.scale_amount_max = 1.6
	_hiss.color_ramp = Fx.fade_ramp(Color(0.8, 0.95, 1.0, 0.9))
	add_child(_hiss)
	# Steam pours off the water while the column stands.
	_steam = CPUParticles2D.new()
	_steam.amount = 34
	_steam.lifetime = 1.1
	_steam.direction = Vector2.UP
	_steam.spread = 35.0
	_steam.initial_velocity_min = 30.0
	_steam.initial_velocity_max = 90.0
	_steam.gravity = Vector2(0, -30)
	_steam.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_steam.emission_rect_extents = Vector2(width * 0.5, 40)
	_steam.texture = Fx.tex("smoke_01")
	_steam.scale_amount_min = 44.0 / Fx.TEX_SIZE
	_steam.scale_amount_max = 90.0 / Fx.TEX_SIZE
	_steam.color_ramp = Fx.fade_ramp(Color(0.97, 0.98, 1.0, 0.85))
	_steam.emitting = false
	add_child(_steam)
	_begin_cycle()


## The jets shoot higher as the burst nears, from half their speed. (Their speed, not their number:
## setting a particle node's amount puts every drop back in the ground, so none would ever rise.)
func _grow_hiss(share: float) -> void:
	var speed := lerpf(0.5, 1.0, share)
	_hiss.initial_velocity_min = HISS_SLOWEST * speed
	_hiss.initial_velocity_max = HISS_FASTEST * speed


## The ground starts to bubble again.
func _begin_cycle() -> void:
	_age = 0.0
	_burst = false
	_hiss.emitting = true
	Sfx.cue("Geyser", "wind", global_position, 2.0)


func _physics_process(delta: float) -> void:
	_age += delta
	_clock += delta
	queue_redraw()
	if _age >= LIFE + rest:
		_begin_cycle()
	if _lifted > 0.0 and _age >= LIFE:
		_let_fall()  # (a column cut short still lets the water go)
	_steam.emitting = _burst and _age < sink_start + 0.5
	_steam.position.y = -_height() * 0.5
	if _age >= LIFE:
		return  # resting: nothing shows
	if not _burst:
		_grow_hiss(_age / warning)  # the hissing grows as the burst nears
	if _burst:
		_carry_riders()
		if _lifted > 0.0 and _age >= sink_start:
			_let_fall()
	if not _burst and _age >= warning:
		_burst = true
		_hiss.emitting = false
		Sfx.cue("Geyser", "geyser", global_position)
		_erupt()
	if _burst:
		GameCamera.shake_near(get_tree(), global_position, 0.015 if _age < sink_start else 0.0,
			SHAKE_REACH)


## How high the column stands now: it shoots up, holds, and sinks.
func _height() -> float:
	if not _burst:
		return 0.0
	var rise := clampf((_age - warning) / RISE, 0.0, 1.0)
	var sink := clampf((_age - sink_start) / (LIFE - sink_start), 0.0, 1.0)
	return column_height * (1.0 - pow(1.0 - rise, 3.0)) * (1.0 - sink * sink)


## Whether the rising column is water at a point (see Elements).
func wets(point: Vector2) -> bool:
	return _burst and WaterPixels.column(width, _height(), narrows).has_point(
		Transform2D(0.0, global_position), point)


## Whether the column as it is drawn meets a flame.
func washes(flame: Touching) -> bool:
	return _burst and WaterPixels.column(width, _height(), narrows).meets(flame,
		Transform2D(0.0, global_position))


## Anyone who walks into the column while it stands is thrown up, not only whoever was on the spot
## when it burst.
func _carry_riders() -> void:
	if _age >= sink_start:
		return
	var column := WaterPixels.column(width, _height(), narrows)
	var foot := Transform2D(0.0, global_position)
	for body in SpellTargets.all(get_tree()):
		if not column.meets(Touching.of(body), foot):
			continue
		if _clock - float(_scalded.get(body, -10.0)) >= SCALD_GAP:
			_scalded[body] = _clock
			SpellTargets.hurt(body, SCALD, "Water", false, false, self)
		if _clock - float(_riders.get(body, -10.0)) < throw_gap:
			continue
		_riders[body] = _clock
		if body is Wizard:
			body.push(Motion.thrown(jet, Vector2.UP))
		else:
			# (a creature, a risen skeleton among them)
			body.knock_back(Motion.thrown(jet, Vector2.UP, "creatures"))


## True when this burst found no water at its foot and brought a little up from below (so the world
## holds that much more water than before it).
func sprang() -> bool:
	return _sprung


## The burst lifts the water at its foot: from a pool, or, the first time on dry ground, from below.
func _lift() -> void:
	var area := Rect2(global_position + Vector2(-width * 0.5 - 16.0, -96.0),
		Vector2(width + 32.0, 112.0))
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava and pond.grid != null and pond.region().intersects(area):
			_lifted += PondQueries.draw_off(pond, area, LIFT - _lifted)
	if _lifted < LIFT * 0.5 and not _sprung:
		_sprung = true
		_lifted += SPRING


## The column sinks and the water falls back at its foot.
func _let_fall() -> void:
	if ground != null:
		PondQueries.spill(get_parent(), ground, global_position + Vector2(0.0, -6.0), _lifted)
	_lifted = 0.0


func _erupt() -> void:
	_lift()
	Elements.splash(get_tree(), global_position, 110.0)
	Sfx.cue("Geyser", "whoosh", global_position, -2.0)
	GameCamera.shake_near(get_tree(), global_position, 0.07, SHAKE_REACH)
	# Water thrown up the middle that falls back on both sides, like a fountain.
	var spray := CPUParticles2D.new()
	spray.amount = 70
	spray.lifetime = 1.3
	spray.direction = Vector2.UP
	spray.spread = 28.0
	spray.initial_velocity_min = 380.0
	spray.initial_velocity_max = 720.0
	spray.gravity = Vector2(0, 900)
	spray.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spray.emission_rect_extents = Vector2(width * 0.3, 2)
	spray.texture = Fx.pixel_drop()
	spray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spray.scale_amount_min = 1.0
	spray.scale_amount_max = 1.8
	spray.color_ramp = Fx.fade_ramp(Color(0.85, 0.96, 1.0, 0.95))
	spray.one_shot = true
	spray.explosiveness = 0.25
	add_child(spray)
	spray.emitting = true
	# Mist rolling out along the ground from the foot of it.
	var mist := CPUParticles2D.new()
	mist.amount = 14
	mist.lifetime = 0.9
	mist.direction = Vector2.UP
	mist.spread = 80.0
	mist.initial_velocity_min = 20.0
	mist.initial_velocity_max = 70.0
	mist.gravity = Vector2.ZERO
	mist.texture = Fx.tex("smoke_01")
	mist.scale_amount_min = 36.0 / Fx.TEX_SIZE
	mist.scale_amount_max = 70.0 / Fx.TEX_SIZE
	mist.color_ramp = Fx.fade_ramp(Color(0.85, 0.95, 1.0, 0.45))
	mist.one_shot = true
	mist.explosiveness = 0.5
	add_child(mist)
	mist.emitting = true
	Fx.burst(get_parent(), global_position, Color("#bfe9ff"), 16, 200.0, 0.6)
	# Whoever stands on the spot is thrown up: the column has not risen yet, and what is there to
	# touch is the mound welling out of the ground.
	var mound := WaterPixels.column(width, 0.0, narrows)
	var foot := Transform2D(0.0, global_position)
	for body in SpellTargets.all(get_tree()):
		if mound.meets(Touching.of(body), foot):
			if body is Wizard:
				body.push(Motion.thrown(jet, Vector2.UP))
			else:
				body.knock_back(Motion.thrown(jet, Vector2.UP, "creatures"))


func danger_at(point: Vector2) -> bool:
	if _age >= sink_start:
		return false  # sinking or resting: the spot is safe until it bubbles again
	return WaterPixels.column(width, column_height, narrows).would_touch(
		Transform2D(0.0, global_position), point)


## How wide the column is a share `t` of the way up it, its edges rippling.
func _width_at(t: float) -> float:
	return WaterPixels.column_width(width, narrows, t) + sin(_age * 22.0 + t * 9.0) * 2.5


## Where the column is drawn: nowhere else does it cover anything.
func drawn_box() -> Rect2:
	var height := _height()
	return Rect2(global_position + Vector2(-width * 0.5 - 4.0, -height), Vector2(width + 8.0, height))


## How much of what is at a point shows through the column drawn over it (see Sight): it is
## solid water, as wide as its tiles are (WaterPixels.tile_width), and thins away at the end.
func lets_through(point: Vector2) -> float:
	var local := to_local(point)
	var height := _height()
	if height < 4.0 or local.y > 0.0 or local.y < -height:
		return 1.0
	if absf(local.x) > WaterPixels.tile_width(_width_at(-local.y / height)) * 0.5:
		return 1.0
	return 1.0 - clampf((LIFE - _age) / 0.5, 0.0, 1.0)


## The water, drawn from pixel art in the colors of the ponds (WaterPixels). First the
## ground wells up in a swelling mound, then the column stands on it, wide at the foot and narrower
## above, its edges rippling.
func _draw() -> void:
	if _age >= LIFE:
		return
	var fade := clampf((LIFE - _age) / 0.5, 0.0, 1.0)
	var swell := clampf(_age / warning, 0.0, 1.0)
	WaterPixels.mound(self, Vector2.ZERO, WaterPixels.mound_for(width, swell), fade)
	var height := _height()
	if height < 4.0:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var alphas := PackedFloat32Array()
	var steps := 14
	for i in steps + 1:
		var t := float(i) / steps
		points.append(Vector2(0.0, -height * t))
		widths.append(_width_at(t))
		alphas.append(fade)
	WaterPixels.stream(self, points, widths, alphas, _age, true)
	_draw_crest(height, fade)


## The head of the column: the water does not stop at the top, it bursts open and is flung out and
## up in drops that arch over and fall, as a fountain's do.
func _draw_crest(height: float, fade: float) -> void:
	if height < 40.0:
		return
	var top := Vector2(0.0, -height + 6.0)
	var spread := clampf((height - 40.0) / 90.0, 0.0, 1.0)  # it opens as it reaches full height
	var mist := Fx.tex("smoke_01")  # a breath of spray hangs over the head of it
	draw_texture_rect(mist, Rect2(top + Vector2(-34.0, -34.0), Vector2(68.0, 60.0)), false,
		Color(0.85, 0.95, 1.0, 0.22 * fade * spread))
	var drop := Fx.pixel_drop()
	var count := 28
	for k in count:
		var life := fposmod(_age * 1.6 + float(k) / count, 1.0)
		var side := -1.0 if k % 2 == 0 else 1.0
		var strength := fposmod(float(k) * 0.618, 1.0)  # no two drops are thrown the same
		var t := life * 0.75
		var flung := Vector2(side * (14.0 + 62.0 * strength) * t,
			-(95.0 + 60.0 * fposmod(float(k) * 0.37, 1.0)) * t + 190.0 * t * t)
		var at := top + flung * spread
		draw_texture_rect(drop, Rect2(at.round() - Vector2(2.0, 2.5), Vector2(4.0, 5.0)), false,
			Color(1.0, 1.0, 1.0, clampf((1.0 - life) * 1.6, 0.0, 1.0) * fade * 0.95))


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_burst", "_clock", "_sprung", "_lifted"])
