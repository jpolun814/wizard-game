class_name Boulder
extends RigidBody2D

## A boulder from Stonefall. It drops onto the ground, hurting whoever is under it, then stays where
## it lands: it rolls
## downhill, can be shoved by a Push, and is solid until enough shots have struck it that it
## crumbles.

const RADIUS := 18.0
const BUMP_GAP := 0.6  # seconds before the same body can be bumped again
# a blow takes off one point for each this many pixels a second it was moving: a fall of 260 px
# lands for about 30
const SPEED_PER_DAMAGE := 24.0
const MOST_DAMAGE := 100
const RECENT_STEPS := 4
const RUNNING_SLOWEST := 120.0  # a boulder rolling slower than this hurts no one it bumps
const BREAKING_BLOW := 60.0  # what it takes off a wall where it lands
const HEALTH := 63.0  # the same as a default stone wall (45% of its length)

var level := 1  # the spell's level when cast (SpellCast.add sets it)
# what a blow takes off, times this: Stonefall's harm, grown with the level (1.0 at level 1)
var harm_factor := 1.0
# the rock's radius: RADIUS, grown with the size step in _ready (see Spell.levels "size")
var radius := RADIUS

var earth: Texture2D  # the world's earth, which the boulder is cut from; set by the arena
var caster: Wizard    # who cast it (a wind it was cast into does not slow it)
var _pace := 1.0      # how much of its way a wind lets it cover
var _pull := Vector2.ZERO
var _flying := false  # whether it is moving fast enough to be a shot (see _integrate_forces)
var _health := HEALTH
var _landed := false
var _speed := 0.0  # how fast it was moving just before it struck, which is how hard it hits
var _recent: Array[float] = []  # its speed over the last few steps
# the game seconds it has been moving (real time goes on while the game is paused)
var _clock := 0.0
var _last_bump := {}  # when each body was last bumped, so one push does not hurt it every frame


## The name a boulder has on every machine (the caster's name and the number of their cast), so the
## server can tell a person's machine where its boulder is.
static func name_for(by: Wizard, cast_number: int) -> StringName:
	return StringName("Boulder_%s_%d" % [by.name, cast_number])


## What the server tells a person's machine of each boulder near it: its name, then where it is, how
## it is turned and how it moves.
static func states_near(tree: SceneTree, point: Vector2, reach: float) -> Dictionary:
	var out := {}
	for rock: Node in tree.get_nodes_in_group("rocks"):
		if rock is Boulder and rock.global_position.distance_to(point) <= reach:
			out[String(rock.name)] = [rock.global_position, rock.rotation, rock.linear_velocity]
	return out


## A person's machine puts its copy of a boulder where the server has it: a loose boulder is a thing
## the person walks into, and two machines' physics never roll one the same way. The copy is held
## still by the engine between one word and the next, and moved by each. `ahead` is how many seconds
## this person's wizard is in front of the server's.
func follow(where: Vector2, turned: float, moving: Vector2, ahead: float) -> void:
	if not freeze:
		freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
		freeze = true
	global_position = where + moving * ahead  # (where it will be when the person's record gets there)
	rotation = turned
	linear_velocity = moving


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


func _ready() -> void:
	harm_factor = Spell.grown_for("Stonefall", "harm", 1.0, level)
	radius = RADIUS * Spell.grown_for("Stonefall", "size", 1.0, level)
	add_to_group("rocks")
	add_to_group("breakables")
	collision_layer = 1  # solid, like the ground: walkers and shots meet it
	# it rests on the ground and on platforms and stairs, rolls down slopes, and bumps walkers and the
	# player
	collision_mask = 1 | 2 | 4 | 16
	mass = 4.0
	for leaves: CollisionObject2D in get_tree().get_nodes_in_group("canopy"):
		# it falls through the leaves of a great tree, and lands on the ground below
		add_collision_exception_with(leaves)
	var physics := PhysicsMaterial.new()
	physics.friction = 0.6
	physics.bounce = 0.0
	physics_material_override = physics
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_contact)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	add_child(shape)
	var sprite := Sprite2D.new()
	if earth == null:
		earth = load("res://art/tiles/earth_cemetery.png")
	sprite.texture = RockArt.boulder(earth, radius, int(global_position.x))
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * float(RockArt.BLOCK)  # whole blocks keep the pixels crisp
	add_child(sprite)
	var strike_zone := Area2D.new()
	var zone := CollisionShape2D.new()
	var reach := CircleShape2D.new()
	reach.radius = radius + 4.0
	zone.shape = reach
	strike_zone.add_child(zone)
	strike_zone.collision_mask = 1  # shots live on layer 1
	strike_zone.area_entered.connect(_on_struck)
	add_child(strike_zone)


