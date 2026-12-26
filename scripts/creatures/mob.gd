class_name Mob
extends CharacterBody2D

## A creature: the skeletons (the graveyard's dead, a crypt's guard, a raised skeleton, the
## tutorial's), the giant, the castle's knights, and the
## practice dummy and turret. Each is a walker or a shooter, and some have a school, which sets an
## outline in its color and what it is weak or
## resistant to. (The wizards are not mobs: see Wizard.) "scale" draws a creature bigger, always at
## a whole number of pixels so the pixel art
## stays sharp. Its origin is at its feet, so it stands exactly on the ground. Every attack is
## telegraphed: walkers wind up, shooters charge a glow.

## A blow that took this much off it: the number that floats up over it, which anyone who sees it
## sees (an AI wizard counts them to learn how much a creature takes).
signal hurt(dealt: int)

const SPEED := 80.0
# a creature's fall or blast shakes only the screens of those this near (not every screen in the
# world)
const SHAKE_REACH := 700.0
const TERMINAL_FALL := 900.0  # no enemy falls faster than this
# an enemy below this has fallen off the map and is removed (in a world, the bottom of the world)
const FALL_LIMIT := 800.0
const CONTACT_RANGE := 40.0   # how close (middle to middle) a walker must be to hit
const CONTACT_COOLDOWN := 1.1
const WINDUP := 0.3           # a walker draws back this long before it hits
# a giant leaps higher than a plain walker: onto ledges, and over walls
const GIANT_JUMP := -640.0
const CHARGE := 0.45          # a shooter's glow builds this long before it fires
const KNOCK_DECAY := 1500.0
const MOB_JUMP := -420.0      # enough to clear two blocks
const MOB_JUMP_HIGH := -560.0 # enough to reach a platform when the player is up on one
# a guard (a knight) notices a wizard this close, and goes back to its post once they are farther
# than that
const GUARD_NOTICE := 330.0
# a roaming enemy notices the player this close, and loses them again past a little farther
const ROAM_NOTICE := 560.0
# a raised skeleton with no one to fight keeps about this close to its master
const FOLLOW_GAP := 110.0
const FOLLOW_REACH := 1100.0   # and goes no farther than this to find them
const DECOY_NOTICE := 520.0    # a decoy this close is noticed, and attacked instead of the player
const SPIT_RANGE := 480.0       # a ranged enemy fires from this far away
const SPIT_STAND_RANGE := 300.0 # and stops walking once it is this close
# a fainted enemy stands up with this much stamina, after Wizard.FAINT_TIME
const GET_UP := 10.0
const STAMINA_CAP := 100.0     # the most stamina an enemy has
const RISE_TIME := 1.3         # a creature raised from a grave climbs out of the ground this long
# enemies fade in over a summoning circle and cannot act until it is done
const SPAWN_TIME := 0.7
const CREATURE_ANIMATIONS := {
	"idle": {"fps": 8.0}, "walk": {"fps": 10.0}, "attack": {"fps": 14.0, "loop": false},
	"hit": {"fps": 12.0, "loop": false}, "death": {"fps": 8.0, "loop": false},
}

## Every kind of enemy, by the name it is summoned by, each a MobKind resource read from
## res://data/mobs/ in the order they are meant to be listed.
static var kinds: Dictionary = MobKind.load_all()
var kind := "basic"  # set before the mob enters the tree
# what a raised skeleton hits harder by: Raise Dead grows it with the level (0 for any other mob)
var hit_bonus := 0
var stomp := Stomp.new(self)  # a giant's stomp
var smash_windup := Stomp.WINDUP  # the tutorial's giant swings faster so you cannot jump past it
var player: Node2D
# one at its post (a castle's knight, a crypt's skeleton): it stands still until a wizard comes
# near, then fights them, and walks back to its post afterwards
var guards := false
var post_x := 0.0:  # where a guard stands, and the way it faced when it was put there
	set(x):
		post_x = x
		_post_facing = facing
# one the world left wandering (the graveyard's dead): it ambles about until a wizard comes near,
# then gives chase
var roams := false
# the world keeps its place in step across the network (a roamer or a crypt guard): its fall is told
# to the other machines
var shared := false
# in a network game, a roamer on a machine that is not the host: it shows what the host's one does
# and decides nothing
var puppet := false
# where the host says it is, while it is a puppet (until it has said, where it was put: see _ready)
var net_position := Vector2.ZERO
var net_facing := 0.0  # which way the host says it faces (0 until it has said)
var net_swing := false  # the host's is drawing back to strike
# the wizard who raised this one from the dead (Raise Dead), or null for any other: it never attacks
# its master, and fights the dead another wizard raised
var master: Wizard:
	set(wizard):
		master = wizard
		_was_raised = wizard != null
var hp := 30
var max_hp := 30
# a Faint takes all of it; it comes back as a wizard's does, and the enemy stands up when there is
# enough
var stamina := 100.0
var faint_stays := false  # a Faint on it is not slept off (the tutorial's skeleton)
# a practice dummy that can be beaten: it falls and stays down (the tutorial's)
var felled_stays := false
var facing := 1.0
## When a shooter fires first, in seconds from when a wizard comes into its sight. Setting it
## replaces the seeded draw made in _ready; a place that needs a known number of blows (the
## tutorial's veil rows) sets it.
var first_shot := -1.0:
	set(seconds):
		first_shot = seconds
		_shot_timer = seconds
