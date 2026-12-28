class_name Flytrap
extends FloraSpell

## Flytrap: a plant grows on the ground where the jaws were drawn and waits, up to a minute. Whoever
## steps on it is
## swallowed whole, you included: they vanish into its mouth, cannot move or cast, and are chewed
## for a few seconds, then spat back out. Anyone who
## jumps passes over. Fire burns it (and whoever is inside falls out).

const WAIT_SECONDS := 60.0
const HOLD_SECONDS := 3.0
const BITES := 3
const BITE_DAMAGE := 8
const BITE_GAP := 0.9
# eight frames of 128 px: three of the open mouth swaying, three of the lunge that shuts it, two of
# it spitting
const PLANT := preload("res://art/props/flytrap.png")
const FRAME := 128
# how much of its height shows while it lies in wait: it crouches in the ground, with only a hint of
# it above
const LURKING := 0.3
# and takes on the color of the ground and leaves round it: a careful eye finds it
const LURKING_TINT := Color(0.5, 0.58, 0.46, 0.7)
const SOIL := 102.0  # the row of a frame the plant's foot stands on

static var _shown: Array[Drawn] = []  # see `lurking_shape`: as drawn, and turned about

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var bite: float = BITE_DAMAGE  # grown with the level in _ready
var owed := {}  # per victim, the fraction of a bite still owed (see WholeHits)
var _state := "growing"  # growing, waiting, holding
var _age := 0.0
var _victim: Node2D
# what the victim was already rooted and dazed for when it was swallowed
var _had_root := 0.0
var _had_daze := 0.0
var _bites := 0
var _bite_clock := 0.0
var _hold := 0.0
var _picture: AnimatedSprite2D
var _settling: Tween
var _sunk := 0.0
var _facing := -1.0  # which way the mouth points: the art faces left
var _jaws: Drawn     # what of it shows while it lies in wait: what springs it
## Whose sounds it makes (see FloraSpell).
func spell_owner() -> String:
	return "Flytrap"


func _ready() -> void:
	bite = Spell.grown_for("Flytrap", "bite", BITE_DAMAGE, level)
	global_position = SpellTargets.drawn_ground(get_world_2d(), global_position)
	add_to_group("danger")
	add_to_group("timed")
	_picture = AnimatedSprite2D.new()
	_picture.sprite_frames = _frames()
	_picture.offset = Vector2(0, FRAME * 0.5 - SOIL)
	# the art faces left; which way each plant faces comes from where it stands, so it is the same on
	# every machine
	_picture.flip_h = int(global_position.x / 32.0) % 2 == 0
	_facing = 1.0 if _picture.flip_h else -1.0
	_picture.z_index = 1
	_picture.material = ShaderMaterial.new()
	_picture.material.shader = preload("res://scripts/terrain/flytrap_ground.gdshader")
	_picture.material.set_shader_parameter("soil_row", SOIL)
	_picture.material.set_shader_parameter("rows", float(FRAME))
	_picture.modulate = LURKING_TINT
	_picture.play("waiting")
	_picture.speed_scale = 0.0  # it does not sway while it hides
	add_child(_picture)
	_jaws = lurking_shape(_picture.flip_h)
	_sunk = SOIL
	_sink(SOIL)
	# it settles into the ground with only its tips showing
	_settling = create_tween()
	_settling.tween_method(_sink, SOIL, SOIL * (1.0 - LURKING), 0.5).set_ease(Tween.EASE_OUT)


