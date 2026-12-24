class_name Slam
extends Node2D

## Slam: wind rises from a spot, then whoever is still standing on it, the caster too, is thrown
## straight up and driven back down. Stepping off the spot is the way out of it.
##
## Each machine moves the bodies it drives and leaves the rest to theirs (as an Eagle does with
## whoever it carries).

const WARNING := 0.25     # seconds the wind rises before it takes hold
const RISE := 0.6
const FALL := 0.25
const HEIGHT := 140.0     # how high it tosses, grown with the level
const HALF := 40.0        # half the width of the spot: about two wizards across
const NEAR_GROUND := 40.0 # feet this far from the spot's ground still stand on it
const DAMAGE := 10        # on landing, grown with the level
const DAZE_STEP := 0.2    # the daze is renewed this far ahead while they are in the air
const STREAKS := 6
const UPDRAFT_REACH := 56.0 # how high the warning puffs rise
const UPDRAFT_SPEED := 260.0
const PRESS_LEAD := 0.15  # how long before the drop the air comes down over them
const PRESS_REACH := 80.0 # how far above a body the air comes from
const PRESS_SPEED := 620.0

var caster: Wizard
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var in_air := false  # the spot is a point in the air, round someone who was up there
var _age := 0.0
var _taken: Array[Dictionary] = []  # {"body", "from", "land"}
var _thrown := false
var _streaks: Array[AnimatedSprite2D] = []
var _presses: Array[Dictionary] = []  # {"body", "streaks"}: the air driving one of them down


## Where the wind gathers: the ground under the point drawn, or the point itself where there is no
## ground at all (the sky).
static func spot(world: World2D, point: Vector2) -> Vector2:
	var from := point + Vector2(0.0, -40.0)
	var query := PhysicsRayQueryParameters2D.create(from, point + Vector2(0.0, 800.0))
	query.collision_mask = 1 | 16
	if world.direct_space_state.intersect_ray(query).is_empty():
		return point
	var ground := SpellTargets.surface_over(world, point)
	# a plank or a stair over that ground is what stands under the point
	query = PhysicsRayQueryParameters2D.create(from, ground)
	query.collision_mask = 16
	var plank := world.direct_space_state.intersect_ray(query)
	return plank["position"] if not plank.is_empty() else ground


## The spot a ^ drawn at a point takes, as {spot, in_air}: the point itself when someone is in the
## air there, else the ground under it.
static func choose(wizard: Wizard, point: Vector2) -> Dictionary:
	var ground := spot(wizard.get_world_2d(), point)
	for body: Node2D in SpellTargets.all(wizard.get_tree()):
		if (SpellTargets.center_of(body).distance_to(point) <= HALF
				and ground.y - body.global_position.y > NEAR_GROUND):
			return {"spot": point, "in_air": true}
	return {"spot": ground, "in_air": false}


## True when no rock lies between a wizard and the spot.
static func in_sight(wizard: Wizard, point: Vector2) -> bool:
	var world := wizard.get_world_2d()
	var at := spot(world, point)
	var seen := Vector2(at.x, minf(point.y, at.y - 24.0))
	var query := PhysicsRayQueryParameters2D.create(wizard.center(), seen)
	query.collision_mask = 1
	return world.direct_space_state.intersect_ray(query).is_empty()


func _ready() -> void:
	add_to_group("danger")
	add_to_group("lasting")
	z_index = 4
	for i in STREAKS:
		var gust := PixelFx.sprite("wind_bolt", 14.0)
		gust.frame = i
		gust.rotation = -PI * 0.5  # (pointing up)
		gust.modulate = Color(SpellData.SCHOOL_COLORS["Air"], 0.0)
		add_child(gust)
		_streaks.append(gust)
	Sfx.cue("Slam", "gather", global_position, -6.0)


func _physics_process(delta: float) -> void:
	_age += delta
	if not _thrown:
		_updraft()
		if _age >= WARNING:
			_toss()
		return
	var time := _age - WARNING
	_updraft()  # (still rising as they go up, and gone soon after)
	for held: Dictionary in _taken.duplicate():
		if not SpellTargets.affects(held["body"]):
			_taken.erase(held)
		else:
			_move(held, time)
	for i in _streaks.size():
		_streaks[i].modulate.a = maxf(0.8 - time * 3.0, 0.0)
	_press(time)
	if time >= RISE + FALL:
		_land()


## Puffs of wind rising out of the ground across the spot, thicker and brighter as it is about to
## take hold.
func _updraft() -> void:
	var share := minf(_age / WARNING, 1.0)
	for i in _streaks.size():
		var up := fmod(_age * UPDRAFT_SPEED + i * UPDRAFT_REACH * 0.37, UPDRAFT_REACH)
		var was := _streaks[i].position.y
		var across := (float(i) / (_streaks.size() - 1) - 0.5) * 2.0 * (HALF - 8.0)
		_streaks[i].position = Vector2(across, -up)
		_streaks[i].modulate.a = 0.55 + 0.4 * share
		if _streaks[i].position.y > was:  # back to the ground: not to be drawn gliding down there
			_streaks[i].reset_physics_interpolation()


