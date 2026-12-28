class_name TideSurf
extends Node2D

## Tide Surf: a wave rises under the caster and carries them along the ground the way the crest
## leans, for a few seconds. They can jump
## off it, but cannot stop or turn back. Whoever stands in the front of it is shoved aside, and it
## washes out flares and burning ground.
## It does no damage. Its origin is the caster's feet.
## The water is real (see LiquidGrid): the wave takes up what water lies at the caster's feet, or,
## where there is none, brings some up from below,
## and spills it where the ride ends.

const WATER := 2.0           # how much liquid the wave carries (a cell holds 1)
const LENGTH := 150.0        # how far the wave reaches behind its crest
const FOAM := Color(0.92, 0.98, 1.0, 0.9)

## The wave is the pond's own water, heaped up and moving: a low surge drawn with the pond's colors,
## its dithered shading (pixel_liquid.gdshader) and its bright edge on top,
## so it matches the ponds, the Geyser and the Water Jet. It is long and low behind the rider and
## rolls over at the front, where foam breaks off it and spray is thrown up.
## The surface ripples as it goes. It rises out of the ground as the ride begins and sinks back when
## it ends.
const BACK := -140.0     # where the surge begins, behind the rider
const CREST := 14.0      # where it is highest, just ahead of the rider
const SPRAY_AT := 40.0   # how far ahead of the rider the spray is thrown from
const ROLL := 22.0       # how far the front rolls over and down ahead of the crest
const RIDE := 24.0       # how high the water lifts the rider's feet, at its fullest
const AHEAD := 44.0       # how far past its front the wave reads the ground: it feels a hill coming
const SKIN_LENGTH := 150.0  # how long the stretch of water's top is that the rider can stand on
# how deep the colors of a pond go from its surface to its darkest (the waiting room's pond; the
# colors only matter near the top)
const POND_DEPTH := 112.0
# the color of the pond's water this far under its surface, which is the color of the whole top of
# it (its first few rows are a band of their own), found by comparing the two
const SKIN_DEPTH := 14.0
const GROUND_STEP := 8.0  # the distance between the points where the ground is read
const MOST_RISE := 60.0  # the most the ground is read as standing over or under the rider's feet
const STEP := 4.0        # the distance between the points of its outline


# the spell's level when cast (SpellCast.add sets it)
var level := 1
# how far the wave reaches behind its crest: LENGTH, grown with the level in _ready
var wave_length := LENGTH
var ridden: Dictionary = {}
var shoved: Dictionary = {}
var seconds := 0.0
var shove_gap := 0.0  # seconds before it shoves the same one again
var caster: Wizard  # set by the arena before it enters the tree
var ground: Terrain      # the ground the water will run over when the ride ends
var direction := 1.0
# the water in the wave, on its way to where the ride ends: below none until it has taken it up
var carried := -1.0
var _over := false  # the ride has ended and the wave is only sinking away
var _age := 0.0
var _foam_layer: Node2D
var _foam_front := PackedVector2Array()   # what the foam is drawn along, worked out with the body
var _foam_surface := PackedVector2Array()
var _foam_top := 0.0
var _foam_grow := 0.0
# the top of the water under the rider: they ride across a pond on it and do not sink into it
var _skin: StaticBody2D
var _skin_shape: CollisionShape2D
var _spent := 0.0   # how much of its life the wave has lost to climbing
# the height of the ground under the wave at points along it (from its tail to its front), relative
# to the rider's feet
var _floor := PackedFloat32Array()
var _shoved := {}  # who it has shoved lately -> seconds until it can again
var _water: Drawn  # see `_drawn_water`
var _water_of: Array = []
var _spray: CPUParticles2D
var _sound: AudioStreamPlayer2D  # the sea, heard for as long as the ride lasts


## The body of the platform on its crest.
func skin_rid() -> RID:
	return _skin.get_rid()


