class_name GolemForm
extends RefCounted

## Golem: a wizard who has covered themselves in the stone of the world they stand in. The ground
## grows up around them (GolemRise) and falls away from a
## man of stone. For a while they are slow and heavy, cannot cast, take half of every blow, jump low
## and shake the ground where they land, and have two
## blows: a click slams a fist, a right click brings both down with their whole weight. When the
## time is up the stone falls away. Reached as `wizard.golem`.

const RISE_TIME := 0.55  # the ground grows up around the wizard this long before the golem shows
const STAND_TIME := 0.6  # and the golem gets to its feet this long
const SLAM_DAMAGE := 40
const SLAM_COOLDOWN := 0.8
const SLAM_DELAY := 0.3    # the fist lands this long after the swing begins
const SLAM_PUSH := 520.0   # how hard whoever is hit is thrown back
const SMASH_DAMAGE := 80
const SMASH_COOLDOWN := 2.0
# both fists come down this long after the swing begins: a long time to see it coming
const SMASH_DELAY := 0.65
const SMASH_TIME := 1.15   # the whole swing, from the raised fists to standing again
const SMASH_PUSH := 800.0
const LAND_TIME := 0.4
const QUAKE_REACH := 220.0  # how far from where it lands the ground is shaken
const QUAKE_DEEP := 90.0    # and how far over and under that the shaking is felt
# how far under a creature another machine drives its floor may be: it glides after its place, and
# is drawn a little off the ground on a slope
const PUPPET_FLOOR := 6.0
const QUAKE_DAMAGE := 12    # to whoever stands on the ground there
## The golem's picture (art/mobs/golem, drawn by tools/wizard_parts/golem.py) is cut to the names a
## wizard's animations have.
const ANIMATIONS := {
	"idle": {"fps": 6.0}, "run": {"from": "walk", "fps": 9.0},
	"jump": {"fps": 10.0, "loop": false}, "fall": {"fps": 6.0},
	"cast": {"from": "idle", "fps": 6.0, "first": 0, "last": 0},
	"land": {"fps": 11.0, "loop": false},
	"release": {"from": "attack", "fps": 10.0, "loop": false},
	"smash": {"fps": 8.0, "loop": false},
	"rise": {"fps": 10.0, "loop": false},
	"hit": {"fps": 12.0, "loop": false}, "death": {"fps": 8.0, "loop": false},
}
const FRAMES := "res://art/mobs/golem"

static var form := Motion.of("Golem", "body")
static var speed: float = form["pace"]       # how much of a wizard's walking pace a golem has
static var jump: float = form["jump"]        # how much of a wizard's jump a golem has
static var taken: float = form["takes"]       # the share of every blow that gets through the stone
static var _dusts := {}  # rock texture -> its dust (see dust_of)
# seconds the stone stays on, after it has risen: read at the cast's level in begin
var duration := 0.0
var on: bool = false     # the wizard is a golem now (or is becoming one)
var shown: bool = false  # the golem is drawn: the ground has grown up and fallen away
var wizard: Wizard
var _rise := 0.0
var _left := 0.0
var _slam_cool := 0.0
var _slam_in := -1.0  # time until a swing that has begun lands
var _smash_cool := 0.0
var _smash_in := -1.0
var _smash_left := 0.0
var _land_left := 0.0
var _stand_left := 0.0
var _fall_speed := 0.0
var _was_left := false   # the buttons were down the last frame (a blow is a click)
var _was_right := false


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## How far a golem leaps, in tiles, as the map of ways has it for a wizard: rows, columns, and
## columns on the level. It goes up by the square of its jump, and along by its pace for as long as
## its jump lasts.
static func leap() -> Vector3i:
	return Vector3i(int(WorldBuilder.JUMP_ROWS * jump * jump),
		int(WorldBuilder.JUMP_COLS * jump * speed), int(WorldBuilder.JUMP_FAR * jump * speed))


## What a fist ("release") or both ("smash") strike with: all that is drawn ahead of the golem's
## middle in the frame shown as the blow lands.
static func blow(animation: String, facing: float) -> Drawn:
	var sheet := CharFrames.build(FRAMES, ANIMATIONS)
	var delay := SMASH_DELAY if animation == "smash" else SLAM_DELAY
	var picture := sheet.get_frame_texture(animation,
		floori(delay * sheet.get_animation_speed(animation)))
	var corner := WizardShow.frame_offset("golem") - picture.get_size() * 0.5
	return Drawn.of([picture], corner, facing, true)