## Streaks of wind pouring down onto each body from above, so it is seen driven down, not falling.
func _press(time: float) -> void:
	var since := time - (RISE - PRESS_LEAD)
	if since < 0.0:
		return
	for press: Dictionary in _presses:
		# (asked before it is given a type: a freed body may not be put in a typed variable)
		if not is_instance_valid(press["body"]):
			continue
		var body: Node2D = press["body"]
		var at := SpellTargets.center_of(body) - global_position
		var streaks: Array = press["streaks"]
		for i in streaks.size():
			var along := fmod(since * PRESS_SPEED + i * PRESS_REACH * 0.37, PRESS_REACH)
			var was: float = streaks[i].position.y
			streaks[i].position = at + Vector2((i % 3 - 1) * 14.0, along - PRESS_REACH)
			streaks[i].modulate.a = 0.95
			if streaks[i].position.y < was:  # back to the top: not to be drawn gliding up there
				streaks[i].reset_physics_interpolation()


## The wind for one body's way down, unseen until it starts to pour.
func _add_press(body: Node2D) -> void:
	var streaks: Array[AnimatedSprite2D] = []
	for i in STREAKS:
		var gust := PixelFx.sprite("wind_bolt", 14.0)
		gust.frame = i
		gust.rotation = PI * 0.5  # (the wind's picture runs sideways)
		gust.modulate = Color(SpellData.SCHOOL_COLORS["Air"], 0.0)
		add_child(gust)
		streaks.append(gust)
	_presses.append({"body": body, "streaks": streaks})


## True for a body on the spot.
func _caught(body: Node2D) -> bool:
	if in_air:
		return SpellTargets.center_of(body).distance_to(global_position) <= HALF
	return (absf(SpellTargets.center_of(body).x - global_position.x) <= HALF
		and absf(body.global_position.y - global_position.y) <= NEAR_GROUND)


func _toss() -> void:
	_thrown = true
	Sfx.cue("Slam", "toss", global_position, -4.0)
	for body: Node2D in SpellTargets.all(get_tree()):
		if not _caught(body) or body.has_meta(&"eagle"):
			continue
		var feet := body.global_position
		var query := PhysicsRayQueryParameters2D.create(feet + Vector2(0.0, -8.0),
			feet + Vector2(0.0, 800.0))
		query.collision_mask = 1 | 16
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		var land: float = hit["position"].y if not hit.is_empty() else feet.y
		_taken.append({"body": body, "from": feet, "land": land})
		_add_press(body)
		if body is Wizard and _drives(body):
			var wizard := body as Wizard
			WizardMotion.free_from_ground(wizard)
			if WizardShow.uses_parts(wizard):
				wizard.pose.play_once("knockback", RISE + FALL)


## True where this machine is the one that moves the body.
func _drives(body: Node2D) -> bool:
	if body is Wizard:
		return not (body as Wizard).is_likeness()
	return not (body as Mob).puppet


func _move(held: Dictionary, time: float) -> void:
	var body: CharacterBody2D = held["body"]
	if not _drives(body):
		return
	var from: Vector2 = held["from"]
	# (higher up in the same seconds, so a higher level also comes down harder)
	var height := Spell.grown_for("Slam", "height", HEIGHT, level)
	var to := Vector2(from.x, from.y - height * sin(minf(time / RISE, 1.0) * PI * 0.5))
	if time > RISE:
		var share := minf((time - RISE) / FALL, 1.0)
		to.y = lerpf(float(held.get("top", to.y)), float(held["land"]), share * share)
	# (rock stops it: a ceiling on the way up, or what it meets on the way down)
	if not body.test_move(body.global_transform, to - body.global_position):
		body.global_position = to
	if time <= RISE:
		held["top"] = body.global_position.y
	body.velocity = Vector2.ZERO
	if body is Wizard:
		(body as Wizard).daze_time = maxf((body as Wizard).daze_time, DAZE_STEP)


func _land() -> void:
	var damage := roundi(Spell.grown_for("Slam", "damage", DAMAGE, level))
	var lying := WizardPose.length_of("get_up")
	for held: Dictionary in _taken:
		var body: Node2D = held["body"]
		if not SpellTargets.affects(body):
			continue
		SpellTargets.hurt(body, damage, "Air", false, false, self)
		Fx.smoke(get_parent(), body.global_position, Color(0.75, 0.72, 0.68, 0.6), 7, 34.0)
		var wizard := body as Wizard
		if wizard == null or wizard.dead or not _drives(wizard):
			continue
		wizard.velocity = Vector2.ZERO
		wizard.daze_time = maxf(wizard.daze_time, lying)
		wizard.root_time = maxf(wizard.root_time, lying)
		if WizardShow.uses_parts(wizard):
			wizard.hurt_anim = 0.0  # (the flinch would use up half of the getting up)
			wizard.pose.play_once("get_up")
	Sfx.cue("Slam", "land", global_position)
	GameCamera.shake_near(get_tree(), global_position, 0.25, 500.0)
	queue_free()


func hit_source() -> Object:
	return self


func danger_at(point: Vector2) -> bool:
	if _thrown:
		return false
	if in_air:
		return point.distance_to(global_position) <= HALF
	return (absf(point.x - global_position.x) <= HALF
		and point.y <= global_position.y + 8.0 and point.y >= global_position.y - 90.0)