## What shows of a lurking plant above the ground, round its foot: the tips of its open jaws, the
## waiting frames together.
static func lurking_shape(flipped: bool) -> Drawn:
	var frames: Array[Texture2D] = []
	for k in 3:
		var frame := AtlasTexture.new()
		frame.atlas = PLANT
		frame.region = Rect2(k * FRAME, 0, FRAME, FRAME)
		frames.append(frame)
	if _shown.is_empty():
		var sunk := FRAME * 0.5 - SOIL + SOIL * (1.0 - LURKING)
		var above := PackedVector2Array([Vector2(-FRAME, -FRAME), Vector2(FRAME, -FRAME),
			Vector2(FRAME, 0.0), Vector2(-FRAME, 0.0)])
		var out: Array[PackedVector2Array] = []
		for frame in frames:
			for piece in Drawn.traced(frame):
				var laid: PackedVector2Array = Transform2D(0.0,
					Vector2(-FRAME * 0.5, -FRAME * 0.5 + sunk)) * piece
				out.append_array(Geometry2D.intersect_polygons(laid, above))
		var mirrored: Array[PackedVector2Array] = []
		for outline in out:
			mirrored.append(Transform2D.FLIP_X * outline)
		_shown = [Drawn.new(out), Drawn.new(mirrored)]
	return _shown[int(flipped)]


## Puts the plant down into the soil by so many rows of its picture: the ground cuts off what is
## below it.
func _sink(rows: float) -> void:
	_sunk = rows
	_picture.offset = Vector2(0, FRAME * 0.5 - SOIL + rows)
	(_picture.material as ShaderMaterial).set_shader_parameter("sunk_rows", rows)


func _physics_process(delta: float) -> void:
	_age += delta
	_burn(delta, Rect2(global_position + Vector2(-40, -90), Vector2(80, 94)))
	match _state:
		"growing":
			if _age >= 0.5:
				_state = "waiting"
		"waiting":
			var prey := _prey()
			if prey != null:
				_snap(prey)
			elif _age >= WAIT_SECONDS:
				queue_free()
		"holding":
			_hold += delta
			_bite_clock -= delta
			if not is_instance_valid(_victim):
				_release()  # whoever it held is gone
			elif _bite_clock <= 0.0 and _bites < BITES:
				_bite()
			if _hold >= HOLD_SECONDS:
				_release()
		"spitting":
			pass


## Who has touched what shows of the plant: anyone who steps on it, not one who jumps over it.
func _prey() -> Node2D:
	var at := Transform2D(0.0, global_position)
	for body in SpellTargets.all(get_tree()):
		if _jaws.meets(Touching.of(body), at):
			return body
	return null


## The plant's frames, cut from the strip: the mouth open and swaying while it waits, and the lunge
## that shuts it, which stays shut.
func _frames() -> SpriteFrames:
	var out := SpriteFrames.new()
	out.remove_animation("default")
	for part: Array in [["waiting", 0, 3, true, 5.0], ["snap", 3, 3, false, 14.0],
		["spit", 6, 2, false, 7.0]]:
		out.add_animation(part[0])
		out.set_animation_loop(part[0], part[3])
		out.set_animation_speed(part[0], part[4])
		for k in part[2]:
			var frame := AtlasTexture.new()
			frame.atlas = PLANT
			frame.region = Rect2((part[1] + k) * FRAME, 0, FRAME, FRAME)
			out.add_frame(part[0], frame)
	return out


func _snap(prey: Node2D) -> void:
	_state = "holding"
	_victim = prey
	_hold = 0.0
	_bites = 0
	_bite_clock = 0.0
	_had_root = prey.root_time
	if prey is Mob:
		prey.apply_root(HOLD_SECONDS)
	else:
		_had_daze = prey.daze_time
		prey.apply_debuff("root", HOLD_SECONDS)
		# inside, no spell and no chant (set directly: no "Dazed" word over a wizard who is not there)
		prey.daze_time = maxf(prey.daze_time, HOLD_SECONDS)
	_hide(true)  # swallowed: it is inside the mouth
	_picture.speed_scale = 1.0
	_picture.play("snap")  # the jaws shut
	_bite_clock = 0.2
	var rise := create_tween().set_parallel()  # and it shoots up out of its hiding place
	rise.tween_method(_sink, _sunk, 0.0, 0.08)
	rise.tween_property(_picture, "modulate", Color.WHITE, 0.08)
	Sfx.cue("Flytrap", "jaw_snap", global_position)