## The ground grows up around the wizard, and a golem stands up out of it.
func begin(spell_level := 1) -> void:
	duration = Motion.number_level("Golem", "body", "for", spell_level)
	if on or wizard.dead or wizard.is_likeness():
		return
	wizard.bear.end()
	var spot := FormBody.room(wizard, FormBody.GOLEM)
	if spot == Vector2.INF:
		return
	wizard.global_position.x = spot.x  # (off a wall before the stone grows up there)
	on = true
	shown = false
	_rise = RISE_TIME
	_left = duration
	_rest()
	wizard.pen.drop()
	# held where they stand while the stone is made
	wizard.root_time = maxf(wizard.root_time, RISE_TIME + STAND_TIME)
	GolemRise.spawn(wizard.get_parent(), wizard.global_position, _earth(), RISE_TIME + STAND_TIME)
	Sfx.cue("Golem", "rocks", wizard.center(), -2.0)
	GameCamera.shake_near(wizard.get_tree(), wizard.global_position, 0.25, 500.0)


## The stone falls away. `later` is as for WildShape.end.
func end(later := false) -> void:
	if not on:
		return
	var was_shown := shown
	var was := FormBody.of(wizard)
	on = false
	shown = false
	_rest()
	if later:
		FormBody.shrink.call_deferred(wizard, was)
	else:
		FormBody.shrink(wizard, was)
	WizardShow.dress(wizard)
	if was_shown:
		Fx.debris(wizard.get_parent(), wizard.center(), _dust(), 14, 200.0)
		Fx.burst(wizard.get_parent(), wizard.global_position, _dust(), 18, 140.0, 0.6, false)
	Sfx.cue("Golem", "rocks", wizard.center(), -4.0)


## Nothing is begun, and nothing waits to be done again.
func _rest() -> void:
	_slam_cool = 0.0
	_smash_cool = 0.0
	_slam_in = -1.0
	_smash_in = -1.0
	_smash_left = 0.0
	_land_left = 0.0
	_stand_left = 0.0


## The driving machine has changed shape: a likeness only dresses to match.
func follow(shown_now: bool) -> void:
	if on != shown_now:
		on = shown_now
		shown = shown_now
		_rest()
		if on:
			# (this machine's own person is told as the stone begins to rise there, and swings at nothing
			# until it stands: they may be clicking. A likeness is told when the golem is seen.)
			_stand_left = RISE_TIME + STAND_TIME if WizardNet.is_mine(wizard) else STAND_TIME
		FormBody.fit(wizard)
		WizardShow.dress(wizard)


## True once the golem has its body: from when it is drawn where it is driven. A person's own
## machine is told of the golem as the stone begins to rise, and waits as long as the rising takes.
func risen() -> bool:
	return on and shown and _stand_left <= STAND_TIME


## The time left, for the AI and the status bubbles.
func time_left() -> float:
	return _left if on else 0.0


## Which of the golem's own animations is playing now, if one is: standing up, a smash, a landing.
## Empty when it is left to the body.
func anim() -> String:
	if _stand_left > 0.0:
		return "rise"
	if _smash_left > 0.0:
		return "smash"
	if _land_left > 0.0:
		return "land"
	return ""


## What a golem's frame does: the clock runs, the buttons swing, a swing lands a moment after it
## begins, and a landing shakes the ground.
## The golem's timers, as plain values for a snapshot (WizardState). Its shape is in the snapshot
## as golem_on.
func timers() -> Dictionary:
	return {
		"rise": _rise,
		"left": _left,
		"slam_cool": _slam_cool,
		"slam_in": _slam_in,
		"smash_cool": _smash_cool,
		"smash_in": _smash_in,
		"smash_left": _smash_left,
		"land_left": _land_left,
		"stand_left": _stand_left,
		"fall_speed": _fall_speed,
		"was_left": _was_left,
		"was_right": _was_right
	}


## Sets the timers back to what timers() gave.
func set_timers(t: Dictionary) -> void:
	_rise = t["rise"]
	_left = t["left"]
	_slam_cool = t["slam_cool"]
	_slam_in = t["slam_in"]
	_smash_cool = t["smash_cool"]
	_smash_in = t["smash_in"]
	_smash_left = t["smash_left"]
	_land_left = t["land_left"]
	_stand_left = t["stand_left"]
	_fall_speed = t["fall_speed"]
	_was_left = t["was_left"]
	_was_right = t["was_right"]
	FormBody.fit(wizard)


