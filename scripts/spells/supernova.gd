class_name Supernova
extends Node2D

## Supernova: a small sun that appears where it was drawn and hangs there for a little while. It
## sets whoever is close alight (the burn is all the harm it does until it blows up) and pulls
## everything
## toward it, a little, so running is hard. Then it blows up: everything near is hurt and thrown
## away from the middle. The caster is hurt and thrown
## like anyone else (spells have no sides). Walls and ceilings still stop what it pulls.
## While it hangs it is a fire (the group "fires"), so it melts and lights what is near it. It has
## no `quench`: water and rain do not put a sun out.

const SUN: Texture2D = preload("res://art/fx/sun_big.png")
const RISE := 0.8             # seconds for the sun to swell into being
const HANG := 5.0             # seconds it hangs there before it blows
const BLAST := 0.5            # seconds the explosion shows
const BURN_RADIUS := 170.0    # who is close enough to be set alight while it hangs
const BURN_GAP := 0.5         # how often it lights them afresh
const HEAT := 3.0             # as hot a fire as there is
# a wizard sheds this much pull each second, so a pull under it is not felt at all
const HOLD := 1500.0
const PULL := 1500.0          # the pull at the sun itself; less the farther off
const REACH := 560.0          # how far the pull reaches
const EXPLODE_RADIUS := 320.0
const EXPLODE_DAMAGE := 45
const KNOCK := 1700.0          # how hard a body is thrown at the middle; less toward the edge
const LIFT := -480.0

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var explode_damage := EXPLODE_DAMAGE  # grown with the level in _ready
var _age := 0.0
var _burn := 0.0
var _exploded := false
var _sun: Sprite2D
var _glow := 0.0
## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self




func _ready() -> void:
	explode_damage = roundi(Spell.grown_for("Supernova", "damage", EXPLODE_DAMAGE, level))
	add_to_group("danger")
	add_to_group("pullers")
	add_to_group("timed")
	add_to_group("fires")
	z_index = 3
	_sun = Sprite2D.new()
	_sun.texture = SUN
	_sun.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sun.material = Fx.additive()
	add_child(_sun)
	var embers := Fx.trail(Color(1.0, 0.55, 0.2), 30, 0.9, 40.0, Vector2.ZERO, "spark_01", 7.0)
	PixelFx.wear_ember(embers)
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	embers.emission_sphere_radius = 70.0
	embers.radial_accel_min = -120.0
	embers.radial_accel_max = -80.0
	embers.gravity = Vector2.ZERO
	add_child(embers)
	Sfx.cue("Supernova", "fire", global_position, -2.0)


func _physics_process(delta: float) -> void:
	_age += delta
	if _exploded:
		if _age >= RISE + HANG + BLAST:
			queue_free()
		return
	var grown := clampf(_age / RISE, 0.0, 1.0)
	# it shrinks and whitens just before it goes
	var closing := clampf((_age - (RISE + HANG - 0.7)) / 0.7, 0.0, 1.0)
	_sun.scale = Vector2.ONE * grown * (1.0 - 0.35 * closing) * (1.0 + 0.06 * sin(_age * 15.0))
	_sun.modulate = Color(1.0, 1.0 - 0.3 * closing, 1.0 - 0.7 * closing, grown)
	_glow = grown
	queue_redraw()
	if grown >= 1.0:
		_pull(delta)
		_burn -= delta
		if _burn <= 0.0:
			_burn = BURN_GAP
			_scorch()
	if _age >= RISE + HANG:
		_explode()


func _draw() -> void:
	if not _exploded:
		# (owner, 2026-11-22: a major glow, though not one of the lights the dark is lit by)
		Fx.draw_glow(self, Vector2.ZERO, BURN_RADIUS * 2.4, Color(1.0, 0.4, 0.1, 0.16 * _glow))
		Fx.draw_glow(self, Vector2.ZERO, BURN_RADIUS * 1.3, Color(1.0, 0.55, 0.2, 0.3 * _glow))
		Fx.draw_glow(self, Vector2.ZERO, BURN_RADIUS * 0.6, Color(1.0, 0.85, 0.5, 0.45 * _glow))


