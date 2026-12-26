class_name HarmClock
extends RefCounted

## When harm that goes on (lava, burning ground, gas, what lies past a closing wall) next bites a
## body. The count is the body's own: it starts as they go in, so going in always costs, whenever
## that is. A clock shared by everyone in the hazard let a quick dip between two of its ticks go
## free (#422).


## True when `harm` bites this body now, and then not again until more than `every` seconds of ticks
## have gone by, however often it comes out and goes back in. What shares a name shares the count:
## two pools of lava over one body burn it no faster than one.
static func due(body: Node, harm: StringName, every: float) -> bool:
	var key := StringName("harm_" + harm)
	var now := Engine.get_physics_frames()
	if now < int(body.get_meta(key, 0)):
		return false
	# (whole ticks of the step the game runs at now: 31 for a half second at 60 a
	# second, the rate these harms have always come at)
	body.set_meta(key, now + floori(every / body.get_physics_process_delta_time() + 0.001) + 1)
	return true