func tick(delta: float) -> void:
	if wizard.dead:
		# what the fallen had begun does not land, and the stone lies with them
		_slam_in = -1.0
		_smash_in = -1.0
		return
	if not shown:
		_rise -= delta
		if _rise <= 0.0:
			if not wizard.is_likeness() and not _take_room():
				return
			shown = true
			_stand_left = STAND_TIME
			FormBody.fit(wizard)
			WizardShow.dress(wizard)
			if not wizard.replaying:
				Fx.debris(wizard.get_parent(), wizard.center(), _dust(), 12, 180.0)
		return
	_left -= delta
	if _left <= 0.0 and not wizard.is_likeness():
		# (a person's own golem under the dedicated server ends when the server says so, see follow:
		# this machine was never told how long it has)
		end()
		return
	_stand_left = maxf(_stand_left - delta, 0.0)
	FormBody.fit(wizard)  # (a person's own machine takes the body when its rising is over)
	_land_left = maxf(_land_left - delta, 0.0)
	_smash_left = maxf(_smash_left - delta, 0.0)
	_slam_cool -= delta
	_smash_cool -= delta
	if WizardStatus.stops_swing(wizard):
		_slam_in = -1.0
		_smash_in = -1.0
	if _slam_in >= 0.0:
		_slam_in -= delta
		if _slam_in < 0.0:
			_land_slam()
	if _smash_in >= 0.0:
		_smash_in -= delta
		if _smash_in < 0.0:
			_land_smash()
	var left := wizard.pad.held(SpellData.LEFT)
	if left and not _was_left:
		slam()
	_was_left = left
	var right := wizard.pad.held(SpellData.RIGHT)
	if right and not _was_right:
		smash()
	_was_right = right
	if wizard.is_on_floor():
		if _fall_speed > 150.0:
			_land(clampf(_fall_speed / 420.0, 0.5, 1.3))
		_fall_speed = 0.0
	else:
		_fall_speed = maxf(_fall_speed, wizard.velocity.y)


## The wizard may have been shoved while the stone rose: the golem's body is put where it fits
## now, and where it fits nowhere the stone falls away. False then.
func _take_room() -> bool:
	var spot := FormBody.room(wizard, FormBody.GOLEM)
	if spot == Vector2.INF:
		end()
		var arena := wizard.get_parent() as Arena
		if arena != null:
			arena.casting.say_too_big(wizard)
		return false
	wizard.global_position = spot
	return true


## A swing of the fist, which is asked for on the pad with a click of the left button.
func slam() -> void:
	if not slam_ready():
		return
	_slam_cool = SLAM_COOLDOWN
	_smash_cool = maxf(_smash_cool, 0.5)
	_slam_in = SLAM_DELAY
	WizardShow.thrust(wizard, 0.6)


## Both fists brought down together: slow, and it hits much harder, and the ground shakes where it
## lands.
func smash() -> void:
	if not smash_ready():
		return
	_smash_cool = SMASH_COOLDOWN
	_slam_cool = maxf(_slam_cool, SMASH_TIME)
	_smash_in = SMASH_DELAY
	_smash_left = SMASH_TIME
	wizard.pen.drop()


## Whether a click would swing the fist now.
func slam_ready() -> bool:
	return _can_swing() and _slam_cool <= 0.0


## Whether a click would bring both fists down now.
func smash_ready() -> bool:
	return _can_swing() and _smash_cool <= 0.0


func _can_swing() -> bool:
	return (on and shown and _stand_left <= 0.0 and not wizard.dead and not wizard.fainted
			and not wizard.is_frozen() and _smash_left <= 0.0)


## The fist reaches whoever is in front of the wizard and close enough, seen or not.
func _land_slam() -> void:
	if wizard.replaying:
		return  # (a replay plays no sound or particles, and nothing but the server deals the blow)
	var fist := blow("release", wizard.facing)
	_strike(fist, SLAM_DAMAGE, Vector2(wizard.facing * SLAM_PUSH, -160.0))
	Sfx.cue("Golem", "rocks",
		wizard.center() + Vector2(wizard.facing * _ahead(fist) * 0.7, 0.0), 2.0)


