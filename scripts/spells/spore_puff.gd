class_name SporePuff
extends Node2D

## Spore Puff: a cone drawn like Fire Breath's, with its point where the spores leave you and its
## mouth the way they
## should drift. Every spore leaves the caster's mouth at once, in one burst, and then hangs and
## drifts. Whoever breathes
## them takes damage a little at a time, whoever released them. Ground and walls stop them. Wind
## (Tornado, Gust) and water
## clear them.

const PUFFS := 24          # the spores of one cast, all let go together
const TICK := 0.5
const DAMAGE := 8
const SLOW_SECONDS := 1.0  # how long the choking lasts after the last breath of spores
const MIN_SPREAD := 0.45
const MAX_SPREAD := 1.3
const MIN_REACH := 110.0
const MAX_REACH := 230.0
const SPEED := 260.0
const DRAG := 1.4           # they slow quickly, then hang in the air
const LIFE := 4.5           # how long one puff lives
const FADE := 0.7           # how long it takes to thin away when the wind takes it
const TRAIL := 90  # ticks of where the puffs were kept

# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var min_spread := MIN_SPREAD  # the cone's narrowest and widest, grown with the level in _ready
var max_spread := MAX_SPREAD
var dice: RandomNumberGenerator
var caster: Wizard
var aim := 0.0
var spread := 0.8
var reach := 160.0
var turned_at_cast := 0.0  # which way the caster was turned as it went off (see SpellCast)
# where its dice have got to: a copy made late throws on from there, not from the cast's seed
var _dice_state: int:
	get:
		return dice.state
	set(value):
		dice.state = value
var _age := 0.0
var _way := 1.0  # which way they are turned now, kept for when there is no one to ask
var _mouth := Vector2.ZERO
var _thinning := -1.0  # counts down once the wind has taken it
## Where the puffs were at each of the last ticks, newest last, for a replay to ask where they were.
var _trail: Array = []
var _puffs: Array = []  # each is {pos, vel, born, age, size, stopped}
var _reported_bad_puff := false  # the diagnostic in _move_puffs speaks once per cast
var _texture: Texture2D


func _ready() -> void:
	min_spread = Spell.grown_for("Spore Puff", "spread", MIN_SPREAD, level)
	max_spread = Spell.grown_for("Spore Puff", "spread", MAX_SPREAD, level)
	add_to_group("clouds")
	add_to_group("covers")
	add_to_group("lasting")
	add_to_group("danger")
	add_to_group("touchers")
	position = Vector2.ZERO  # the puffs live in world space
	z_index = 3
	# (a cone drawn with no width or length, or one that arrived over the network spoiled: it pours
	# straight ahead)
	if not (is_finite(aim) and is_finite(spread) and is_finite(reach)):
		push_warning("Spore Puff: a cone with aim %s, spread %s, reach %s: poured straight ahead" % [aim,
			spread, reach])
		aim = 0.0 if not is_finite(aim) else aim
		spread = min_spread if not is_finite(spread) else spread
		reach = MIN_REACH if not is_finite(reach) else reach
	spread = clampf(spread, min_spread, max_spread)
	reach = clampf(reach, MIN_REACH, MAX_REACH)
	_texture = Fx.tex("smoke_01")
	# (by the cast and not by the body: the word of its turn may not have come to this machine yet)
	if turned_at_cast == 0.0:
		turned_at_cast = WizardStance.turned(caster) if is_instance_valid(caster) else 1.0
	_way = turned_at_cast
	if is_instance_valid(caster):
		caster.pose.stand_turned(_way)
	_mouth = _mouth_position()
	Sfx.cue("Spore Puff", "wind", _mouth, -4.0)
	for k in PUFFS:
		_spawn_puff()


func _physics_process(delta: float) -> void:
	_age += delta
	if _thinning >= 0.0:
		# (held at zero: below it would read as never cleared to whoever asks before the node goes)
		_thinning = maxf(_thinning - delta, 0.0)
		modulate.a = _thinning / FADE
		if _thinning == 0.0:
			queue_free()
		_keep([])  # (cleared spores are nowhere: a replay must count this tick too)
		return
	if is_instance_valid(caster):
		_way = WizardStance.turned(caster)
	_move_puffs(delta)
	_keep(_puffs.map(func(puff: Dictionary) -> Dictionary: return puff.duplicate()))
	_poison()
	if _puffs.is_empty():
		queue_free()
	queue_redraw()