var wet_time: float: # water on the body (see Substances: the same laws as a wizard's)
	get: return _status.left(&"wet")
	set(seconds): _status.set_left(&"wet", seconds)
var burning_time: float: # alight: a burn bites each half second while this lasts
	get: return _status.left(&"burning")
	set(seconds): _status.set_left(&"burning", seconds)
var oiled_time: float: # oil on the body: a fire that takes hold burns twice as long
	get: return _status.left(&"oiled")
	set(seconds): _status.set_left(&"oiled", seconds)
var root_time: float: # rooted to the spot (named as a wizard's is)
	get: return _status.left(&"root")
	set(seconds): _status.set_left(&"root", seconds)
# raised from a grave: it climbs out of the ground instead of arriving through a summoning circle
# (set before it is added)
var rises := false
var _dice: RandomNumberGenerator  # its own (see Dice)
var _swing_seen := false  # a puppet: the host's was drawing back at the last news
# it has, or had, a master: one who has left the game is a freed node, and that compares as null
var _was_raised := false
var _post_facing := 1.0
var _foe: Mob       # a dead another wizard raised, which it has picked to fight
var _master_sync := 0.0
var _prey_time := 0.0
var _wander := 0.0
var _wander_time := 0.0
var _cooldown := 0.0
# seconds since this enemy was last hurt; a dummy heals once it has been left alone
var _since_hit := 0.0
var _slow_time: float:
	get: return _status.left(&"slow")
	set(seconds): _status.set_left(&"slow", seconds)
var _knock_x := 0.0
var _drift := Vector2.ZERO  # a pull (a Black Hole's) that fades
var _dead := false
var _fainted := false  # knocked out by a Faint: down until its stamina has come back to GET_UP
var _faint_left := 0.0  # seconds a fainted enemy still lies there
var _status := StatusEffects.new()  # the timed conditions above, each a Timer
var _gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var _idle_t := 0.0
var _shot_timer := 1.5
var _nojump_time: float: # while above zero, the walker cannot jump (mudslide)
	get: return _status.left(&"nojump")
	set(seconds): _status.set_left(&"nojump", seconds)
var _frozen_time: float:
	get: return _status.left(&"frozen")
	set(seconds): _status.set_left(&"frozen", seconds)
var _base_scale := 1.0
var _lunge := 0.0        # 1 the moment an enemy attacks, fading to 0: it lunges toward the player
var _windup := 0.0       # counting down to a melee hit
var _swing_at: Node2D    # who that hit is meant for (nobody, when it is for a wall)
var _lie_side := 1.0     # which way a fainted enemy with no fall of its own topples
var _stuck := 0.0       # how long a giant has been held up by a ledge
var _last_x := 0.0       # where a giant was last frame, to tell whether it is moving
var _charge := 0.0       # counting down to a shot
var _flash := 0.0
var _spawn := SPAWN_TIME
var _body_size := Vector2(30, 40)  # the hitbox, in world pixels
var _body_center := Vector2(0, -20)
# draws health bar, ice, shield and charge glows on top of the sprite
var _overlay: Node2D
var _material: ShaderMaterial
@onready var _visual: AnimatedSprite2D = $Visual


func _ready() -> void:
	add_child(_status)
	_status.ended.connect(func(status: StringName) -> void:
		if status == &"frozen":
			Shatter.spawn(get_parent(), center(), Color("#cdeeff")))  # the ice gives way
	floor_max_angle = deg_to_rad(50.0)
	add_to_group("mobs")
	var data: MobKind = kinds[kind]
	max_hp = data.hp
	hp = max_hp
	_overlay = Node2D.new()
	_overlay.z_index = 10
	_overlay.draw.connect(_draw_overlay)
	_overlay.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(_overlay)
	_build_creature(data)
	_dice = Dice.at(self).of(["creature", kind, Vector2i(global_position)])
	_shot_timer = 0.8 + _dice.randf() * 1.2
	net_position = global_position
	if rises:
		_spawn = RISE_TIME  # (see _climb_out)
		# (the sound is the spell's own: Raise Dead plays "summon")
		Fx.debris(get_parent(), global_position, Color("#6a5240"), 12, 150.0)
		return
	# Every enemy arrives through a summoning circle.
	Fx.pop(get_parent(), global_position + Vector2(0, -2), "magic_02", _school_color(), 70.0,
		SPAWN_TIME + 0.2, 1.2, 1.5)
	Sfx.cue("mob_" + kind, "summon", global_position)
	modulate.a = 0.0


## Counts down its arrival, on every machine alike: the climb out of its grave, or the fade in over
## a summoning circle. True while it is still arriving.
func _arriving(delta: float) -> bool:
	if _spawn > 0.0:
		_spawn -= delta
		if rises:
			_climb_out()
		else:
			modulate.a = clampf(1.0 - _spawn / SPAWN_TIME, 0.0, 1.0)
		return true
	modulate.a = 1.0
	if rises:
		rises = false
		_visual.play("idle")
	return false


