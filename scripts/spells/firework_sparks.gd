class_name FireworkSparks
extends Node2D

## The shower a firework bursts into: many small sparks raining over a wide patch for a moment,
## each a small hit of heat that sets alight, the caster included, and a flash of light over the
## dark. One node holds them all.

const POUR := 0.9          # seconds sparks keep leaving the burst
const SPARK_LIFE := 1.1    # seconds each lives
const RATE := 90.0         # sparks a second while it pours
const FALL := 260.0
const MOST_FALL := 170.0
const SIDE := 150.0        # the most sideways speed of a spark
const UP := 130.0          # the most upward speed a spark leaves the burst with
const DRAG := 0.8          # the share of its sideways speed a spark loses each second
const HARM := 3
const EVERY := 0.25        # the least time between two sparks burning the same body
const HOT := 4.5  # the radius of a spark's hot head, half its picture's height: its hitbox
const COOLED := [HOT, HOT, 3.5, 2.5]  # and as it cools: half the height of each of its pictures
const LIGHT := 300.0
const GLOW := 3.0       # how bright the burst is at first: a flash that shows the ground under it
const ART := preload("res://art/fx/firework_spark.png")
const ART_FRAMES := 4   # one spark cooling: white hot to dark red
const SPARK := Vector2(18, 9)
const HEAD := 13.0      # where the head of a spark is in its picture, from the left
const EMBERS := 90      # flecks that only look: the harm is the sparks'
const FLASH := 0.45

var caster: Wizard
var spread := 1.0
var dice: RandomNumberGenerator
var light_radius := 0.0
var _age := 0.0
var _emit := 0.0
var _sparks: Array = []   # {pos, vel, age, cool}
var _burnt_at := {}       # body -> the age a spark may burn it again
var _rain := RectangleShape2D.new()  # everywhere a spark can get to (see danger_at)
var _light: PointLight2D


func _ready() -> void:
	if dice == null:
		dice = Dice.at(self).branch()
	for group in ["fires", "danger", "lights", "lasting"]:
		add_to_group(group)
	z_index = 5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# a spark is its own light: the burst's flash lights the ground, not the sparks, or they wash out
	var own := CanvasItemMaterial.new()
	own.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = own
	light_radius = LIGHT
	if get_tree().get_first_node_in_group("darkness") != null:
		_light = PointLight2D.new()
		Fx.lamp(_light)
		_light.texture_scale = LIGHT * 2.0 / Fx.TEX_SIZE
		_light.color = Color(1.0, 0.75, 0.45)
		add_child(_light)
	_bloom()
	Sfx.cue("Fireworks", "burst", global_position)


## The burst itself: the blazing star the stroke drew, a flash of heat round it, embers flung out,
## and a shake of the screen for whoever is near.
func _bloom() -> void:
	var star := PixelFx.play(get_parent(), global_position, "firework_burst", 17.0)
	star.material = material
	var flash := Sprite2D.new()
	flash.texture = Fx.glow("light_01")
	flash.material = Fx.additive()
	flash.scale = Vector2.ONE * 320.0 / Fx.TEX_SIZE
	flash.modulate = Color(1.0, 0.62, 0.28, 0.85)
	add_child(flash)
	flash.create_tween().tween_property(flash, "modulate:a", 0.0, FLASH)
	var embers := CPUParticles2D.new()
	embers.material = material
	embers.amount = EMBERS
	embers.lifetime = 1.5
	embers.one_shot = true
	embers.explosiveness = 0.9
	embers.spread = 180.0
	embers.initial_velocity_min = 40.0
	embers.initial_velocity_max = 210.0
	embers.damping_min = 90.0
	embers.damping_max = 130.0
	embers.gravity = Vector2(0.0, 130.0)
	embers.scale_amount_min = 2.0
	embers.scale_amount_max = 2.0
	var cooling := Gradient.new()
	cooling.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.8, 1.0])
	cooling.colors = PackedColorArray([Color("#fff4cc"), Color("#ffd060"), Color("#fa922c"),
		Color("#b42e1c"), Color(0.44, 0.09, 0.13, 0.0)])
	embers.color_ramp = cooling
	add_child(embers)
	embers.emitting = true
	GameCamera.shake_near(get_tree(), global_position, 0.05, 500.0)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age < POUR:
		_emit += delta * RATE
		for k in int(_emit):
			_sparks.append({
				"pos": global_position,
				"vel": Vector2(dice.randf_range(-SIDE, SIDE) * spread, dice.randf_range(-UP, 30.0)),
				"age": 0.0,
				"cool": dice.randi() % 2,
			})
		_emit -= int(_emit)
	_fly(delta)
	_touch()
	if _light != null:
		_light.energy = GLOW * clampf(1.0 - _age / (POUR + SPARK_LIFE), 0.0, 1.0)
	light_radius = LIGHT if _age < POUR + SPARK_LIFE * 0.6 else 0.0
	if _age >= POUR and _sparks.is_empty():
		queue_free()
	queue_redraw()


