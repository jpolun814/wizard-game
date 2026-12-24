class_name Eagle
extends Mob

## Eagle: it swoops along the U that was drawn, snatches up the first wizard inside it (the caster
## included), carries them toward the side where the U ended and drops them. Whoever it carries is
## dazed for as long. It is a creature like any other to the world's laws (the group "mobs"): any
## blow hurts it, a punch from its rider too, and it lets go when it dies, when ice or a Faint takes
## it, or when rock is in the way. Nobody in the U: it does not come at all.
##
## It flies the same on every machine, and the machine that drives the rider drives the eagle too
## (as a raised skeleton's master drives it): it alone moves the rider and counts the blows, and it
## says when rock made it let go or a blow brought it down.

const SECONDS := 1.4       # how long it carries: too short to punch free of it alone
const CARRY := 700.0       # how far it carries (most of a screen), grown with the level
const LIFT := 400.0        # how high it takes them: most of the height of the screen
const LIFT_SHARE := 0.45   # the share of the ride in which it climbs
const SWOOP := 0.35        # seconds from appearing to snatching
const DAZE_STEP := 0.2     # the daze is renewed this far ahead, so an early drop frees the rider
const TALONS := 1          # the harm of being snatched
const HOLD := Vector2(0.0, -71.0)  # where it flies, from the rider's feet
const LEAVE := Vector2(250.0, -220.0)  # how it flies off, a second
const LEAVE_SECONDS := 1.2
const FRAMES := 3
const FLAP_RATE := 9.0
const PICTURE := preload("res://art/mobs/eagle.png")
const SCENE := "res://scenes/eagle.tscn"

var caster: Wizard
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var rider: Wizard
var side := 1.0   # which way it carries
var reach := CARRY
var _from := Vector2.ZERO
var _lifted_from := Vector2.ZERO
var _t := 0.0
var _phase := "swoop"


## The wizard the eagle would take from this stroke: of those inside the U, the nearest to where it
## began. Its name, or "" for no one.
static func pick(tree: SceneTree, line: PackedVector2Array) -> String:
	if line.size() < 2:
		return ""
	var inside := GestureTemplates.bounds(line).grow(12.0)
	var best := ""
	var near := INF
	for wizard: Wizard in SpellTargets.wizards(tree):
		var at := wizard.center()
		if inside.has_point(at) and not wizard.has_meta(&"eagle") and at.distance_to(line[0]) < near:
			near = at.distance_to(line[0])
			best = String(wizard.name)
	return best


func _ready() -> void:
	kind = "eagle"
	shared = true  # its fall is said to every machine
	add_child(_status)
	add_to_group("mobs")
	add_to_group("danger")
	max_hp = (kinds[kind] as MobKind).hp
	hp = max_hp
	_spawn = 0.0
	_overlay = Node2D.new()
	_overlay.z_index = 10
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	reach = Spell.grown_for("Eagle", "reach", CARRY, level)
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", FLAP_RATE)
	var wide := float(PICTURE.get_width()) / FRAMES
	for k in [0, 1, 2, 1]:
		var frame := AtlasTexture.new()
		frame.atlas = PICTURE
		frame.region = Rect2(k * wide, 0.0, wide, PICTURE.get_height())
		frames.add_frame("default", frame)
	_visual.sprite_frames = frames
	_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_visual.offset = Vector2(0.0, -PICTURE.get_height() * 0.5)
	_set_walker_body(Vector2(44.0, 26.0))
	_apply_material()
	z_index = 6
	_visual.play("default")
	_from = global_position
	Sfx.cue("Eagle", "swoop", global_position, -4.0)


func _physics_process(delta: float) -> void:
	_t += delta
	if _phase == "leave":
		global_position += Vector2(side * LEAVE.x, LEAVE.y) * delta
		modulate.a = 1.0 - _t / LEAVE_SECONDS
		if _t >= LEAVE_SECONDS:
			queue_free()
		return
	Substances.live(self, delta)
	if _dead:
		return
	if not is_instance_valid(rider) or rider.dead:
		_leave()
	elif is_frozen() or _fainted:
		_leave()
	elif _phase == "swoop":
		global_position = _from.lerp(rider.global_position + HOLD, minf(_t / SWOOP, 1.0))
		if _t >= SWOOP:
			_snatch()
	else:
		_carry()


func _snatch() -> void:
	if rider.has_meta(&"eagle"):
		_leave()  # another has them already
		return
	rider.set_meta(&"eagle", true)
	_phase = "carry"
	_t = 0.0
	_lifted_from = rider.global_position
	SpellTargets.hurt(rider, TALONS, "Flora", false, false, self)


func _carry() -> void:
	if _t >= SECONDS:
		_leave()
		return
	if not rider.is_likeness():
		var share := _t / SECONDS
		var to := _lifted_from + Vector2(side * reach * share, -LIFT * minf(share / LIFT_SHARE, 1.0))
		if rider.test_move(rider.global_transform, to - rider.global_position):
			to.y = rider.global_position.y  # no higher here: on at this height
			if rider.test_move(rider.global_transform, to - rider.global_position):
				_leave()  # rock or a wall is in the way: it lets go here
				Net.send(self, &"_let_go")
				return
		rider.global_position = to
		rider.velocity = Vector2.ZERO
		rider.daze_time = maxf(rider.daze_time, DAZE_STEP)
	global_position = rider.global_position + HOLD


## It lets go of whoever it holds.
func _drop() -> void:
	if _phase == "carry" and is_instance_valid(rider):
		rider.remove_meta(&"eagle")
	rider = null


## It lets go and flies off, out of reach of everything.
func _leave() -> void:
	if _phase == "leave":
		return
	_drop()
	_phase = "leave"
	_t = 0.0
	remove_from_group("mobs")
	remove_from_group("danger")
	collision_layer = 0


## A punch thrown on a machine where the eagle is only shown is passed to the one that drives it
## (a spell needs no passing on: every machine casts it).
func take_damage(amount: int, school := "", _shot := false, by: Node = null) -> void:
	if puppet and school == "" and by is Wizard and not (by as Wizard).is_likeness():
		Net.send(self, &"_punched", [amount])
		return
	super.take_damage(amount, school, _shot, by)


## Under the dedicated server nobody sends punches, since the server drives everything.
@rpc("any_peer", "call_remote", "reliable")
func _punched(amount: int) -> void:
	if not Net.server_drives:
		take_damage(amount)


@rpc("authority", "call_remote", "reliable")
func _let_go() -> void:
	_leave()


func _die() -> void:
	_drop()
	super._die()


func _exit_tree() -> void:
	_drop()


func _animate(_delta: float) -> void:
	_visual.flip_h = side < 0.0
	var material := _visual.material as ShaderMaterial
	material.set_shader_parameter("flash", _flash)
	material.set_shader_parameter("flash_color", Color.WHITE)
	material.set_shader_parameter("frozen", 1.0 if is_frozen() else 0.0)


func danger_at(point: Vector2) -> bool:
	return _phase == "swoop" and is_instance_valid(rider) and point.distance_to(rider.center()) < 30.0