func _ready() -> void:
	wave_length = Spell.grown_for("Tide Surf", "length", LENGTH, level)
	ridden = Motion.of_level("Tide Surf", "drive", level)
	shoved = Motion.of_level("Tide Surf", "throw", level)
	seconds = ridden["for"]
	shove_gap = shoved["every"]
	_ready_look()
	_skin = StaticBody2D.new()
	_skin.top_level = true
	_skin.collision_layer = 16  # a one-way platform, as a lily pad is
	_skin.collision_mask = 0
	_skin_shape = CollisionShape2D.new()
	var plank := RectangleShape2D.new()
	plank.size = Vector2(SKIN_LENGTH, 8.0)
	_skin_shape.shape = plank
	_skin_shape.position = Vector2(0.0, 4.0)
	_skin_shape.one_way_collision = true
	_skin_shape.one_way_collision_margin = 8.0
	_skin_shape.disabled = true
	_skin.add_child(_skin_shape)
	add_child(_skin)
	add_to_group("lasting")
	add_to_group("waters")
	# (a rider has one wave: the one before gives way, or its end would end this ride)
	for other: TideSurf in get_tree().get_nodes_in_group("tide_surfs"):
		if other.caster == caster:
			other.give_way()
	add_to_group("tide_surfs")
	z_index = 6
	WizardStatus.start_surf(caster, direction, seconds)
	_spray = CPUParticles2D.new()
	_spray.amount = 40
	_spray.lifetime = 0.5
	_spray.direction = Vector2(direction * 0.5, -1.0)
	_spray.spread = 40.0
	_spray.initial_velocity_min = 80.0
	_spray.initial_velocity_max = 220.0
	_spray.gravity = Vector2(0, 600)
	_spray.texture = Fx.pixel_drop()
	_spray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spray.scale_amount_min = 0.8
	_spray.scale_amount_max = 1.4
	_spray.color_ramp = Fx.fade_ramp(Color(0.85, 0.96, 1.0, 0.95))
	_spray.local_coords = false
	_spray.position = Vector2(direction * SPRAY_AT, -16.0)
	add_child(_spray)
	_spray.emitting = true
	global_position = caster.global_position
	if carried < 0.0:  # (one made for a latecomer has what it was told, and takes no more)
		carried = _take_up()
	_start_sound()


## Whether the wave as it is drawn is at a point (Elements asks it of oil lying on the ground).
func wets(point: Vector2) -> bool:
	return _drawn_water().has_point(Transform2D(0.0, global_position), point)


## Whether the wave as it is drawn, its long back and all, meets a flame.
func washes(flame: Touching) -> bool:
	var length := maxf(-BACK, CREST + ROLL)
	if (flame.bounds.end.x < global_position.x - length
			or flame.bounds.position.x > global_position.x + length):
		return false
	return _drawn_water().meets(flame, Transform2D(0.0, global_position))


## All of the wave as it is drawn now. It is asked about every body and every flame near it, so it
## is made once for a tick of its life.
func _drawn_water() -> Drawn:
	var now := [Engine.get_physics_frames(), _age, global_position]
	if now != _water_of:
		_water_of = now
		_water = _shape_from(BACK)
	return _water


func _physics_process(delta: float) -> void:
	_age += delta
	if (not is_instance_valid(caster) or caster.dead or caster.fainted or _age >= seconds
			or caster.surf_time <= 0.0):
		_end(_spent > 0.8 and _age >= seconds)
		return
	global_position = caster.global_position
	_read_ground()
	_hold_on_water()
	# how steeply the ground rises ahead (negative going down)
	# (how far ahead it reads, the steepness that breaks it, and what a climb takes from it are in the
	# drive's data: whoever plans a ride goes by the same, see PlanRide)
	var reads := float(ridden["reads"])
	var climb := (_ground_at(0.0) - _ground_at(reads)) / reads
	if climb >= float(ridden["steep"]) or _meets_a_wall():
		_end(true)  # a wall or a cliff: the wave breaks against it at once
		return
	if climb > float(ridden["gentle"]):
		# water running up a hill gives out sooner, the steeper it is
		var lost := delta * climb * float(ridden["drain"])
		_age += lost
		_spent += lost
	queue_redraw()
	for body in _shoved.keys():
		_shoved[body] -= delta
		if _shoved[body] <= 0.0 or not is_instance_valid(body):
			_shoved.erase(body)
	for body in _met_by_the_front():
		_shoved[body] = shove_gap
		var impulse := Motion.thrown(shoved, Vector2(direction, 0.0)) + Vector2(0.0, -float(shoved["up"]))
		if body is Mob:
			body.knock_back(impulse)
		else:
			body.push(impulse)
		Fx.burst(get_parent(), SpellTargets.center_of(body), FOAM, 8, 140.0, 0.4, true)


## How full the wave is now: it rises out of the ground as the ride begins and sinks back as it
## ends.
func _grow() -> float:
	var rise := clampf(_age / 0.35, 0.0, 1.0)
	var fade := clampf((seconds - _age) / 0.5, 0.0, 1.0)
	return rise * rise * (3.0 - 2.0 * rise) * fade


