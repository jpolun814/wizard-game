class_name Octopus
extends Node2D

## Octopus: tentacles of water rising from a pool on the ground round the caster. An arm lashes
## anyone or anything that comes close, with a small hit, a shove and a soaking, and each arm is
## used once; arms also bat away whatever flies or falls at the caster. It stays until the caster
## is moved (by their own legs or by anything else), or its arms are all used. It is water: it
## puts out fire and keeps its caster wet.

const ARMS := 8
const REACH := 78.0        # from the caster's middle: what counts as close
const GAP := 0.7           # seconds between two arms taking the same body
const HARM := 8
const SHOVE := 420.0
const MOVED := 8.0         # pixels from where it stands that count as moving
const WET_RADIUS := 36.0   # the water round the caster's body
const ROOTS := 66.0        # how far from the pool's middle the outermost arm stands
const STEP_DOWN := 24.0    # floor this far above or below the caster's feet is not the pool's floor
const LASH := 0.14         # seconds an arm takes to strike out
const MELT := 0.45

var caster: Wizard
var level := 1
var _count := ARMS
var _arms: Array = []     # {root, front, used, lash (time, -1 idle), to (both world), phase}
var _look := WaterTentacles.new()
var _foot := Vector2.ZERO  # the middle of the pool, on the ground
var _anchor := Vector2.INF
var _age := 0.0
var _melt := -1.0
var _ready_at := {}       # body -> the age an arm may take it again


func _ready() -> void:
	_count = roundi(Spell.grown_for("Octopus", "arms", float(ARMS), level))
	for group in ["danger", "waters", "lasting", "held_up"]:
		add_to_group(group)
	for k in _count:
		_arms.append({"root": Vector2.ZERO, "front": false, "used": false, "lash": -1.0,
			"to": Vector2.ZERO, "phase": k * 1.7})
	add_child(_look)
	if is_instance_valid(caster):
		if WizardNet.stands(caster) or caster.flying:
			_anchor = caster.global_position
		global_position = caster.center()
		_lay_pool()
	Sfx.cue("Octopus", "rise", global_position, -3.0)


## Whose spell holds still with them: what moving them would end (see the AI's pricing of a move).
func holder() -> Wizard:
	return caster


## It ends when its caster moves.
func ends_on_move() -> bool:
	return _melt < 0.0


## The spell these arms are of, and how much of them is left to use (see BrainHeld).
func spell_name() -> String:
	return "Octopus"


func share_left() -> float:
	return float(arms_left()) / maxf(float(_count), 1.0)


func arms_left() -> int:
	return _arms.filter(func(a: Dictionary) -> bool: return not a["used"]).size()


func wets(point: Vector2) -> bool:
	if _melt >= 0.0 or not is_instance_valid(caster):
		return false
	return _pool().has_point(point) or point.distance_to(caster.center()) < WET_RADIUS


## Whether its pool, or the water round its caster, meets a flame.
func washes(flame: Touching) -> bool:
	if _melt >= 0.0 or not is_instance_valid(caster):
		return false
	return flame.meets_box(_pool()) or flame.meets_circle(caster.center(), WET_RADIUS)


func _pool() -> Rect2:
	var half := WaterTentacles.pool_half()
	return Rect2(_foot.x - half, _foot.y - 20.0, half * 2.0, 32.0)


func danger_at(point: Vector2) -> bool:
	return (_melt < 0.0 and arms_left() > 0 and is_instance_valid(caster)
			and SupposedWizard.would_touch_circle(caster.center(), REACH, point))


func end() -> void:
	_start_melt()


func _start_melt() -> void:
	if _melt < 0.0:
		_melt = 0.0
		Sfx.cue("Octopus", "melt", global_position, -4.0)


func _physics_process(delta: float) -> void:
	_age += delta
	if _melt >= 0.0:
		_melt += delta
		if _melt >= MELT:
			queue_free()
		_pose()
		return
	if not is_instance_valid(caster) or caster.dead:
		_start_melt()
		return
	if _anchor == Vector2.INF:
		# cast in the air: it holds from where they land (falling is not a move of their own)
		if WizardNet.stands(caster):
			_anchor = caster.global_position
		_lay_pool()  # (the pool follows them down)
	elif caster.global_position.distance_to(_anchor) > MOVED:
		_start_melt()
		return
	global_position = caster.center()
	visible = not (caster.is_likeness() and caster.out_of_sight)
	Substances.soak(caster)
	for arm: Dictionary in _arms:
		if arm["lash"] >= 0.0:
			arm["lash"] += delta
	_lash_bodies()
	_swat_shots()
	if arms_left() == 0 and _arms.all(
			func(a: Dictionary) -> bool: return a["lash"] < 0.0 or a["lash"] > LASH * 2.0):
		_start_melt()
	_pose()


func _pose() -> void:
	_look.pose(_arms, _age, LASH, 0.0 if _melt < 0.0 else clampf(_melt / MELT, 0.0, 1.0))


