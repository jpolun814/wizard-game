class_name Fireball
extends Projectile

## Ignite: a ball of fire thrown along the drawn line. It shoves what it hits, bites a piece out of
## a snowbank, and sets alight what it passes.

const SPEED := 700.0
const HARM := 5
const FLIGHT := 2.0
# how far the nose of the fire bolt is from the middle of its frame, in art pixels
const HEAD := 42.0
const KNOCK := 420.0  # how hard a fireball pushes what it hits


var harm: float = HARM  # grown with the level in _begin


func _begin(origin: Vector2, aim_angle: float) -> void:
	harm = grown("harm", HARM)
	scale = Vector2.ONE * Spell.grown_for("Ignite", "size", 1.0, level)
	material = Fx.additive()  # fire adds light to what is behind it; ice is solid, with no glow
	add_to_group("fires")
	_life = FLIGHT
	_launch(aim_angle, Vector2(22, 12))
	var embers := Fx.trail(Color("#ff9a40"), 60, 0.35, 25.0, Vector2(0, -60), "flame_05", 12.0)
	PixelFx.wear_ember(embers)
	embers.angle_min = -180.0
	embers.angle_max = 180.0
	_trail = embers
	add_child(_trail)
	# The shot itself: the fire bolt (tools/make_spell_art.py), its head on the node and its tail
	# streaming behind.
	var shot := AnimatedSprite2D.new()
	# the 2x art (tools/make_spell_art.py) is shown at half size; its offset is in its own
	# pixels, so it doubles too
	shot.sprite_frames = PixelFx.square_frames("fire_bolt_x2", 16.0, true)
	shot.offset = Vector2(-HEAD * 2.0, 0.0)
	shot.scale = Vector2(0.5, 0.5)
	shot.play("default")
	add_child(shot)
	Sfx.cue("Ignite", "cast", origin)


func damage() -> int:
	return roundi(harm)


func velocity() -> Vector2:
	return aim * SPEED


func _draw() -> void:
	Fx.draw_glow(self, Vector2.ZERO, 20.0 * (1.0 + 0.1 * sin(_age * 30.0)),
		Color(1.0, 0.45, 0.12, 0.45))


func _hurt_wizard(wizard: Wizard) -> void:
	super._hurt_wizard(wizard)
	Substances.ignite(wizard, Substances.BURN_SECONDS, self)  # it sets whoever it hits alight


func _hurt_mob(mob: Mob) -> void:
	super._hurt_mob(mob)
	mob.knock_back(aim * KNOCK)  # a fireball shoves the enemy a little along its path


## Fire bursts into sparks and a puff of smoke.
func _impact_effect() -> void:
	PixelFx.play_square(get_parent(), global_position, "fire_bolt_hit_x2", 18.0,
		0.5 * scale.x, aim.angle())
	# a fireball that hits a snowbank bites a piece out of it
	Blizzard.melt_at(get_tree(), global_position)
	Fx.smoke(get_parent(), global_position, Color(0.3, 0.25, 0.25, 0.4), 3, 18.0, 30.0)
	Sfx.cue("Ignite", "fire", global_position)


## What this fire is to everything else that cares about fire (SpellTargets.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	return [{"at": global_position, "heat": 3.0, "size": 0.0, "shot": true}]
