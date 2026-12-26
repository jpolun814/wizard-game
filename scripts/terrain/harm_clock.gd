class_name HarmClock
extends RefCounted

## When harm that goes on (lava, burning ground, gas, what lies past a closing wall, a spell that
## stays, a thundercloud's stings) next bites a body. Each body has a count of its own: it starts
## as they go in, so going in always costs, whenever that is. A clock shared by everyone in the
## harm let a quick dip between two of its ticks go free (#422, #426).

## Kept on a spell's cast: body id -> the frame its bite is next due.
const COUNTS := &"harm_counts"


## True when `harm` bites this body now, and then not again until more than `every` seconds of ticks
## have gone by, however often it comes out and goes back in. What shares a name shares the count:
## two pools of lava over one body burn it no faster than one.
static func due(body: Node, harm: StringName, every: float) -> bool:
	var key := StringName("harm_" + harm)
	var now := Engine.get_physics_frames()
	if now < int(body.get_meta(key, 0)):
		return false
	body.set_meta(key, now + _ticks(body, every))
	return true


## The same for what a cast does (and a thundercloud): the count is kept on `source`, so the several
## nodes of one cast, which give one `hit_source`, harm a body no faster than one, two casts are two
## harms, and the count goes when the cast does.
static func due_from(source: Object, body: Node, every: float, on_the_second := false) -> bool:
	if not is_ready(source, body):
		return false
	count_from(source, body, every, on_the_second)
	return true


## Whether the source would bite this body if it were in it now. It starts no count: for harm whose
## touch is dear to work out, so that nobody who cannot be bitten yet is measured.
static func is_ready(source: Object, body: Node) -> bool:
	return Engine.get_physics_frames() >= int(_counts(source).get(body.get_instance_id(), 0))


## Starts the body's count from now, as a blow of the source that stands for this bite does.
static func count_from(source: Object, body: Node, every: float, on_the_second := false) -> void:
	_counts(source)[body.get_instance_id()] = (Engine.get_physics_frames()
			+ _ticks(body, every, on_the_second))


static func _counts(source: Object) -> Dictionary:
	if not source.has_meta(COUNTS):
		source.set_meta(COUNTS, {})
	return source.get_meta(COUNTS)


## Ticks from one bite to the next. A spell's half second has always been counted down a tick at a
## time, which takes a tick more than the half second holds (31 at 60 a second); a thundercloud's
## sting has come by the world's seconds, `on_the_second`, and takes exactly as many as they hold.
static func _ticks(body: Node, every: float, on_the_second := false) -> int:
	var held := every / body.get_physics_process_delta_time()
	return roundi(held) if on_the_second else floori(held + 0.001) + 1