## One more tick in `_trail`.
func _keep(puffs: Array) -> void:
	_trail.append(puffs)
	if _trail.size() > TRAIL:
		_trail.pop_front()


func _mouth_position() -> Vector2:
	var at: Vector2 = WizardStance.mouth(caster, _way) if is_instance_valid(caster) else _mouth
	if not at.is_finite():
		push_warning(
			"Spore Puff: the caster's mouth is at %s: the spores pour from where the last ones did" % at
		)
		return _mouth
	return at


## The way the spores leave the mouth now, mirrored if the caster has turned round since it went
## off, as Fire Breath does.
func _direction() -> Vector2:
	var drawn := Vector2.from_angle(aim)
	return Vector2(drawn.x * turned_at_cast * _way, drawn.y)


func _spawn_puff() -> void:
	var velocity := _direction().rotated(dice.randf_range(-0.5,
		0.5) * spread) * SPEED * (reach / 160.0) * dice.randf_range(0.7, 1.1)
	_puffs.append({"pos": _mouth, "vel": velocity, "born": _mouth, "age": 0.0,
		"size": dice.randf_range(0.8, 1.25), "stopped": false})


## Each puff drifts on, slowing, until it hangs in the air; a wall or the ground stops it where it
## hits.
func _move_puffs(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	for puff in _puffs:
		puff["age"] += delta
		var step: Vector2 = puff["vel"] * delta
		if (not _reported_bad_puff
				and not (puff["pos"].is_finite() and puff["vel"].is_finite() and step.is_finite())):
			# diagnostic only (no fix yet): the first puff that goes not finite is reported once, with what
			# it was and where the cast came from
			_reported_bad_puff = true
			push_warning(
				(
					"Spore Puff DIAGNOSTIC: puff pos %s vel %s age %s step %s; caster %s at %s "
					+ "facing %s, aim %s, spread %s, reach %s, mouth %s, spores left %d"
				)
				% [
					puff["pos"], puff["vel"], puff["age"], step,
					caster.name if is_instance_valid(caster) else "none",
					caster.global_position if is_instance_valid(caster) else Vector2.ZERO,
					caster.facing if is_instance_valid(caster) else 0.0,
					aim, spread, reach, _mouth, _puffs.size()
				]
			)
		var query := PhysicsRayQueryParameters2D.create(puff["pos"], puff["pos"] + step)
		query.collision_mask = 1
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			puff["pos"] += step
			puff["vel"] = (puff["vel"] * (1.0 - DRAG * delta)) + Vector2(0.0, -6.0 * delta)
		else:
			puff["pos"] = hit["position"]
			puff["vel"] = Vector2.ZERO
	_puffs = _puffs.filter(func(puff: Dictionary) -> bool: return puff["age"] < LIFE)


func _radius(puff: Dictionary) -> float:
	return lerpf(10.0, 30.0, clampf(puff["age"] / 1.2, 0.0, 1.0)) * puff["size"]


## Whether a wizard is in a puff, and so choking, which slows them (the group "touchers"):
## a person's machine asks again for every tick it plays over, since this node does not run in a
## replay.
func touch(body: Wizard) -> void:
	var then: Array = _puffs
	if body.replaying and body.replay_back > 0 and body.replay_back < _trail.size():
		# (where they were at that tick: a live tick asks on every one, and so does a replay)
		then = _trail[_trail.size() - 1 - body.replay_back]
	elif _thinning >= 0.0:
		return  # (the wind has taken them: they choke no one)
	var hitbox := Touching.of(body)  # (where the body is at the tick asked about)
	for puff in then:
		if body == caster and puff["pos"].distance_to(puff["born"]) < 60.0:
			continue
		if hitbox.meets_circle(puff["pos"], _radius(puff)):
			if not body.lungs.holding():
				body.apply_debuff("slow", SLOW_SECONDS)
			return


## Poisons everyone a puff is touching, as they get into the spores and again each `TICK` they stay
## in them. A puff still close to where it left the mouth cannot hurt the caster, as with any shot.
func _poison() -> void:
	for body in SpellTargets.all(get_tree()):
		if not HarmClock.is_ready(self, body):
			continue
		var hitbox := Touching.of(body)
		for puff in _puffs:
			if body == caster and puff["pos"].distance_to(puff["born"]) < 60.0:
				continue
			if hitbox.meets_circle(puff["pos"], _radius(puff)):
				if body is Wizard and body.lungs.holding():
					break  # whoever holds their breath is not poisoned
				HarmClock.count_from(self, body, TICK)
				SpellTargets.hurt(body, DAMAGE, "Flora", false, false, self)
				if body is Mob:  # (a wizard's slow is put on by WizardStep, on every tick: see touch)
					body.apply_slow(SLOW_SECONDS)
				break


## The wind takes it: it thins away.
func dissipate() -> void:
	if _thinning < 0.0:
		_thinning = FADE


## Where the spores are, for whatever meets them in the air (Elements): the box round every puff.
func extent() -> Rect2:
	if _puffs.is_empty():
		return Rect2(_mouth, Vector2.ZERO)
	var box := Rect2(_puffs[0]["pos"], Vector2.ZERO)
	for puff in _puffs:
		box = box.expand(puff["pos"])
	return box.grow(30.0)


func danger_at(point: Vector2) -> bool:
	if _thinning >= 0.0:
		return false
	for puff in _puffs:
		if SupposedWizard.would_touch(Touching.ball(_radius(puff)), Transform2D(0.0, puff["pos"]), point):
			return true
	return false


## Each puff is a soft green cloud that grows as it drifts and thins out towards the end of its
## life.
func _draw() -> void:
	for puff in _puffs:
		var color := Color(0.45, 0.8, 0.3, _opacity(puff))
		draw_set_transform(puff["pos"], _turn(puff), Vector2.ONE)
		draw_texture_rect(_texture, _square(puff), false, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The square a puff's picture is stretched over, round where the puff is.
func _square(puff: Dictionary) -> Rect2:
	var half := _radius(puff) * 1.6
	return Rect2(-half, -half, half * 2.0, half * 2.0)


func _turn(puff: Dictionary) -> float:
	return puff["age"] * 0.4 * (1.0 if puff["size"] > 1.0 else -1.0)


func _opacity(puff: Dictionary) -> float:
	var t: float = clampf(puff["age"] / LIFE, 0.0, 1.0)
	return 0.55 * sin(PI * clampf(t * 1.15, 0.0, 1.0))


## How far from its middle a puff's turned square can reach: to its corners.
func _corner(puff: Dictionary) -> float:
	return _square(puff).size.x * 0.5 * sqrt(2.0)


## Where the puffs are drawn (a turned square reaches to its corners): nowhere else do they cover
## anything.
func drawn_box() -> Rect2:
	var box := Rect2()
	for puff in _puffs:
		var reach := _corner(puff)
		var one := Rect2(to_global(puff["pos"]), Vector2.ZERO).grow(reach)
		box = box.merge(one) if box.has_area() else one
	return box


## How much of what is at a point shows through the puffs drawn over it (see Sight): one is thin,
## but where they hang thick on one another nothing is made out.
func lets_through(point: Vector2) -> float:
	var through := 1.0
	var local := to_local(point)
	for puff in _puffs:
		var from: Vector2 = local - (puff["pos"] as Vector2)
		# (most puffs are nowhere near: past its corners one covers nothing, whichever way it is
		# turned, and need not be read)
		var reach := _corner(puff) + 1.0
		if from.length_squared() > reach * reach:
			continue
		through *= PictureCover.square_lets_through(_texture, _square(puff),
			from.rotated(-_turn(puff)), _opacity(puff) * modulate.a)
	return through


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## Rewind: its own record (`_trail`) says where the puffs were.


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	# (where each puff hangs: poured again they would leave the mouth of a caster who has since
	# walked off, or left)
	return PackedStringArray(["_age", "_thinning", "_puffs", "_dice_state"])