## Rising from the grave: it appears lying as it lies when it has fallen (the last frame of its
## death) and plays that fall backwards, so it gets up off the
## ground, with now and then a fall of earth.
func _climb_out() -> void:
	var t := clampf(1.0 - _spawn / RISE_TIME, 0.0, 1.0)
	if _visual.sprite_frames.has_animation("death"):
		var last := _visual.sprite_frames.get_frame_count("death") - 1
		_visual.animation = "death"
		_visual.pause()
		_visual.set_frame_and_progress(clampi(roundi((1.0 - t) * last), 0, last), 0.0)
	modulate.a = 1.0
	if Dice.looks.randf() < 0.12:
		Fx.debris(get_parent(), global_position, Color("#6a5240"), 2, 60.0)


## A creature drawn from art/mobs: its frames, its size, and a hitbox that matches the body in the
## drawing.
func _build_creature(data: MobKind) -> void:
	var art: String = data.art
	var info: Dictionary = PixelArt.CHARACTERS[art]
	_visual.sprite_frames = CharFrames.build("res://art/mobs/" + art, CREATURE_ANIMATIONS)
	if data.effect == "smash":
		# The lean is slowed to fill the giant's wind-up: the three frames of drawing back last as long as
		# the wind-up does, so the swing down
		# (the fourth frame) is on screen at the moment the blow lands, not before it.
		_visual.sprite_frames.set_animation_speed("attack", 3.0 / Stomp.WINDUP)
	# scaled-up pixel art stays crisp, not blurred
	_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_scale = data.scale
	var body: Rect2 = info["body"]
	var frame: Vector2 = info["size"]
	var hitbox: CollisionShape2D = $CollisionShape2D
	# The frames have its feet on the bottom edge. Its hitbox is its body, not a weapon held out.
	_visual.offset = Vector2(0, -frame.y * 0.5)
	_set_walker_body(Vector2(body.size.x * 0.85, body.size.y * 0.95) * _base_scale)
	hitbox.position = _body_center
	_start_animating()
	_visual.frame = Dice.looks.randi() % maxi(1, _visual.sprite_frames.get_frame_count("idle"))


## A walker's hitbox: a box of this size standing on its feet (see WalkerShape).
func _set_walker_body(size: Vector2) -> void:
	var hitbox: CollisionShape2D = $CollisionShape2D
	hitbox.shape = WalkerShape.of(size)
	_body_size = size
	_body_center = Vector2(0, -size.y * 0.5)
	hitbox.position = _body_center


func _start_animating() -> void:
	_apply_material()
	_visual.animation_finished.connect(_on_animation_finished)
	_visual.play("idle")


## The creature's own colors, with a little of its school's color and an outline in it. Plain
## enemies get no
## outline at all.
func _apply_material() -> void:
	var school: String = kinds[kind].school
	_material = ShaderMaterial.new()
	_material.shader = load("res://scripts/creatures/mob.gdshader")
	_material.set_shader_parameter("school_color", _school_color())
	_material.set_shader_parameter("tint", 0.0 if school in ["", "Shadow"] else 0.22)
	_material.set_shader_parameter("outline", 0.0 if school == "" else 0.9)
	_visual.material = _material


func _school_color() -> Color:
	var school: String = kinds[kind].school
	return SpellData.SCHOOL_COLORS.get(school, Color("#d8d0e8"))


## The middle of the enemy's body in the world. Spells and the player's aim go here.
func center() -> Vector2:
	return global_position + _body_center


func _physics_process(delta: float) -> void:
	if _was_raised and (not is_instance_valid(master) or master.dead) and not _dead:
		# it was held up by its master's will: when the master is beaten, or leaves the game, it falls
		# (on every machine: the one that drove it may be the one that left)
		_die()
		return
	if puppet:
		_glide(delta)
		return
	if roams or guards:
		_pick_prey(delta)
	_share_raised(delta)
	if _spawn <= 0.0:
		Substances.live(self, delta)
	if (global_position.y > (ArenaGen.of(self).world_size.y * float(ArenaGen.TILE)
			if ArenaGen.of(self).world_size.y > 0 else FALL_LIMIT)):
		if Blows.is_everyones(self):
			Net.send(self, &"_fell_out")
		queue_free()
		return
	if _arriving(delta):
		_fall(delta)
		velocity.x = 0.0
		move_and_slide()
		return
	_cooldown -= delta
	_since_hit += delta
	if (kinds[kind].effect == "dummy" and _since_hit > 3.0 and not felled_stays
			and SpellTargets.decides()):
		hp = max_hp  # a dummy heals as soon as you stop (where the blows are decided: elsewhere
		# its health is the server's word, and a copy that mended itself undid every word of it)
	_knock_x = move_toward(_knock_x, 0.0, KNOCK_DECAY * delta)
	_drift = _drift.move_toward(Vector2.ZERO, 900.0 * delta)
	if _frozen_time > 0.0:
		_windup = 0.0
		_charge = 0.0
		_fall(delta)
		velocity.x = _knock_x + _drift.x
		move_and_slide()
		return
	if _lies_fainted(delta):
		_windup = 0.0
		_charge = 0.0
		_fall(delta)
		velocity.x = _knock_x + _drift.x
		move_and_slide()
		return
	var pace := _walk(delta)
	if kinds[kind].effect == "smash":
		_climb_ledges(delta, pace)