func _fly(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	for spark in _sparks:
		spark["age"] += delta
		var vel: Vector2 = spark["vel"]
		vel.y = minf(vel.y + FALL * delta, MOST_FALL)
		vel.x *= 1.0 - DRAG * delta
		spark["vel"] = vel
		var next: Vector2 = spark["pos"] + vel * delta
		var query := PhysicsRayQueryParameters2D.create(spark["pos"], next)
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			spark["pos"] = next
		else:
			spark["age"] = SPARK_LIFE
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["age"] < SPARK_LIFE)


## Each body a spark is on takes a hit, a few a second at most however thick they fall.
func _touch() -> void:
	for body in SpellTargets.all(get_tree()):
		if _age < float(_burnt_at.get(body, 0.0)):
			continue
		var hitbox := Touching.of(body)
		for spark in _sparks:
			if hitbox.meets_circle(spark["pos"], COOLED[_stage(spark)]):
				_burnt_at[body] = _age + EVERY
				# (EVERY is all the pause there is: the longer one a wizard has after a blow would turn away
				# every other spark, and other blows with it)
				SpellTargets.hurt(body, HARM, "Fire", false, false, self, false)
				break


## True where a spark could come down on someone standing: the box round the furthest a spark can
## fly from the burst in its life, against the hitbox of one who stands there.
func danger_at(point: Vector2) -> bool:
	if _age > POUR + SPARK_LIFE:
		return false
	var side := SIDE * spread * (1.0 - exp(-DRAG * SPARK_LIFE)) / DRAG + HOT
	var above := UP * UP / (2.0 * FALL) + HOT
	var below := MOST_FALL * SPARK_LIFE + HOT
	_rain.size = Vector2(side * 2.0, above + below)
	var middle := global_position + Vector2(0.0, (below - above) * 0.5)
	return SupposedWizard.would_touch(_rain, Transform2D(0.0, middle), point)


func flame_shape() -> Pieces:
	return _burning_of(_sparks)


## The shape of some of its sparks, each as big as what it burns with.
func _burning_of(sparks: Array) -> Pieces:
	var out := Pieces.new()
	for spark: Dictionary in sparks:
		out.add_circle(spark["pos"], COOLED[_stage(spark)])
	return out


func flame_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for spark in _sparks:
		out.append(spark["pos"])
	return out


## What this fire is to everything else that cares about fire (FireQueries.fire_points): every
## spark is a small flame where it is.
func fire_profile() -> Array:
	var fires := []
	for point in flame_points():
		fires.append({"at": point, "heat": 1.0, "size": 0.0, "shot": true})
	return fires


## Water puts out the sparks it reaches; the rest keep falling.
func quench() -> void:
	var tree := get_tree()
	_sparks = _sparks.filter(
		func(s: Dictionary) -> bool: return not Elements.washed(tree, _burning_of([s])))


## Which of its pictures a spark is at: it cools as it falls, and its head shrinks.
static func _stage(spark: Dictionary) -> int:
	return mini(int(spark["age"] / SPARK_LIFE * 3.0) + int(spark["cool"]), ART_FRAMES - 1)


func _draw() -> void:
	for spark in _sparks:
		var at: Vector2 = (to_local(spark["pos"])).round()
		var fade := clampf((SPARK_LIFE - spark["age"]) / 0.3, 0.0, 1.0)
		var stage := _stage(spark)
		draw_set_transform(at, (spark["vel"] as Vector2).angle())
		draw_texture_rect_region(ART, Rect2(Vector2(-HEAD, -SPARK.y * 0.5), SPARK),
			Rect2(Vector2(stage * SPARK.x, 0), SPARK), Color(1, 1, 1, fade))
	draw_set_transform(Vector2.ZERO)
