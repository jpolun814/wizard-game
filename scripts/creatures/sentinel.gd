class_name Sentinel
extends Node2D

## A red eye set in a hanging shard of stone, which waits in a passage and shoots whichever wizard
## it sees. It sees what stands in the open air within its
## range: not through rock, not through smoke or an eclipse. It goes for a decoy it sees before it
## goes for the wizard,
## and wears the decoy down. Its shots are lasers, far too fast to outrun or dodge, and aimed ahead
## of whoever is moving; but they are like
## any other shot: rock stops them, a Barrier turns them away, and they hurt anyone they cross.

const RANGE := 700.0
const FIRST_SHOT := 0.3   # seconds from first seeing someone to the first shot
const INTERVAL := 0.7
const DAMAGE := 40        # what a bolt does to the wizard
const LASER_SPEED := 2400.0
const DECOY_DAMAGE := 8   # what it does to a decoy, so a decoy buys several seconds
const HEIGHT := 120.0

var reach := RANGE   # how far it sees
var first_shot := FIRST_SHOT
var interval := INTERVAL
var _seen_for := 0.0
var _cool := 0.0
var _sprite: AnimatedSprite2D


func _ready() -> void:
	add_to_group("sentinels")
	_sprite = AnimatedSprite2D.new()
	# (drawn by tools/wizard_parts/sentinel.py)
	_sprite.sprite_frames = CharFrames.build("res://art/mobs/sentinel", {})
	# pixel art: no smoothing between its pixels
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.position = Vector2(0, -HEIGHT * 0.6)
	_sprite.z_index = 1
	_sprite.play("watch")
	_sprite.animation_finished.connect(func() -> void: _sprite.play("watch"))
	add_child(_sprite)


func center() -> Vector2:
	return global_position + Vector2(0, -HEIGHT * 0.6)


func _physics_process(delta: float) -> void:
	_cool = maxf(_cool - delta, 0.0)
	var target := _target()
	if target == null:
		_seen_for = 0.0
		return
	_seen_for += delta
	if _seen_for < first_shot or _cool > 0.0:
		return
	_cool = interval
	var at := SpellTargets.center_of(target)
	Sfx.cue("sentinel", "spark", center(), -8.0)
	_sprite.play("shoot")
	# the shot lands on the decoy at once, so no bolt flies on past it to hit whoever stands behind
	if target is Decoy:
		target.take_damage(DECOY_DAMAGE, "", self)
		Fx.burst(get_parent(), at, Color("#ff5a40"), 8, 120.0, 0.3)
	else:
		var moving: Vector2 = target.velocity if "velocity" in target else Vector2.ZERO
		# aimed where a runner will be
		var ahead := at + moving * (center().distance_to(at) / LASER_SPEED)
		var laser := EnemyBolt.fire(get_parent(), center(), ahead, Color("#ff3a30"), DAMAGE, null,
			LASER_SPEED)
		laser.make_long()


## Who it shoots at: a decoy it can see, otherwise the nearest wizard it can see, otherwise no one.
func _target() -> Node2D:
	for decoy: Decoy in get_tree().get_nodes_in_group("decoys"):
		if not decoy.is_dead() and sees(decoy.center(), decoy):
			return decoy
	var nearest: Node2D = null
	var best := INF
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if not WizardStatus.is_seen_by(wizard, null):
			continue
		var away := center().distance_to(wizard.center())
		if away < best and sees(wizard.center(), wizard):
			nearest = wizard
			best = away
	return nearest


## Whether it can see a point: within its range, in the open air, and not through smoke. Of a `body`
## whose middle that is, any part showing will do.
func sees(point: Vector2, body: Node2D = null) -> bool:
	if center().distance_to(point) > reach:
		return false
	var query := PhysicsRayQueryParameters2D.create(center(), point)
	query.collision_mask = 1  # terrain only
	if not get_world_2d().direct_space_state.intersect_ray(query).is_empty():
		return false
	if body != null:
		return not Sight.body_hidden(get_tree(), center(), body, self)
	return not Sight.blocked(get_tree(), center(), point, self)