## A giant's tall, wide hitbox can catch the lip of a ledge without touching a wall, and stop dead.
## When it is held up like that on the way to someone it is after, it jumps. `pace` is how fast it
## set out after them this frame: 0 for one that ambles, stands about or winds up a smash, which is
## slow or still on purpose. It is held up when it covers less than half of the way it set out to.
func _climb_ledges(delta: float, pace: float) -> void:
	var held := (is_on_floor() and pace > 0.0
			and absf(global_position.x - _last_x) < pace * delta * 0.5)
	_stuck = _stuck + delta if held else 0.0
	if _stuck > 0.25:
		velocity.y = GIANT_JUMP
		_stuck = 0.0
	_last_x = global_position.x


## Counts down a Faint. The spell is cast on every machine, so every machine counts it for itself, a
## puppet's too. True while the creature lies there.
func _lies_fainted(delta: float) -> bool:
	if not _fainted:
		return false
	_faint_left -= delta
	if _faint_left > 0.0 or faint_stays:
		return true
	_fainted = false
	stamina = GET_UP
	if _visual.sprite_frames.has_animation("idle"):
		_visual.play("idle")
	return false


func _fall(delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + _gravity * delta, TERMINAL_FALL)


## Walkers and shooters stay on the ground: they walk, jump blocks, shoot, or wind up and hit.
## Returns how fast it set out after someone who is still some way off (0 when it did not).
func _walk(delta: float) -> float:
	var data: MobKind = kinds[kind]
	_fall(delta)
	velocity.y += _drift.y * delta * 4.0
	var speed: float = SPEED * data.speed if root_time <= 0.0 else 0.0  # (see apply_root)
	if _slow_time > 0.0:
		speed *= 0.5
	var target: Node2D = _target()  # the player, or a decoy it has noticed
	var to_player: Vector2 = target.center() - center() if target else Vector2.ZERO
	var distance := to_player.length() if target else INF
	var shooter: bool = data.role == "ranged"
	var sees := target != null and _sees(target)
	var stands_to_shoot: bool = shooter and distance < SPIT_STAND_RANGE and sees
	# (a swing once begun is seen through where it stands, whatever became of the one it was meant for:
	# left half done, it would land on the next to come by with its warning long spent)
	var swings := _windup > 0.0
	if guards and distance > GUARD_NOTICE and not swings:
		_hold_post(speed)
		_face(null)
		return 0.0
	if roams and distance > ROAM_NOTICE and not swings:
		if master != null:
			_follow_master(speed)
		else:
			_amble(delta, speed)
		_face(null)
		return 0.0
	# right on top of the player: stop instead of walking through
	var close := absf(to_player.x) < 18.0
	var moving := (target != null and speed > 0.0 and not stands_to_shoot and root_time <= 0.0
		and _windup <= 0.0 and _charge <= 0.0 and not close)
	velocity.x = (signf(to_player.x) * speed if moving else 0.0) + _knock_x + _drift.x
	# Enemies jump when a wall blocks them, and leap up to a platform when the player is standing on
	# it.
	if is_on_floor() and target and root_time <= 0.0 and _nojump_time <= 0.0 and moving:
		var above := to_player.y < -50.0 and absf(to_player.x) < 140.0
		if above:
			velocity.y = MOB_JUMP_HIGH
		elif is_on_wall():
			velocity.y = GIANT_JUMP if kinds[kind].effect == "smash" else MOB_JUMP
	move_and_slide()
	_face(_swung_at() if swings else target)
	if shooter and target:
		_update_shooter(delta, distance, sees, data.shot)
	if data.role == "melee" and (target or swings) and data.effect != "dummy":
		_update_melee(delta, target, distance)
	return speed if moving and absf(to_player.x) > 60.0 else 0.0


## Turns it to whoever it has noticed while it stands, draws back or charges, and otherwise the way
## it walks. (A blow lands the way it faces, so it turns before it begins one.)
func _face(noticed: Node2D) -> void:
	if _windup > 0.0 and kinds[kind].effect == "smash":
		return  # a stomp lands on the side its dust rose on: getting behind the giant dodges it
	if noticed != null and (_windup > 0.0 or _charge > 0.0 or absf(velocity.x) < 5.0):
		var across := noticed.global_position.x - global_position.x
		facing = signf(across) if across != 0.0 else facing
	elif absf(velocity.x) >= 5.0 and _windup <= 0.0:
		facing = signf(velocity.x)


## A puppet follows the host's mob: it glides to where it is, walking when it moves, and draws back
## when the host's does.
func _glide(delta: float) -> void:
	if _dead:
		return
	_arriving(delta)
	var step := net_position - global_position
	global_position = net_position if step.length() > 160.0 else global_position + step * minf(1.0,
		delta * 14.0)
	velocity.x = step.x * 14.0
	if net_facing != 0.0:
		facing = net_facing
	else:
		# (nobody says it of the waiting room's dummies: they watch the wizard at this machine)
		_face(player)
	if _frozen_time > 0.0 or _lies_fainted(delta):
		_windup = 0.0  # what stops the host's swing stops it here
	elif net_swing and not _swing_seen:
		# a swing is drawn all the way through, even if the packets after the first are lost
		_draw_back(null)
		_lunge = 0.0
	elif _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			_lunge = 1.0
	_swing_seen = net_swing


