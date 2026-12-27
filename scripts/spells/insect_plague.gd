class_name InsectPlague
extends SpellEffect

## Insect Plague: a swarm of stinging insects. Each one has a place of its own, and stings whoever
## its picture touches; the harm of all that touch a body is added up and dealt on a steady beat.
## The swarm goes after the nearest wizard within reach, the caster too once it has been out a few
## seconds. One hit on it, a flame, water, smoke or wind, and the whole swarm disperses, and so does
## a swarm that meets a Barrier. It cannot make out anyone who has faded from sight (Sneak) or who
## stands behind a bank of smoke, and a stone wall stops it in its path. It gives up when it has had
## no one to follow for a while, and lasts no longer than a fixed time in all.

const RADIUS := 26.0            # how far from its middle the insects fly
const SIGHT := 520.0            # how far off it notices a wizard
# seconds after the cast in which it takes no notice of the one who cast it
const IGNORES_CASTER := 4.0
const SPEED_SHARE := 0.85       # how fast it flies, as a share of a wizard's running speed
const TICK := 0.66              # seconds between the blows that add up the stings
const STING := 1.0              # what one insect takes a second from a body it touches
const IDLE_LIMIT := 6.0         # seconds with no one to follow before it gives up
const HARD_LIMIT := 20.0        # the longest it lasts
const INSECTS := 4               # how many at level 1; each level adds to them
# how far over and under its cloud falling weather (snow, hail) is taken to reach
const WEATHER_REACH := 200.0
const ART := preload("res://art/fx/insect.png")
const SCATTER := 0.6              # seconds it takes to scatter

# each frame's shape: the hull round its picture's pixels (made when first asked for)
static var _hulls: Array[ConvexPolygonShape2D] = []

var insects := INSECTS  # grown with the level in _begin
var _idle := 0.0
# counts down from SCATTER once the swarm scatters: a clock, so a latecomer is told how far it is
var _thinning := -1.0
var _target: Wizard
var _stung := {}  # body id -> the harm of the stings on it since the last blow


func _begin(origin: Vector2, _aim_angle: float) -> void:
	insects = roundi(grown("insects", INSECTS))
	add_to_group("danger")
	_life = HARD_LIMIT
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	_add_shape(shape)
	global_position = origin + Vector2(0.0, -30.0)
	Sfx.cue("Insect Plague", "summon", origin, -8.0)