## The top of the water as it lies now, `x` running forward from the rider: its long back up to the
## crest, ripples and all, then the front that rolls over and down, a little past straight down at
## its foot. The picture is drawn along this, and the water is what is under it.
func _top_of_water() -> Array[PackedVector2Array]:
	var grow := _grow()
	var tide := _age * 6.0
	var top := RIDE * grow * (1.0 + 0.06 * sin(tide))
	var surface := PackedVector2Array()
	var x := BACK
	while x < CREST:
		var along := (x - BACK) / (CREST - BACK)
		var swell := top * pow(along, 1.4)
		var ripple := (sin(x * 0.13 - tide * 1.6) * 1.2 + sin(x * 0.05 - tide) * 1.0) * along * grow
		surface.append(Vector2(x, _ground_at(x) - maxf(swell + ripple, 0.0)))
		x += STEP
	var front := PackedVector2Array()
	for k in 9:
		var t := float(k) / 8.0
		var at_x := CREST + sin(t * PI * 0.5) * ROLL
		front.append(Vector2(at_x, _ground_at(at_x) - top * cos(t * PI * 0.5) - sin(t * PI) * 1.5 * grow))
	return [surface, front]


## The water from `back` (forward of the rider) to the foot of its front, as it is drawn: from its
## top down to the ground it lies on. Nothing while it is too low to be seen.
func _shape_from(back: float) -> Drawn:
	var pieces: Array[PackedVector2Array] = []
	if _grow() > 0.01:
		var parts := _top_of_water()
		var line := parts[0] + parts[1]
		var turn := Transform2D.FLIP_X if direction < 0.0 else Transform2D.IDENTITY
		for k in line.size() - 1:
			var from := line[k]
			var to := line[k + 1]
			if from.x < back or to.x - from.x < 0.01:
				continue
			pieces.append(turn * PackedVector2Array([from, to,
				Vector2(to.x, maxf(_ground_at(to.x), to.y) + 2.0),
				Vector2(from.x, maxf(_ground_at(from.x), from.y) + 2.0)]))
	return Drawn.new(pieces)


## Who is not yet shoved and has the front of the water on them. (The water's shape is only worked
## out when somebody is level with it.)
func _met_by_the_front() -> Array[Node2D]:
	var near: Dictionary = {}  # body -> its hitbox
	for body: Node2D in SpellTargets.all(get_tree()):
		if body == caster or _shoved.has(body):
			continue
		var hitbox := Touching.of(body)
		if (hitbox.bounds.end.x >= global_position.x - CREST - ROLL
				and hitbox.bounds.position.x <= global_position.x + CREST + ROLL):
			near[body] = hitbox
	var out: Array[Node2D] = []
	if near.is_empty():
		return out
	var front := _shape_from(0.0)
	var foot := Transform2D(0.0, global_position)
	for body: Node2D in near:
		if front.meets(near[body], foot):
			out.append(body)
	return out


## Whether the front of the wave has come to a wall. The ground under the wave is read only so far
## up and down, so a wall is looked for by itself. Not while the rider is off the ground: they may
## be jumping over it.
func _meets_a_wall() -> bool:
	return WizardNet.stands(caster) and OpenGround.wall_ahead(get_world_2d(), global_position,
		direction, CREST + ROLL, caster.floor_max_angle)


## Over a pond the rider is carried on the top of the water: a thin floor is laid at the surface
## under them while there is water just ahead and about level with their feet,
## and goes where there is none. Without it they would ride the slope of the bed down into the
## water, and the wave would go with them.
func _hold_on_water() -> void:
	var ahead := global_position.x + direction * SKIN_LENGTH * 0.25
	var surface_y := PondQueries.surface_below(get_tree(), ahead, global_position.y - 40.0, 90.0)
	if surface_y == INF:
		_skin_shape.set_deferred("disabled", true)
		return
	_skin.global_position = Vector2(ahead, surface_y)
	_skin_shape.set_deferred("disabled", false)


## Reads the ground under the whole length of the wave, a point every `GROUND_STEP` pixels from its
## tail to its front, so the water lies on a hill, in a dip or at
## a step as it is and does not hang over it or sink into it.
func _read_ground() -> void:
	var space := get_world_2d().direct_space_state
	var count := int((CREST + ROLL + AHEAD - BACK) / GROUND_STEP) + 2
	_floor.resize(count)
	for k in count:
		var along := (BACK + float(k) * GROUND_STEP) * direction
		var from := global_position + Vector2(along, -70.0)
		var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 190.0))
		query.collision_mask = 1  # the ground
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			_floor[k] = NAN  # inside rock, or over a drop: filled in from its neighbors below
			continue
		if OpenGround.built_over(get_world_2d(), hit["position"]):
			_floor[k] = -MOST_RISE  # a wall too tall for the ray to start over: the wave meets it
			continue
		var bed: float = hit["position"].y
		_floor[k] = clampf(minf(bed, _water_top(Vector2(from.x, bed), from.y)) - global_position.y + 4.0,
			-MOST_RISE, MOST_RISE)
	# the point under the rider: a gap takes the value of the nearest point toward it
	var here := clampi(int(-BACK / GROUND_STEP), 0, count - 1)
	if is_nan(_floor[here]):
		_floor[here] = 4.0
	for k in range(here + 1, count):
		if is_nan(_floor[k]):
			_floor[k] = _floor[k - 1]
	for k in range(here - 1, -1, -1):
		if is_nan(_floor[k]):
			_floor[k] = _floor[k + 1]