## A roamer goes after the nearest wizard who is still standing, whoever's they are (looked for a
## few times a second).
func _pick_prey(delta: float) -> void:
	_prey_time -= delta
	if _prey_time > 0.0:
		return
	_prey_time = 0.4
	player = null
	_foe = null
	var nearest := INF
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		var gap := wizard.global_position.distance_squared_to(global_position)
		if wizard != master and not wizard.dead and WizardStatus.is_seen_by(wizard,
			null) and gap < nearest:
			nearest = gap
			player = wizard
	if master == null:
		return
	# The dead another wizard raised are fought too, whichever is nearer.
	var foe_gap := minf(nearest, ROAM_NOTICE * ROAM_NOTICE)
	for other: Mob in get_tree().get_nodes_in_group("mobs"):
		if other.master == null or other.master == master or other.is_dead() or other._spawn > 0.0:
			continue
		var gap := other.global_position.distance_squared_to(global_position)
		if gap < foe_gap and _can_reach(other):
			foe_gap = gap
			_foe = other


## A raised skeleton with no one to fight stays near its master: it walks toward them until it is
## close, and hops what blocks the way.
func _follow_master(speed: float) -> void:
	var to := master.center() - center()
	var coming := absf(to.x) > FOLLOW_GAP and to.length() < FOLLOW_REACH and root_time <= 0.0
	velocity.x = (signf(to.x) * speed if coming else 0.0) + _knock_x + _drift.x
	if (is_on_floor() and coming and _nojump_time <= 0.0
			and (is_on_wall() or (to.y < -50.0 and absf(to.x) < 140.0))):
		velocity.y = MOB_JUMP_HIGH if to.y < -50.0 else MOB_JUMP
	move_and_slide()


## In a network game the machine that drives a raised skeleton's master tells the others where it is
## and what it is doing; theirs only show it.
func _share_raised(delta: float) -> void:
	if master == null or puppet or not Net.online():
		return
	_master_sync -= delta
	if _master_sync > 0.0:
		return
	_master_sync = 0.05
	Net.send(self, &"_raised_at", [global_position, facing, is_drawing_back()])


@rpc("authority", "call_remote", "unreliable")
func _raised_at(at: Vector2, face: float, swing: bool) -> void:
	net_position = at
	net_facing = face
	net_swing = swing


## A blow struck on a machine where this one is only a puppet (see `Blows`). Under the dedicated
## server nobody sends blows, since the server drives everything.
@rpc("any_peer", "call_remote", "reliable")
func _struck_elsewhere(amount: int, school: String, throw: Vector2, striker: String) -> void:
	if not puppet and not Net.server_drives:
		Blows.strike_creature(self, amount,
			Blows.striker_named(self, striker, multiplayer.get_remote_sender_id()), school, throw)


## A punch thrown on another machine lands on the one that drives this creature (see `Punch`).
## Under the dedicated server nobody sends punches, since the server drives everything.
@rpc("any_peer", "call_remote", "reliable")
func _struck_by_a_punch(puncher: String) -> void:
	if puppet or Net.server_drives:
		return
	var from := Blows.striker_named(self, puncher, multiplayer.get_remote_sender_id()) as Wizard
	if from != null:
		MatchStats.of(self).strike(from)
		take_damage(Damage.from_the_striker(Punch.DAMAGE, from), "", false, from)
		MatchStats.of(self).strike(null)


## A giant's foot has come down where it is driven.
@rpc("authority", "call_remote", "reliable")
func _stomped(from: Vector2, face: float) -> void:
	stomp.show_landing(from, face)


## A roaming enemy that has not noticed anyone: it stands about, or shuffles a little way one
## direction or the other.
func _amble(delta: float, speed: float) -> void:
	_wander_time -= delta
	if _wander_time <= 0.0:
		_wander_time = _dice.randf_range(1.5, 4.0)
		_wander = [-1.0, 0.0, 1.0][_dice.randi() % 3]
	if is_on_wall():
		_wander = -_wander
	velocity.x = _wander * speed * 0.35 + _knock_x + _drift.x
	move_and_slide()


## A guard with nobody near stands at its post, facing the way it was put, and walks back to it if
## it was drawn away.
func _hold_post(speed: float) -> void:
	var off := post_x - global_position.x
	if absf(off) <= 6.0:
		facing = _post_facing
	velocity.x = (signf(off) * speed if absf(off) > 6.0 else 0.0) + _knock_x + _drift.x
	move_and_slide()


## A walker that is close enough draws back, then lunges at the one it drew back at. If they moved
## away or fell during the wind-up, it misses.
func _update_melee(delta: float, target: Node2D, distance: float) -> void:
	# A giant that walks into a stone wall or boulder swings at it, even with the player out of reach.
	if kinds[kind].effect == "smash" and _windup <= 0.0 and _cooldown <= 0.0 and stomp.wall_ahead():
		_draw_back(null)
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			var struck := _swung_at()
			if kinds[kind].effect == "smash":
				stomp.land()
			elif (struck != null and struck.center().distance_to(center()) < _reach() + 10.0
					and _can_reach(struck)):
				_attack(struck)
			_lunge = 1.0
			_cooldown = CONTACT_COOLDOWN
		return
	if _cooldown <= 0.0 and distance < _reach() and _can_reach(target):
		_draw_back(target)


## Begins a swing, with its warning.
func _draw_back(at: Node2D) -> void:
	_swing_at = at
	_windup = _windup_time()
	if kinds[kind].effect == "smash":
		_visual.sprite_frames.set_animation_speed("attack", 3.0 / smash_windup)
		if at != null and at.global_position.x != global_position.x:
			facing = signf(at.global_position.x - global_position.x)  # (before the warning, not after)
		stomp.telegraph()