## The pool is at the caster's feet, or on the ground just under them; the arms stand across it,
## only where there is floor. Every other arm stands in front, never the ones nearest the middle.
func _lay_pool() -> void:
	_foot = caster.global_position
	var under := SpellTargets.ground_below(get_world_2d(), caster.center())
	if absf(under.y - _foot.y) <= STEP_DOWN:
		_foot.y = under.y
	var half := WaterTentacles.pool_half()
	var slices: Array = []
	for offset in range(int(-half), int(half), WaterTentacles.SLICE):
		if _floor_at(_foot.x + offset + WaterTentacles.SLICE * 0.5) != Vector2.INF:
			slices.append(offset)
	_look.lay(_foot, slices)
	for k in _count:
		var x := lerpf(-ROOTS, ROOTS, k / maxf(_count - 1.0, 1.0))
		var root := _floor_at(_foot.x + x)
		while root == Vector2.INF and absf(x) > 4.0:
			x *= 0.7
			root = _floor_at(_foot.x + x)
		_arms[k]["root"] = root if root != Vector2.INF else _foot
		_arms[k]["front"] = absf(x) > 26.0 and k % 2 == 0


## The floor of the pool at a place across it, or INF where there is none (past a ledge).
func _floor_at(x: float) -> Vector2:
	var found := SpellTargets.ground_below(get_world_2d(), Vector2(x, _foot.y - 4.0))
	if absf(found.y - _foot.y) <= STEP_DOWN:
		return found
	# (with no ground under them at all, as in a flying world, the water is at their feet)
	var below := SpellTargets.ground_below(get_world_2d(), Vector2(_foot.x, _foot.y - 4.0))
	return Vector2(x, _foot.y) if absf(below.y - _foot.y) > STEP_DOWN else Vector2.INF


## An arm not yet used, the one that stands nearest a place.
func _free_arm(toward: Vector2) -> Dictionary:
	var best := {}
	var gap := INF
	for arm: Dictionary in _arms:
		if arm["used"]:
			continue
		var off: float = (arm["root"] as Vector2).distance_to(toward)
		if off < gap:
			gap = off
			best = arm
	return best


func _strike(arm: Dictionary, at: Vector2) -> void:
	arm["used"] = true
	arm["lash"] = 0.0
	arm["to"] = at
	Sfx.cue("Octopus", "lash", at, -5.0)
	Fx.burst(get_parent(), at, Color(0.75, 0.92, 1.0, 0.9), 8, 110.0, 0.35, false)


func _lash_bodies() -> void:
	for body in SpellTargets.all(get_tree()):
		if body == caster or _age < float(_ready_at.get(body, 0.0)):
			continue
		if not Touching.of(body).meets_circle(global_position, REACH):
			continue
		var middle := SpellTargets.center_of(body)
		var arm := _free_arm(middle)
		if arm.is_empty():
			return
		_ready_at[body] = _age + GAP
		_strike(arm, middle)
		var away := (middle - global_position).normalized()
		away = Vector2(signf(away.x) if away.x != 0.0 else 1.0, -0.35).normalized()
		SpellTargets.hurt(body, HARM, "Water", false, false, self)
		Substances.soak(body)
		if body is Mob:  # (not the group: a mob the blow has just beaten has left it)
			body.knock_back(away * SHOVE)
		else:
			body.push(away * SHOVE)


## One cast is one source of harm (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## Anything flying or falling at the caster is batted away by an arm, whoever cast it. A shot that
## could not hurt them (still leaving their body, or theirs to catch) is let be.
func _swat_shots() -> void:
	for shot in get_tree().get_nodes_in_group("shots"):
		if not is_instance_valid(shot) or shot.is_queued_for_deletion():
			continue
		if shot.has_method("can_hit") and not shot.can_hit(caster):
			continue
		var at: Vector2 = shot.global_position
		if (not Touching.of(shot).meets_circle(global_position, REACH)
				or _way_of(shot).dot(global_position - at) <= 0.0):
			continue  # too far off, or going away
		var arm := _free_arm(at)
		if arm.is_empty():
			return
		_strike(arm, at)
		_bat(shot, at)


## Which way a shot is moving. (Not every shot tells its speed; every one tells its heading.)
func _way_of(shot: Node2D) -> Vector2:
	if shot.has_method("velocity") and shot.velocity() != Vector2.ZERO:
		return shot.velocity()
	return shot.heading()


## A boulder is knocked off to the side it is on; a shot that can take a knock does; any other is
## put out.
func _bat(shot: Node2D, at: Vector2) -> void:
	if shot.is_in_group("rocks"):
		var side := signf(at.x - global_position.x)
		shot.reflect(Vector2(side if side != 0.0 else caster.facing, -0.6))
	elif shot.has_method("deflected"):
		shot.deflected()
	else:
		shot.queue_free()


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_melt", "_count"])