func _bite() -> void:
	_bites += 1
	_bite_clock = BITE_GAP
	var whole := WholeHits.take(owed, _victim, bite)
	if whole > 0:
		SpellTargets.hurt(_victim, whole, "Flora", false, false, self)
	Fx.burst(get_parent(), global_position + Vector2(0, -20), Color("#c04050"), 8, 90.0, 0.4)
	Sfx.cue("Flytrap", "chomp", global_position, -4.0)
	var chomp := create_tween()  # it chews: the head bulges and sinks back
	chomp.tween_property(_picture, "scale", Vector2(1.18, 0.88), 0.1)
	chomp.tween_property(_picture, "scale", Vector2.ONE, 0.25)


## It has had its fill: the mouth bursts open and spits whoever is inside out in front of it, and
## then it withers.
func _release() -> void:
	_spit_out()
	_state = "spitting"
	_picture.play("spit")
	Sfx.cue("Flytrap", "chomp", global_position, -2.0)
	_wither()


func _wither() -> void:
	var wither := create_tween()
	wither.tween_interval(0.9)
	wither.tween_property(_picture, "modulate:a", 0.0, 0.8)
	wither.tween_callback(queue_free)


## Brings whoever is inside back into the world, flung out in the way the mouth faces.
func _spit_out() -> void:
	if is_instance_valid(_victim):
		_hide(false)
		_victim.global_position = global_position + Vector2(_facing * 36.0, -14.0)
		_victim.velocity = Vector2(_facing * 280.0, -240.0)
		# slime
		Fx.burst(get_parent(), global_position + Vector2(_facing * 24.0, -26.0), Color("#7aa860"), 10,
			120.0, 0.5)
	_victim = null


## Whoever is inside must never be left hidden or held: if the plant is burned or the match ends,
## they fall out.
func _exit_tree() -> void:
	if is_instance_valid(_victim):
		_hide(false)
		_let_go()


## Whoever is inside is not drawn. A wizard may have other reasons not to be, which it keeps.
func _hide(inside: bool) -> void:
	if _victim is Wizard:
		_victim.swallowed = inside
	else:
		_victim.visible = not inside


## Takes back what is left of the plant's own hold. A longer root or daze that another spell has
## given since is left alone, and so is what they had before.
func _let_go() -> void:
	var ours := HOLD_SECONDS - _hold + 2.0 / Engine.physics_ticks_per_second
	if _victim.root_time <= ours:
		_victim.root_time = minf(_victim.root_time, maxf(_had_root - _hold, 0.0))
	if _victim is Wizard and _victim.daze_time <= ours:
		_victim.daze_time = minf(_victim.daze_time, maxf(_had_daze - _hold, 0.0))


func danger_at(point: Vector2) -> bool:
	return _state == "waiting" and _jaws.would_touch(Transform2D(0.0, global_position), point)


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return super() + PackedStringArray(["_age", "_state", "_hold", "_bites", "_bite_clock",
		"_had_root", "_had_daze"])


## Whoever is inside (see StandingCasts.state_of).
func held() -> Node2D:
	return _victim if is_instance_valid(_victim) else null  # (they may have left the room)


## One that has sprung is shown sprung, with whoever it holds already inside: nothing is snapped up,
## bitten or spat a second time.
func show_standing(said: Dictionary) -> void:
	super(said)
	if _state != "holding" and _state != "spitting":
		return
	_settling.kill()
	_sink(0.0)
	_picture.modulate = Color.WHITE
	_picture.speed_scale = 1.0
	if _state == "spitting":
		_picture.play("spit")
		_wither()
		return
	_picture.play("snap")
	_victim = StandingCasts.held(get_parent() as Arena, said)
	if _victim != null:
		_hide(true)