## Where the water stands over a bed of ground at this x: the wave is water too, so it skids across
## the top of a pond and does not dip into it. Gives the height of the surface,
## or the bed itself where there is no water over it.
func _water_top(bed: Vector2, from_y: float) -> float:
	var top := bed.y
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.lava or not pond.region().has_point(Vector2(bed.x, bed.y - 2.0)):
			continue
		var surface_y := PondQueries.level_at(pond, bed.x)
		if surface_y < top and surface_y > from_y:
			top = surface_y
	return top


## The height of the ground at a point along the wave (`x` from the rider, toward the front),
## between the points that were read.
func _ground_at(x: float) -> float:
	if _floor.size() < 2:
		return 4.0
	var spot := clampf((x - BACK) / GROUND_STEP, 0.0, float(_floor.size() - 1))
	var low := int(spot)
	var high := mini(low + 1, _floor.size() - 1)
	return lerpf(_floor[low], _floor[high], spot - float(low))


## The wave takes up the water at the caster's feet, and makes up what is missing from below.
func _take_up() -> float:
	var area := Rect2(global_position + Vector2(-wave_length * 0.5, -40.0), Vector2(wave_length, 60.0))
	var got := 0.0
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if not pond.lava and pond.grid != null and pond.region().intersects(area):
			got += PondQueries.draw_off(pond, area, WATER - got)
	return maxf(got, WATER)


## The recording swells and then holds the sea at its fullest for longer than a ride lasts, and is
## faded out when the ride ends.
func _start_sound() -> void:
	if Sfx.muted:
		return
	_sound = AudioStreamPlayer2D.new()
	_sound.stream = load(Sfx.path_of("Tide Surf", "sea"))
	_sound.bus = Sfx.BUS
	_sound.volume_db = Sfx.level_of(Sfx.sound_of("Tide Surf", "sea"))
	_sound.max_distance = Sfx.MAX_DISTANCE
	_sound.attenuation = 0.6
	add_child(_sound)
	_sound.play()


## A new wave has taken up this one's rider: it sinks away where it is and leaves their ride alone.
func give_way() -> void:
	caster = null
	_end()


func _end(crashed := false) -> void:
	_over = true
	remove_from_group("tide_surfs")
	if is_instance_valid(caster):
		WizardMotion.ride_lift(caster, 0.0)
		if crashed:  # the wave breaks over the slope: a heap of foam, and the rider is thrown back off it
			var front_at := global_position + Vector2(direction * (CREST + ROLL), -RIDE * 0.5)
			Fx.burst(get_parent(), front_at, FOAM, 22, 220.0, 0.6, true)
			Fx.burst(get_parent(), global_position + Vector2(0.0, -RIDE), FOAM, 10, 140.0, 0.5, true)
			if not caster.dead:
				caster.push(Vector2(-direction * 140.0, -220.0))
	if _sound != null:
		var quiet := create_tween()
		quiet.tween_property(_sound, "volume_db", -40.0, 0.4)
	if carried > 0.0 and ground != null:
		PondQueries.spill(get_parent(), ground, global_position + Vector2(0.0, -6.0), carried)
		carried = 0.0
	if is_instance_valid(caster):
		caster.surf_time = 0.0
	_spray.emitting = false
	set_physics_process(false)
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, 0.4)
	fade.tween_callback(queue_free)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_spent", "carried", "_over"])


func show_standing(_said: Dictionary) -> void:
	if is_instance_valid(caster):  # (the ride was begun afresh when it was made: see _ready)
		caster.surf_time = 0.0 if _over else maxf(seconds - _age, 0.0)
	if _over:
		queue_free()


## A wave taken away in the middle of a ride (a cast the server says is over: see CastNode) sets its
## rider down too.
func _exit_tree() -> void:
	if is_physics_processing() and is_instance_valid(caster):
		WizardMotion.ride_lift(caster, 0.0)