## Whoever the swing was begun at, while they still stand and can be seen; otherwise nobody.
func _swung_at() -> Node2D:
	if not is_instance_valid(_swing_at):
		return null
	if _swing_at is Wizard:
		return _swing_at if not _swing_at.dead and WizardStatus.is_seen_by(_swing_at, null) else null
	return _swing_at if not _swing_at.is_dead() else null


## How far a melee enemy's hit reaches: a giant's stomp reaches much farther than a fist.
func _reach() -> float:
	return Stomp.REACH if kinds[kind].effect == "smash" else CONTACT_RANGE


func _windup_time() -> float:
	return smash_windup if kinds[kind].effect == "smash" else WINDUP


## A shooter in range charges its shot (a glow builds in front of it), then fires.
func _update_shooter(delta: float, distance: float, sees: bool, shot: Dictionary) -> void:
	if _charge > 0.0:
		_charge -= delta
		if _charge <= 0.0:
			_shoot(shot)
		return
	if distance < SPIT_RANGE and sees:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			_shot_timer = shot["interval"]
			_charge = shot.get("charge", CHARGE)


## Fires one of this enemy's shots at its target, in its school color.
func _shoot(shot: Dictionary) -> void:
	var origin := center() + Vector2(facing * _body_size.x * 0.5, -4.0)
	EnemyBolt.fire(get_parent(), origin, _quake_target(origin, _target().center()), _school_color(),
		shot["damage"], self)
	Sfx.cue("mob_" + kind, "shoot", origin)


## Who this enemy is after: a decoy it has noticed, otherwise the player.
func _target() -> Node2D:
	if is_instance_valid(_foe) and not _foe.is_dead():
		return _foe
	# (no farther off than it notices anyone, or it would pick one and then take no notice of it)
	var decoy := Decoy.nearest(get_tree(), center(),
		minf(DECOY_NOTICE, GUARD_NOTICE) if guards else DECOY_NOTICE)
	if decoy != null and _can_reach(decoy):
		return decoy
	# (a wizard who left the game a moment ago is a freed node, until the next look round)
	return player if is_instance_valid(player) else null


## True when nothing solid stands between the enemy and its target.
func _can_reach(target: Node2D) -> bool:
	var query := PhysicsRayQueryParameters2D.create(center(), target.center())
	query.collision_mask = 1  # terrain only; platforms do not block
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## True when the enemy can see its target: no stone in the way, and no smoke or darkness either.
func _sees(target: Node2D) -> bool:
	return _can_reach(target) and not SpellTargets.sight_blocked(get_tree(), center(),
		target.center(), self)


## Damage from a spell of the given school. Weak to a school takes double; resisting it takes
## nothing.
## A frozen enemy hit by force or earth shatters out of the ice and takes extra.
## A Barrier negates only a projectile (shot true); anything else gets through it.
func take_damage(amount: int, school := "", _shot := false, by: Node = null) -> void:
	if _dead or _spawn > 0.0 or puppet or not SpellTargets.decides():
		return
	var data: MobKind = kinds[kind]
	var dealt := amount
	if school != "" and school == data.resist:
		dealt = 0
	elif school != "" and school == data.weak:
		dealt = amount * 2
	# a hexed enemy takes half again as much, from the one who cast the hex
	dealt = roundi(dealt * Hex.multiplier(get_tree(), self, by))
	if _frozen_time > 0.0 and Damage.shatters(Damage.kind_of(school)):
		dealt = roundi(dealt * 1.5)
		_frozen_time = 0.0
		Shatter.spawn(get_parent(), center(), Color("#cdeeff"))
		Sfx.cue("mob_" + kind, "shatter", center())
	var text_at := center() + Vector2(0, -_body_size.y * 0.5 - 6.0)
	if dealt <= 0:
		FloatText.spawn(get_parent(), text_at, "Resisted", Color(0.75, 0.75, 0.82), 0.8)
		MatchStats.of(self).strike(null)
		return
	hp -= dealt
	# (a blow past the last of its strength counts only for what was left)
	var counted := float(dealt) + minf(float(hp), 0.0)
	_since_hit = 0.0
	if data.effect == "dummy" and hp <= 0 and not felled_stays:
		hp = max_hp  # a dummy is never beaten: it stands up again
	_flash = 1.0
	var weak := dealt > amount
	hurt.emit(dealt)
	FloatText.spawn(get_parent(), text_at, "%d%s" % [dealt, "!" if weak else ""],
		Color("#ff9a3a") if weak else Color("#fff0a0"), 1.25 if weak else 1.0)
	# Sparks take the spell's color, not the enemy's.
	var spark: Color = SpellData.SCHOOL_COLORS.get(school, _school_color())
	Fx.burst(get_parent(), center(), spark, 8, 120.0, 0.3, true)
	if hp <= 0:
		_die()
	else:
		Sfx.cue("mob_" + kind, "hurt", center())
		if maxf(_windup, _charge) <= 0.0 and not _fainted and _visual.sprite_frames.has_animation("hit"):
			_visual.play("hit")
	MatchStats.of(self).hit(self, counted)


