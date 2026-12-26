class_name InsectPlague
extends SpellEffect

## Insect Plague: a swarm of stinging insects, built as one cloud that ticks and drawn as many
## insects. It goes after the nearest wizard within reach,
## the caster too once it has been out a few seconds, and stings whoever is in it. One hit on it, a
## flame, water, smoke or wind, and the whole swarm
## disperses, and so does a swarm that meets a Barrier. It cannot make out anyone who has faded from
## sight (Sneak) or who stands behind a bank of smoke, and a
## stone wall stops it in its path. It gives up when it has had no one to follow for a while, and
## lasts no longer than a fixed time in all.

const RADIUS := 26.0            # the size of the cloud at level 1
const SIGHT := 520.0            # how far off it notices a wizard
# seconds after the cast in which it takes no notice of the one who cast it
const IGNORES_CASTER := 4.0
const SPEED_SHARE := 0.85       # how fast it flies, as a share of a wizard's running speed
const TICK := 0.66              # seconds between stings
const STING := 2
const IDLE_LIMIT := 6.0         # seconds with no one to follow before it gives up
const HARD_LIMIT := 20.0        # the longest it lasts
const INSECTS := 16
# how far over and under its cloud falling weather (snow, hail) is taken to reach
const WEATHER_REACH := 200.0
const ART := preload("res://art/fx/insect.png")
const SCATTER := 0.6              # seconds it takes to scatter

var radius := RADIUS    # the size of the cloud, grown with the level in _begin
var insects := INSECTS  # as thick in a wider cloud, so there are more of them
var _idle := 0.0
# counts down from SCATTER once the swarm scatters: a clock, so a latecomer is told how far it is
var _thinning := -1.0
var _target: Wizard


func _begin(origin: Vector2, _aim_angle: float) -> void:
	radius = grown("size", RADIUS)
	insects = roundi(INSECTS * pow(radius / RADIUS, 2.0))
	add_to_group("danger")
	_life = HARD_LIMIT
	var shape := CircleShape2D.new()
	shape.radius = radius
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


## Stings whoever is in the cloud. The caster is passed over for a moment after the cast, as it is
## not followed.
func _sting() -> void:
	for body in get_overlapping_bodies():
		if not SpellTargets.affects(body) or (body == caster and _age < IGNORES_CASTER):
			continue
		# (stings are many and small, and every one counts: no moment of safety after one)
		SpellTargets.hurt(body, STING, _school(), false, false, self, false)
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
## wind, or a Barrier.
func _struck() -> bool:
	return _struck_in_the_air() or _struck_in_the_wet_or_wind()


## Shots, flames and the clouds that hang in the air.
func _struck_in_the_air() -> bool:
	for shot: Node2D in get_tree().get_nodes_in_group("shots"):
		if shot.global_position.distance_to(global_position) < radius + 12.0:
			return true
	for fire: Dictionary in FireQueries.fire_points(get_tree()):
		if ((fire["at"] as Vector2).distance_to(global_position) < radius + 14.0
			+ maxf(float(fire["size"]), 0.0)):
			return true
	for cloud: Node2D in get_tree().get_nodes_in_group("clouds"):
		if cloud == self:
			continue
		var box := Elements.box_of(cloud)
		# (what says only how wide it is lets fall what is in it, so it is met over a height)
		var tall := radius if cloud.has_method("extent") else WEATHER_REACH
		if box.grow_individual(radius, tall, radius, tall).has_point(global_position):
			return true  # smoke, snow, hail: anything that hangs in the air
	return false


## Water, a Barrier, moving air and a thrown flame.
func _struck_in_the_wet_or_wind() -> bool:
	for pool: Pond in get_tree().get_nodes_in_group("ponds"):
		if pool.lava:
			continue
		if pool.wet_at(global_position):
			return true  # a swarm that meets water is driven off
		for body in get_overlapping_bodies():
			if SpellTargets.affects(body) and pool.holds(body):
				return true  # and so is one on someone who has jumped in
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if (WizardStatus.has_shield(wizard)
			and SpellTargets.center_of(wizard).distance_to(global_position) < BarrierBubble.RADIUS + radius):
			return true  # a Barrier turns it away
	for area in get_overlapping_areas():
		if area.is_in_group("winds") or (area.is_in_group("fires") and area.is_in_group("shots")):
			return true  # moving air, and a thrown flame, whatever made them
	return false


## The swarm scatters and is gone.
func disperse() -> void:
	if _thinning < 0.0:
		_thinning = SCATTER


func danger_at(point: Vector2) -> bool:
	return _thinning < 0.0 and point.distance_to(global_position) < radius + 10.0


func _draw() -> void:
	var frame_width := ART.get_width() / 2
	for k in insects:
		var phase := float(k) * 2.399  # spread round, no two alike
		var round_it := _age * (2.2 + 0.3 * float(k % 4)) + phase
		var at := Vector2(cos(round_it),
			sin(round_it * 1.3)) * radius * (0.35 + 0.65 * fmod(float(k) * 0.37, 1.0))
		if _thinning >= 0.0:
			at *= 1.0 + 3.0 * clampf((1.0 - modulate.a), 0.0, 1.0)
		var frame := int(_age * 18.0 + float(k)) % 2
		draw_texture_rect_region(ART,
			Rect2(at.floor() - Vector2(frame_width, ART.get_height()) ,
			Vector2(frame_width * 2.0, ART.get_height() * 2.0)),
			Rect2(frame * frame_width, 0, frame_width, ART.get_height()))


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_idle", "_thinning"])