## How fast it has been moving over the last few steps. A strike is reported after it has happened,
## when the body has already been stopped, so the speed it struck
## with is the fastest of the steps just before.
func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	_clock += state.step
	_recent.push_back(state.linear_velocity.length())
	if _recent.size() > RECENT_STEPS:
		_recent.pop_front()
	_speed = _recent.max()
	# A boulder in flight (falling, or rolling fast enough to hurt) is a shot: wind slows it, a hole
	# pulls it, a Barrier turns it. One at rest is a rock, and is not.
	# (a boulder still falling is one too, though it has not yet got up speed)
	var moving := _speed >= RUNNING_SLOWEST or not _landed
	if moving != _flying:
		_flying = moving
		if moving:
			add_to_group("shots")
		else:
			remove_from_group("shots")
	if _pace < 1.0:  # a wind: gravity takes less of it, and it is dragged a little
		state.linear_velocity -= state.total_gravity * (1.0 - _pace) * state.step
		state.linear_velocity *= 1.0 - 1.5 * state.step
	_pace = 1.0
	if _pull != Vector2.ZERO:
		state.linear_velocity += _pull
		_pull = Vector2.ZERO


## A walker or the player it bumps takes damage in proportion to how fast it was moving, your own
## boulder included. The first time it touches the
## ground, it hurts whoever is under it in the same proportion: a boulder drawn high lands hard, and
## one drawn on the ground hardly hurts.
func _on_contact(body: Node) -> void:
	if body is Mob or body.is_in_group("wizards"):
		if _speed < RUNNING_SLOWEST or _clock - float(_last_bump.get(body, -10.0)) < BUMP_GAP:
			return
		_last_bump[body] = _clock
		if body.is_in_group("wizards") and Elements.shield_turns(self, body):  # a Barrier turns it away
			return
		SpellTargets.hurt(body, _blow(), "Earth", false, false, self)
		return
	if _landed:
		return
	_landed = true
	if _blow() > 0:
		# (the rock itself: whoever it meets where it comes down)
		SpellTargets.hurt_within(get_tree(), global_position, radius, _blow(), "Earth", false, false,
			self)
	Fx.debris(get_parent(), global_position, Color("#9c7a52"), 12, 200.0)
	Fx.smoke(get_parent(), global_position, Color(0.45, 0.38, 0.3, 0.5), 5, 30.0, 30.0)
	Sfx.cue("Stonefall", "rumble", global_position)
	GameCamera.shake_scene(get_tree(), 0.5)
	for thing in get_tree().get_nodes_in_group("breakables"):
		# it brings down a wall it lands on: the one the engine says it has met, or one its own round
		# shape reaches into
		if thing is RockWall:
			if thing == body:
				thing.wear(BREAKING_BLOW, global_position)
			else:
				thing.take_blow(Touching.ball(radius), global_transform, BREAKING_BLOW)


## What a blow takes off: more the faster it was moving.
func _blow() -> int:
	return blow_at(_speed)


## What a blow at this speed takes off, at the level it was cast at.
func blow_at(speed: float) -> int:
	return clampi(roundi(speed / SPEED_PER_DAMAGE * harm_factor), 0, MOST_DAMAGE)


## A Push shoves it like anything else that is loose.
func push(impulse: Vector2) -> void:
	apply_central_impulse(impulse * 2.5)  # a Push sends a boulder rolling, not just nudged


## Enemy shots and spells that reach it take some of its health.
func _on_struck(area: Area2D) -> void:
	var damage := SpellTargets.shot_damage(area)
	if damage <= 0:
		return
	struck(damage, area.global_position)


## A blow with a shape of its own (a giant's foot) takes its health where the two meet. True when
## it did.
func take_blow(shape: Shape2D, at: Transform2D, damage: float) -> bool:
	if not Touching.touches(shape, at, self):
		return false
	struck(damage, at.origin)
	return true


## The host says what a blow does to it, and tells the others (see StoneWall.struck).
func struck(damage: float, at: Vector2) -> void:
	if ThingNet.decides(self) and not is_queued_for_deletion():
		ThingNet.tell(self, [_health - damage, at])
		heard([_health - damage, at])


## A blow at a point has left it this much health.
func heard(what: Array) -> void:
	_health = what[0]
	var at: Vector2 = what[1]
	if _health <= 0.0:
		Fx.debris(get_parent(), global_position, Color("#6b5a48"), 16, 220.0)
		Sfx.cue("Stonefall", "rocks", global_position)
		queue_free()
	else:
		Fx.debris(get_parent(), at, Color("#6b5a48"), 5, 120.0)
		Sfx.cue("Stonefall", "rocks", global_position, -6.0)


## A wind holds it back: it falls and rolls slower for this frame.
func hinder(pace: float) -> void:
	_pace = minf(_pace, pace)


## Which way it is moving.
func heading() -> Vector2:
	return linear_velocity.normalized()


## A pull on it (a hole).
func pull(force: Vector2, delta: float) -> void:
	_pull += force * delta


## A Barrier or a shove sends it off the way it is turned, at the speed it had.
func reflect(way: Vector2) -> void:
	linear_velocity = way.normalized() * maxf(linear_velocity.length(), RUNNING_SLOWEST)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray([
		"_health", "_landed", "_speed", "_clock", "linear_velocity", "angular_velocity"])