## A defeated enemy bursts into smoke and its school's sparks, plays its death tumble, then
## disappears.
func _die() -> void:
	_dead = true
	if Blows.is_everyones(self) and not puppet:
		Net.send(self, &"_fell")  # the others' puppets of it fall too
	remove_from_group("mobs")
	set_physics_process(false)
	# Shots and spells pass through a body that is already falling over.
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	_windup = 0.0
	_charge = 0.0
	_frozen_time = 0.0
	# one struck down while it was still getting up is up no longer: it falls like any other
	_spawn = 0.0
	rises = false
	Sfx.cue("mob_" + kind, "die", center())
	Fx.burst(get_parent(), center(), _school_color(), 18, 180.0, 0.6, true)
	Fx.smoke(get_parent(), center(), Color(0.25, 0.2, 0.3, 0.6), 5, 30.0)
	GameCamera.shake_near(get_tree(), global_position, 0.18, SHAKE_REACH)
	if _visual.sprite_frames.has_animation("death"):
		_visual.play("death")
	else:
		var tween := create_tween()
		tween.tween_property(self, "position:y", position.y + 30.0, 0.35).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(self, "modulate:a", 0.0, 0.35)
		tween.parallel().tween_property(self, "rotation", 1.2 * facing, 0.35)
		tween.tween_callback(queue_free)


@rpc("authority", "call_remote", "reliable")
func _fell() -> void:
	if not _dead:
		_die()


## It dropped out of the world where it is driven: it is gone, with nothing of a death to see.
@rpc("authority", "call_remote", "reliable")
func _fell_out() -> void:
	queue_free()


func _on_animation_finished() -> void:
	if _dead and _visual.animation == "death":
		var tween := create_tween()
		tween.tween_interval(0.4)
		tween.tween_property(self, "modulate:a", 0.0, 0.4)
		tween.tween_callback(queue_free)
	elif not _dead and _visual.animation in ["hit", "attack"]:
		_visual.play("idle")


func is_dead() -> bool:
	return _dead


## True while it draws back to strike.
func is_drawing_back() -> bool:
	return _windup > 0.0


## A Faint: all the stamina goes and the enemy drops to the ground for Wizard.FAINT_TIME seconds.
func faint(seconds := Wizard.FAINT_TIME) -> void:
	if _dead or _fainted:
		return
	_fainted = true
	_lie_side = facing
	stamina = 0.0
	_faint_left = seconds
	_windup = 0.0
	_charge = 0.0
	FloatText.spawn(get_parent(), center() + Vector2(0, -_body_size.y * 0.5 - 6.0), "Fainted",
		Color("#c4162f"), 1.0)
	Sfx.cue("mob_" + kind, "hurt", center())


func is_fainted() -> bool:
	return _fainted


func apply_no_jump(seconds: float) -> void:
	_nojump_time = maxf(_nojump_time, seconds)


## Holds the enemy where it stands, as a Flytrap does: it cannot walk, jump or be carried away by
## its own speed.
func is_rooted() -> bool:
	return root_time > 0.0


func apply_root(seconds: float) -> void:
	root_time = maxf(root_time, seconds)
	_knock_x = 0.0


func is_slowed() -> bool:
	return _slow_time > 0.0


func apply_slow(seconds: float) -> void:
	if kinds[kind].school == "Water":
		return  # water enemies cannot be slowed by ice or snow
	_slow_time = maxf(_slow_time, seconds)


## Encases the enemy in ice: it cannot move or attack until it thaws or something shatters it.
## Returns false for ice enemies, which shrug it off.
func freeze(seconds: float) -> bool:
	if not SpellTargets.decides():
		return true  # (a puppet's spell: the server does this to the body)
	if kinds[kind].school == "Water" or _dead:
		return false
	_frozen_time = maxf(_frozen_time, seconds)
	return true


func is_frozen() -> bool:
	return _frozen_time > 0.0


func is_wet() -> bool:
	return wet_time > 0.0


func is_burning() -> bool:
	return burning_time > 0.0


func is_oiled() -> bool:
	return oiled_time > 0.0


## True for an enemy that ice cannot hold: one already beaten.
func shrugs_off_cold() -> bool:
	return _dead


## How big the body is, for the block of ice that is built round it.
func body_extent() -> Vector2:
	return _body_size


func knock_back(impulse: Vector2) -> void:
	if not SpellTargets.decides():
		return  # (a puppet's spell: the server does this to the body)
	if _frozen_time > 0.0:
		impulse *= 0.4  # a block of ice is heavy
	if kinds[kind].effect == "smash":
		impulse *= 0.25  # a giant's bulk barely moves for a fireball
	_knock_x = impulse.x
	velocity.y = minf(velocity.y, impulse.y)  # a little lift for upward knocks


## A steady pull, such as a Black Hole's. Call it every frame the pull lasts.
func pull(force: Vector2, delta: float) -> void:
	_drift += force * delta


## An enemy hits whoever it swung at. Its effect on a wizard (a knockback) comes after the damage.
func _attack(target: Node2D) -> void:
	var data: MobKind = kinds[kind]
	_lunge = 1.0
	if not target is Wizard:
		Blows.land(target, data.damage + hit_bonus, self)
		Sfx.cue("mob_" + kind, "whoosh", target.center(), -6.0)
		return
	var impulse := Vector2(signf(target.global_position.x - global_position.x) * 420.0,
		-160.0) if data.effect == "knockback" else Vector2.ZERO
	Blows.land(target, data.damage + hit_bonus, self, "", impulse)
	Sfx.cue("mob_" + kind, "rocks" if data.school == "Earth" else "whoosh", target.center(), -6.0)