func _act(delta: float) -> void:
	if _thinning >= 0.0:
		_thinning = maxf(_thinning - delta, 0.0)
		modulate.a = _thinning / SCATTER
		if _thinning == 0.0:
			queue_free()
		return
	_target = _nearest_wizard()
	if _target == null:
		_idle += delta
		if _idle >= IDLE_LIMIT:
			disperse()
			return
	else:
		_idle = 0.0
		var to := SpellTargets.center_of(_target) - global_position
		if to.length() > 6.0:
			var step := to.normalized() * minf(Wizard.SPEED * SPEED_SHARE * delta, to.length())
			if not _walled(global_position + step):
				global_position += step
	if _struck():
		disperse()
		return
	if SpellTargets.decides():  # (a puppet's copy deals no harm, so it adds none up)
		_touch(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_sting()


## The nearest wizard within sight that it will follow: the caster only once the swarm has been out
## a while.
func _nearest_wizard() -> Wizard:
	var best: Wizard = null
	var best_gap := SIGHT
	var viewer := SpellTargets.still_here(caster)  # a swarm may outlive whoever sent it
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard.dead or (wizard == caster and _age < IGNORES_CASTER):
			continue
		if not WizardStatus.is_seen_by(wizard, viewer) or Sight.body_hidden(get_tree(),
			global_position, wizard, self):
			continue  # one who has faded from sight, or stands behind smoke, is not to be found
		var gap := SpellTargets.center_of(wizard).distance_to(global_position)
		if gap < best_gap:
			best_gap = gap
			best = wizard
	return best


## Where insect `k` is at an age, from the swarm's middle: the box of its picture. It is where it
## is drawn and where it stings. A swarm that is scattering flies apart.
func insect_box(k: int, age: float) -> Rect2:
	var round_it := _round(k, age)
	var at := Vector2(cos(round_it),
		sin(round_it * 1.3)) * RADIUS * (0.35 + 0.65 * fmod(float(k) * 0.37, 1.0))
	if _thinning >= 0.0:
		at *= 1.0 + 3.0 * clampf(1.0 - _thinning / SCATTER, 0.0, 1.0)
	var size := Vector2(ART.get_width() / 2, ART.get_height())
	return Rect2(at.floor() - (size * 0.5).floor(), size)


## Which of the two pictures, wings up or wings out, insect `k` shows at an age.
static func insect_frame(k: int, age: float) -> int:
	return int(age * 18.0 + float(k)) % 2


## True while insect `k` flies to the left in its round, and so is turned that way (the picture has
## its head to the right).
static func insect_faces_left(k: int, age: float) -> bool:
	return sin(_round(k, age)) > 0.0


## The shape of a picture: the hull round its pixels, from the box's top left corner.
static func frame_shape(frame: int, left: bool) -> ConvexPolygonShape2D:
	if _hulls.is_empty():
		var image := ART.get_image()
		var size := Vector2i(image.get_width() / 2, image.get_height())
		for f in 2:
			var area: Array[Rect2i] = [Rect2i(Vector2i(f * size.x, 0), size)]
			for mirrored: bool in [false, true]:
				_hulls.append(Drawn.hull(image, area, mirrored))
	return _hulls[frame * 2 + int(left)]


## Insect `k`'s round: the angle it has flown to.
static func _round(k: int, age: float) -> float:
	var phase := float(k) * 2.399  # spread round, no two alike
	return age * (2.2 + 0.3 * float(k % 4)) + phase


## Adds to each body what the insects touching it now take in `delta` seconds. The caster is passed
## over for a moment after the cast, as it is not followed.
func _touch(delta: float) -> void:
	var shapes: Array[Shape2D] = []
	var places: Array[Transform2D] = []
	for k in insects:
		shapes.append(frame_shape(insect_frame(k, _age), insect_faces_left(k, _age)))
		places.append(_place(k))
	var reach := _reach()
	for body: Node2D in SpellTargets.all(get_tree()):
		if not SpellTargets.affects(body) or (body == caster and _age < IGNORES_CASTER):
			continue
		var hitbox := Touching.of(body)
		if not hitbox.bounds.intersects(reach, true):
			continue
		var touching := 0
		for k in insects:
			if hitbox.meets(shapes[k], places[k]):
				touching += 1
		if touching > 0:
			var id := body.get_instance_id()
			_stung[id] = float(_stung.get(id, 0.0)) + STING * touching * delta


## Deals what the stings since the last blow add up to, in whole points (see WholeHits).
func _sting() -> void:
	for id: int in _stung:
		var body := instance_from_id(id) as Node2D
		if body == null or not SpellTargets.affects(body):
			continue
		var whole := WholeHits.take(owed, body, _stung[id])
		if whole > 0:
			# (stings are many and small, and every one counts: no moment of safety after one)
			SpellTargets.hurt(body, whole, _school(), false, false, self, false)
	_stung.clear()
	Sfx.cue("Insect Plague", "hurt", global_position, -22.0)


## True when a stone wall (or any wall that was raised) stands at the point: the swarm does not fly
## through it.
func _walled(point: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = 1
	for hit in get_world_2d().direct_space_state.intersect_point(query, 4):
		var body: Object = hit["collider"]
		if (body is Node
				and (body.is_in_group("walls")
				or (body.get_parent() != null and body.get_parent().is_in_group("walls")))):
			return true
	return false


## True when something has hit the swarm: a shot, a flame, a cloud of smoke or water, a gust of
## wind, or a Barrier. It is hit where its insects are: whatever meets one of them.
func _struck() -> bool:
	var swarm := _shapes()
	return _struck_in_the_air(swarm) or _struck_in_the_wet_or_wind(swarm)


## Every insect's shape where it is drawn now.
func _shapes() -> Pieces:
	var out := Pieces.new()
	for k in insects:
		out.add(frame_shape(insect_frame(k, _age), insect_faces_left(k, _age)), _place(k))
	return out


## Where the shape of insect `k` lies now.
func _place(k: int) -> Transform2D:
	return Transform2D(0.0, global_position + insect_box(k, _age).position)


## Shots, flames and the clouds that hang in the air.
func _struck_in_the_air(swarm: Pieces) -> bool:
	for shot: Node2D in get_tree().get_nodes_in_group("shots"):
		if swarm.meets_any(Touching.of(shot)):
			return true
	for fire: Node2D in get_tree().get_nodes_in_group("fires"):
		if _meets_fire(swarm, fire):
			return true
	for cloud: Node2D in get_tree().get_nodes_in_group("clouds"):
		if cloud == self:
			continue
		var box := Elements.box_of(cloud)
		# (what says only how wide it is lets fall what is in it, so it is met over a height)
		if not cloud.has_method("extent"):
			box = box.grow_individual(0.0, WEATHER_REACH, 0.0, WEATHER_REACH)
		if swarm.meets_box(box):
			return true  # smoke, snow, hail: anything that hangs in the air
	return false


## Whether an insect is in a fire: in its flames as they are drawn, or, for one that gives no
## shape of them (a pool of lava), in the rounds it says its flames are.
func _meets_fire(swarm: Pieces, fire: Node2D) -> bool:
	if fire.has_method("flame_shape"):
		return swarm.meets_any(fire.flame_shape())
	if not fire.has_method("fire_profile"):
		return false
	for flame: Dictionary in fire.fire_profile():
		if swarm.meets_circle(flame["at"], maxf(float(flame["size"]), 0.5)):
			return true
	return false


## Water, a Barrier, moving air and a thrown flame.
func _struck_in_the_wet_or_wind(swarm: Pieces) -> bool:
	var stung := SpellTargets.all(get_tree()).filter(
		func(body: Node2D) -> bool: return swarm.meets_any(Touching.of(body)))
	for pool: Pond in get_tree().get_nodes_in_group("ponds"):
		if pool.lava:
			continue
		if PondQueries.washes(pool, swarm):
			return true  # a swarm that meets water is driven off
		for body: Node2D in stung:
			if pool.holds(body):
				return true  # and so is one on someone who has jumped in
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if (WizardStatus.has_shield(wizard)
				and swarm.meets_circle(SpellTargets.center_of(wizard),
					BarrierBubble.radius_round(FormBody.of(wizard)))):
			return true  # a Barrier turns it away
	# moving air, whatever made it
	for wind: Node2D in get_tree().get_nodes_in_group("winds"):
		if swarm.meets_any(Touching.of(wind)):
			return true
	return false


## The swarm scatters and is gone.
func disperse() -> void:
	if _thinning < 0.0:
		_thinning = SCATTER


## Where an insect of a swarm that holds together can be: the box they all fly in, and half a
## picture round it.
func _reach() -> Rect2:
	var out := Vector2.ONE * RADIUS + Vector2(ART.get_width() / 2, ART.get_height()) * 0.5
	return Rect2(global_position - out, out * 2.0)


func danger_at(point: Vector2) -> bool:
	return _thinning < 0.0 and SupposedWizard.would_touch_box(_reach(), point)


func _draw() -> void:
	var frame_width := ART.get_width() / 2
	for k in insects:
		var box := insect_box(k, _age)
		if insect_faces_left(k, _age):
			box.size.x = -box.size.x  # (the same place, the picture mirrored)
		draw_texture_rect_region(ART, box,
			Rect2(insect_frame(k, _age) * frame_width, 0, frame_width, ART.get_height()))


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_idle", "_thinning"])
