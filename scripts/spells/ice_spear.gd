class_name IceSpear
extends Projectile

## Frostbolt: a spear of ice thrown along the drawn line. It slows whoever it strikes, shatters on
## what stops it, and puts out a flame it meets.

const SPEED := 600.0
const HARM := 10
const FLIGHT := 2.0
const SLOW_SECONDS := 2.0
const SHARDS := Color("#b8f0ff")
const HEAD := 13.0  # how far the point of the shard is from the middle of its frame, in art pixels


var slow_seconds: float = SLOW_SECONDS  # grown with the level in _begin


func _begin(origin: Vector2, aim_angle: float) -> void:
	slow_seconds = grown("slow_seconds", SLOW_SECONDS)
	scale = Vector2.ONE * Spell.grown_for("Frostbolt", "size", 1.0, level)
	_life = FLIGHT
	_launch(aim_angle, Vector2(22, 12))
	# Flecks of frost stream off it, so it is seen to come from the staff and not to appear from
	# nowhere.
	_trail = Fx.trail(Color("#a9dcff"), 36, 0.55, 30.0, Vector2(0, 60), "star_04", 12.0)
	_trail.material = null
	add_child(_trail)
	# The shot itself: the ice lance (tools/make_spell_art.py), its point on the node and its tail
	# streaming behind. Drawn normally rather than as light, so the snow shows up against it.
	var shot := AnimatedSprite2D.new()
	# the 2x art (tools/make_spell_art.py) is shown at half size; its offset is in its own
	# pixels, so it doubles too
	shot.sprite_frames = PixelFx.square_frames("ice_shard_x2", 16.0, true)
	shot.offset = Vector2(-HEAD * 2.0, 0.0)
	shot.scale = Vector2(0.5, 0.5)
	shot.play("default")
	add_child(shot)
	Sfx.cue("Frostbolt", "cast", origin)


func damage() -> int:
	return HARM


func velocity() -> Vector2:
	return aim * SPEED


func _hurt_wizard(wizard: Wizard) -> void:
	super._hurt_wizard(wizard)
	# cold bites a wet wizard harder
	wizard.apply_debuff("slow", Substances.frozen_for(wizard, slow_seconds))


func _hurt_mob(mob: Mob) -> void:
	super._hurt_mob(mob)
	mob.apply_slow(slow_seconds)


## Ice shatters into shards.
func _impact_effect() -> void:
	PixelFx.play_square(get_parent(), global_position, "ice_shard_hit_x2", 18.0,
		0.5 * scale.x, aim.angle())
	Shatter.spawn(get_parent(), global_position, SHARDS)
	Sfx.cue("Frostbolt", "shatter", global_position)
	Elements.splash(get_tree(), global_position, 50.0)