func _land_smash() -> void:
	if wizard.replaying:
		return
	var fists := blow("smash", wizard.facing)
	var struck := _strike(fists, SMASH_DAMAGE, Vector2(wizard.facing * SMASH_PUSH, -380.0))
	# (the ground is shaken where the fists come down)
	_quake(wizard.global_position + Vector2(wizard.facing * _ahead(fists), 0.0), 1.4, struck)


## How far ahead of the golem's middle a blow's picture comes.
static func _ahead(fist: Drawn) -> float:
	return maxf(-fist.bounds.position.x, fist.bounds.end.x)


## The blow of the fists on whoever they reach, who are given back.
func _strike(fist: Drawn, damage: int, throw: Vector2) -> Array[Node2D]:
	var struck := Fist.struck(wizard, fist)
	for body in struck:
		var at := SpellTargets.center_of(body)
		if SpellTargets.decides():
			Blows.land(body, damage, wizard, "Earth", throw)
		Fx.burst(wizard.get_parent(), at, SpellData.SCHOOL_COLORS["Earth"], 12, 170.0, 0.4, true)
	return struck


## The golem comes down from a jump or a fall: the ground shakes.
func _land(strength: float) -> void:
	_land_left = LAND_TIME
	if not wizard.replaying:
		_quake(wizard.global_position, strength)


## The ground shaken where something heavy came down: the screens near it shake, dust and rock fly
## up, and whoever stands on the ground close by is thrown up
## and hurt a little, and a wall there is knocked about. `strength` is 1 for an
## ordinary landing. Those in `thrown` have their throw already, from the blow that shook the
## ground, so the shaking does not throw them: its weaker throw would take the place of theirs.
func _quake(at: Vector2, strength: float, thrown: Array[Node2D] = []) -> void:
	var tree := wizard.get_tree()
	# the shake is squared on the way to the screen, so it has to start high to be seen
	GameCamera.shake_near(tree, at, clampf(0.5 + 0.5 * strength, 0.0, 1.0), 900.0)
	Sfx.cue("Golem", "rumble", at, -6.0 + 4.0 * strength)
	Fx.burst(wizard.get_parent(), at, _dust(), int(14 * strength), 190.0, 0.6, false)
	Fx.debris(wizard.get_parent(), at, _dust(), int(8 * strength), 240.0)
	var reach := QUAKE_REACH * strength
	var shaken := Rect2(at - Vector2(reach, QUAKE_DEEP), Vector2(reach, QUAKE_DEEP) * 2.0)
	for body in SpellTargets.all(tree):
		if body == wizard:
			continue
		if not Touching.of(body).meets_box(shaken):
			continue
		var there := SpellTargets.center_of(body)
		if not _stands(body):
			continue  # nothing in the air feels the ground
		var side := signf(there.x - at.x) if there.x != at.x else 1.0
		var throw := Vector2.ZERO if thrown.has(body) else Vector2(side * 220.0, -300.0 * strength)
		if SpellTargets.decides():
			Blows.land(body, roundi(QUAKE_DAMAGE * strength), wizard, "Earth", throw)
	for thing in tree.get_nodes_in_group("breakables"):
		if thing is RockWall:
			thing.shake(at, reach * 1.2, 14.0 * strength)


## True for a body with its feet on the ground, whichever machine drives it. One driven elsewhere
## is not moved by physics here, so the engine knows of no floor under it: a wizard is told of it,
## and a creature is asked whether there is anything just below it.
func _stands(body: Node2D) -> bool:
	if body is Wizard:
		return WizardNet.stands(body)
	if body is Mob and body.puppet:
		return body.test_move(body.global_transform, Vector2(0.0, PUPPET_FLOOR))
	return body.is_on_floor()


func _earth() -> Texture2D:
	var arena := wizard.get_parent()
	var rock: Texture2D = (arena.earth_texture() if arena != null and arena.has_method("earth_texture")
		else null)
	return rock if rock != null else Wizard.GOLEM_EARTH


## The color of the ground's dust, from the ground itself.
func _dust() -> Color:
	return dust_of(_earth())


## The dust of a rock: all its pixels as one. Kept for each rock, which never changes, since a
## texture's pixels are read back from the graphics card and shrunk every time they are asked for.
static func dust_of(rock: Texture2D) -> Color:
	if _dusts.has(rock):
		return _dusts[rock]
	var image := rock.get_image() if rock != null else null
	if image == null:
		return Color("#8a6a4a")
	image.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	_dusts[rock] = image.get_pixel(0, 0).lightened(0.2)
	return _dusts[rock]