func _process(delta: float) -> void:
	_idle_t += delta
	_flash = maxf(_flash - delta * 6.0, 0.0)
	_animate(delta)
	queue_redraw()
	_overlay.queue_redraw()


## Picks the animation for what the enemy is doing: attacking (the wind-up of a hit, the charge of a
## shot), flinching, walking or idling.
func _animate(delta: float) -> void:
	var lunge := 0.0
	if _lunge > 0.0:
		lunge = roundf(sin(_lunge * PI) * 8.0) * facing
		_lunge = maxf(_lunge - delta * 3.0, 0.0)
	# (a puppet glides, so physics never says it is on the floor)
	var moving := (not _dead and not _fainted and _frozen_time <= 0.0 and absf(velocity.x) > 5.0
		and (puppet or is_on_floor()))
	var wanted := "idle"
	if _fainted and _visual.sprite_frames.has_animation("death"):
		wanted = "death"
	elif _windup > 0.0 or _charge > 0.0:
		wanted = "attack"
	elif moving and _visual.sprite_frames.has_animation("walk"):
		wanted = "walk"
	var busy: bool = _visual.animation == "hit" or (_visual.animation == "attack"
		and _visual.is_playing())
	if rises and _spawn > 0.0:
		wanted = _visual.animation  # getting up out of the ground: _climb_out sets the frame
	if not _dead and _visual.animation != wanted and not (busy and wanted != "attack"):
		_visual.play(wanted)
	# one with no fall of its own is toppled over instead
	var lies := _fainted and not _visual.sprite_frames.has_animation("death")
	_visual.rotation = lerp_angle(_visual.rotation, PI * 0.5 * _lie_side if lies else 0.0,
		minf(delta * 5.0, 1.0))
	_visual.speed_scale = 0.0 if _frozen_time > 0.0 or lies or (rises and _spawn > 0.0) else 1.0
	_visual.position = Vector2(lunge, 0.0)
	_visual.scale = Vector2(_base_scale, _base_scale)
	_visual.flip_h = facing < 0.0
	if _material:
		var charging := 0.0
		if _windup > 0.0:
			charging = 0.35 * (1.0 - _windup / WINDUP)
		_material.set_shader_parameter("flash", maxf(_flash, charging))
		_material.set_shader_parameter("flash_color",
			Color.WHITE if _flash > charging else _school_color().lightened(0.5))
		_material.set_shader_parameter("frozen", 1.0 if _frozen_time > 0.0 else 0.0)


## A soft shadow under the enemy on the ground below it.
func _draw() -> void:
	if _dead:
		return
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -2),
		global_position + Vector2(0, 260))
	query.collision_mask = 1 | 16
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var below: float = hit["position"].y - global_position.y
	var fade := clampf(1.0 - below / 220.0, 0.15, 1.0)
	var width := _body_size.x * 0.6 * (0.6 + 0.4 * fade)
	var points := PackedVector2Array()
	for i in 18:
		points.append(Vector2(cos(TAU * i / 18.0) * width, below + sin(TAU * i / 18.0) * width * 0.25))
	draw_colored_polygon(points, Color(0, 0, 0, 0.3 * fade))


## Things drawn over the sprite: the shot charging, the ice block and the health bar.
func _draw_overlay() -> void:
	if _dead:
		return
	var o := _overlay
	if _charge > 0.0:
		# A pixel orb of the enemy's magic gathering in front of it.
		var k := 1.0 - _charge / CHARGE
		var at := _body_center + Vector2(facing * _body_size.x * 0.5, -4.0)
		var c := _school_color()
		Fx.draw_glow(o, at, 6.0 + 12.0 * k, Color(c.r, c.g, c.b, 0.5 + 0.5 * k))
		var across := 16 * (1 + int(floorf(k * 2.0)))  # it swells through three sizes, each drawn
		var orbs := PixelFx.frames("dark_orb_%d" % across, 12.0, true)
		var orb := orbs.get_frame_texture("default",
			int(_idle_t * 12.0) % orbs.get_frame_count("default"))
		o.draw_texture(orb, (at - Vector2.ONE * across * 0.5).round(), c.lightened(0.4))
	if hp < max_hp:
		var width := 28.0
		var top := _body_center.y - _body_size.y * 0.5 - 9.0
		var bar := Rect2(Vector2(-width * 0.5, top), Vector2(width, 4.0))
		o.draw_rect(bar.grow(1.0), Color(0.05, 0.03, 0.08, 0.85))
		o.draw_rect(Rect2(bar.position, Vector2(width * clampf(float(hp) / max_hp, 0.0, 1.0), 4.0)),
			Color("#e84a5f"))


## While the ground shakes, a shooter's aim is turned a few degrees off its mark.
func _quake_target(origin: Vector2, target: Vector2) -> Vector2:
	if not Earthquake.is_shaking(get_tree()):
		return target
	return origin + (target - origin).rotated(deg_to_rad(_dice.randf_range(-Earthquake.AIM_DEGREES,
		Earthquake.AIM_DEGREES)))