func _ready_look() -> void:
	var made := ShaderMaterial.new()
	made.shader = preload("res://scripts/terrain/pixel_liquid.gdshader")
	made.set_shader_parameter("levels", 14.0)  # as a pond has it,
	# and its veil
	made.set_shader_parameter("tint", Vector3(Pond.WATER_TINT.r, Pond.WATER_TINT.g, Pond.WATER_TINT.b))
	material = made
	# the foam and the drops are white, not the color of water: their own layer, without the water's
	# tint
	_foam_layer = Node2D.new()
	_foam_layer.use_parent_material = false
	_foam_layer.draw.connect(_draw_foam)
	add_child(_foam_layer)


func _draw() -> void:
	var grow := _grow()
	if is_instance_valid(caster):
		# the rider stands on top of the water, not in it
		WizardMotion.ride_lift(caster, RIDE * 0.8 * grow + clampf(4.0 - _ground_at(0.0), 0.0, 60.0))
	if grow <= 0.01:
		return
	var parts := _top_of_water()
	var surface := parts[0]
	var front := parts[1]
	var top := RIDE * grow * (1.0 + 0.06 * sin(_age * 6.0))
	var outline := PackedVector2Array(surface)
	outline.append_array(front)
	var body := PackedVector2Array(outline)
	# the foot of the body follows the ground back to the tail
	var foot_at := int((CREST + ROLL - BACK) / GROUND_STEP)
	while foot_at >= 0:
		var foot := BACK + float(foot_at) * GROUND_STEP
		body.append(Vector2(minf(foot, CREST + ROLL), _ground_at(foot) + 2.0))
		foot_at -= 1
	# The colors are the pond's own, worked out as the pond works them out: the color of its surface
	# (the wave stands above the level it rides on), painted as it is before
	# the veil, banded by the same shader and then tinted as the veil tints it. So over a pond it is
	# the very color of the pond, and it looks to be part of it.
	var tint := Pond.WATER_TINT
	var colors := PackedColorArray()
	for point in body:
		# the wave stands above the level of the water or the ground it is on: it is the color of the
		# pond's surface
		var below := clampf(point.y - _ground_at(point.x) + SKIN_DEPTH, 0.0, 400.0)
		var shade := Pond.WATER_TOP.lerp(Pond.WATER_BOTTOM, clampf(below / POND_DEPTH, 0.0, 1.0))
		colors.append(Color(minf(shade.r / tint.r, 1.0), minf(shade.g / tint.g, 1.0),
			minf(shade.b / tint.b, 1.0), clampf((point.x - BACK) / 30.0, 0.0, 1.0) * grow))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(direction, 1.0))
	# (a wave still too small to have a shape folds over itself: there is nothing to fill yet)
	if not Geometry2D.triangulate_polygon(body).is_empty():
		draw_polygon(body, colors)
	var rim := Pond.WATER_RIM
	draw_polyline(outline,
		Color(minf(rim.r / tint.r, 1.0), minf(rim.g / tint.g, 1.0), minf(rim.b / tint.b, 1.0), grow), 2.0)
	draw_set_transform(Vector2.ZERO)
	_foam_surface = surface
	_foam_front = front
	_foam_top = top
	_foam_grow = grow
	_foam_layer.queue_redraw()


## The foam that breaks off the roll at the front and clots along the crest, different every moment,
## and the drops thrown off the front.
func _draw_foam() -> void:
	if _foam_front.is_empty() or _foam_surface.is_empty():
		return
	var grow := _foam_grow
	_foam_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2(direction, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_age * 12.0) * 7919 + 11
	for k in 16:
		var at := (
			_foam_front[rng.randi_range(0, _foam_front.size() - 1)] if k < 9
			else _foam_surface[maxi(_foam_surface.size() - 1 - rng.randi_range(0, 8), 0)]
		)
		var size := 2.0 if rng.randf() < 0.7 else 3.0
		var spot := (at + Vector2(rng.randf_range(-2.0, 3.0), rng.randf_range(-3.0, 1.0))).round()
		_foam_layer.draw_rect(Rect2(spot, Vector2(size, size)), Color(0.93, 0.98, 1.0, 0.95 * grow))
	for k in 6:
		var life := fposmod(_age * 1.7 + float(k) * 0.167, 1.0)
		var drop := Vector2(CREST + ROLL * 0.7 + 8.0 * life * (1.0 + 0.25 * float(k % 3)),
			_ground_at(CREST) - _foam_top - 4.0 - 14.0 * life + 60.0 * life * life)
		_foam_layer.draw_rect(Rect2(drop.round(), Vector2(2.0, 2.0)),
			Color(0.93, 0.98, 1.0, (1.0 - life) * grow))
	_foam_layer.draw_set_transform(Vector2.ZERO)
