class_name MobBlow
extends RefCounted

## What a creature's blow takes in: the frame of its attack that is shown as the blow lands, from
## its middle forward. What it swings is drawn. Reached as `mob.reaching`.

var mob: Mob
var size := 1.0  # how large the creature is drawn (its kind's scale)


func _init(owner_mob: Mob) -> void:
	mob = owner_mob


## The shape of the blow, turned the way given.
func shape(way: float) -> Drawn:
	var frames := (mob.get_node("Visual") as AnimatedSprite2D).sprite_frames
	var smash: bool = Mob.kinds[mob.kind].effect == "smash"
	# (the giant's frames are played to last as long as its warning: see Mob._build_creature)
	var shown := (Stomp.WINDUP * 3.0 / Stomp.WINDUP if smash
		else Mob.WINDUP * frames.get_animation_speed("attack"))
	var picture := frames.get_frame_texture("attack",
		mini(floori(shown + 0.001), frames.get_frame_count("attack") - 1))
	var across := picture.get_size()
	return Drawn.of([picture], Vector2(-across.x * 0.5, -across.y), way, true)


## Where the frames of the blow lie in the world, standing at `feet`.
func at(feet: Vector2) -> Transform2D:
	return Transform2D(0.0, Vector2(size, size), 0.0, feet)


## Whether the blow, turned `way`, would meet a body as both stand now.
func meets(target: Node2D, way: float) -> bool:
	return shape(way).meets(Touching.of(target), at(mob.global_position))


## How far ahead of the creature's middle the blow reaches.
func reach() -> float:
	return shape(1.0).bounds.end.x * size