## What it pulls a body with, or nothing (the group "pullers": a person's machine asks it again for
## every tick it plays over, since this node does not run in a replay). More than a body sheds each
## second, so the closer, the faster it is carried in.
func pull_on(body: Node2D) -> Vector2:
	if _age < RISE or _age >= RISE + HANG:
		return Vector2.ZERO  # (it pulls only while it hangs full)
	var to_sun: Vector2 = global_position - SpellTargets.center_of(body)
	var gap: float = to_sun.length()
	if gap > REACH or gap < 8.0:
		return Vector2.ZERO
	var strength := HOLD + PULL * (1.0 - gap / REACH)
	if body is Wizard:
		if absf(to_sun.x) > 6.0:
			# across, not up: a wizard held in the air would hang there
			return Vector2(signf(to_sun.x) * strength, 0.0)
		return Vector2.ZERO
	return to_sun.normalized() * strength


## Everything near is drawn toward the sun, less the farther off it is. A wall or the ground still
## stops what is pulled.
func _pull(delta: float) -> void:
	for body in SpellTargets.all(get_tree()):
		var force := pull_on(body)
		if force != Vector2.ZERO:
			body.pull(force, delta)
	for shot in get_tree().get_nodes_in_group("shots"):
		var to_sun: Vector2 = global_position - shot.global_position
		var gap: float = to_sun.length()
		if gap <= REACH and gap > 8.0:
			shot.pull(to_sun.normalized() * PULL * (1.0 - gap / REACH), delta)


## Whoever is close is alight (the law of fire: not the wet, nor what fire cannot hurt), and the
## burn is the harm.
func _scorch() -> void:
	for body in Touching.touched(get_tree(), Touching.ball(BURN_RADIUS),
			Transform2D(0.0, global_position)):
		Substances.ignite(body, Damage.burn_seconds_for("Supernova"), self)


func _explode() -> void:
	_exploded = true
	_sun.visible = false
	remove_from_group("danger")
	remove_from_group("fires")
	var tree := get_tree()
	for body in Touching.touched(tree, Touching.ball(EXPLODE_RADIUS),
			Transform2D(0.0, global_position)):
		var at := SpellTargets.center_of(body)
		var away := ((at - global_position).normalized() if at.distance_to(global_position) > 1.0
			else Vector2.UP)
		var gap := minf(at.distance_to(global_position), EXPLODE_RADIUS)
		var share := 1.0 - 0.5 * gap / EXPLODE_RADIUS
		if body is Mob:
			# thrown first: the blow may be its last
			body.knock_back(Vector2(away.x * KNOCK * share, minf(away.y * KNOCK * share, LIFT * share)))
		else:
			body.push(Vector2(away.x * KNOCK * share * 0.9,
				minf(away.y * KNOCK * share * 0.9, LIFT * share)))
		SpellTargets.hurt(body, explode_damage, "Fire", false, false, self)
	for shot in tree.get_nodes_in_group("shots"):
		var from: Vector2 = shot.global_position
		if (Touching.of(shot).meets_circle(global_position, EXPLODE_RADIUS)
				and shot.has_method("reflect")):
			shot.reflect((from
				- global_position).normalized() if from.distance_to(global_position) > 1.0 else Vector2.UP)
	var fire: Color = SpellData.SCHOOL_COLORS["Fire"]
	Fx.pop(get_parent(), global_position, "circle_03", fire.lightened(0.2), EXPLODE_RADIUS * 2.0, 0.5,
		1.3, 0.0, true, true)
	Fx.pop(get_parent(), global_position, "circle_05", Color(1.0, 0.9, 0.6), EXPLODE_RADIUS * 0.9,
		0.25, 1.6, 0.0, true, true)
	Fx.burst(get_parent(), global_position, fire, 40, 420.0, 0.7, true)
	Sfx.cue("Supernova", "explosion", global_position)
	GameCamera.shake_scene(tree, 0.9)


## What this fire is to everything else that cares about fire (FireQueries.fire_points): the sun
## itself, as big as its picture, while it hangs full. It lights no dark (owner, 2026-11-22: see
## `_draw`).
func fire_profile() -> Array:
	if _exploded or _age < RISE:
		return []
	return [{"at": global_position, "heat": HEAT, "size": SUN.get_width() * 0.5, "shot": false,
		"lights": false}]


func danger_at(point: Vector2) -> bool:
	# (the blast reaches past the burn, so where it reaches is where to keep out of)
	return SupposedWizard.would_touch_circle(global_position, EXPLODE_RADIUS, point)


## What a replay needs of this node as it was on a tick (see Rewind): how old it is and where.
func rewind_state() -> Dictionary:
	return {"age": _age, "pos": global_position}


func rewind_to(state: Dictionary) -> void:
	_age = state["age"]
	global_position = state["pos"]


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_burn", "_exploded"])


func show_standing(_said: Dictionary) -> void:
	_sun.visible = not _exploded
