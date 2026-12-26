class_name LavaSurge
extends Node2D

## A lake of lava in the ashlands does not lie still: on a rhythm it bubbles, then swells up in a
## wall of flame above its surface for a few
## seconds, and sinks back. The rhythm is made from the world's age, so every machine of a match
## sees the same swell. It burns whoever is
## in the flame. Its origin is the left end of the lake's surface.

const PERIOD := 13.0
const BUBBLING := 2.2  # seconds of bubbling before the swell
const SWELL := 2.6     # seconds the flame stands
const HEIGHT := 90.0   # how high the flame stands over the surface
const DAMAGE := 8
const TICK := 0.5
const POINT_GAP := 32.0  # how far apart the points are that say where the flame is

var width := 160.0
var phase := 0.0     # seconds this lake is behind the others, so they do not all swell together
var seconds := 0.0   # the world's age: the world sets it each frame

var _fire: Node2D  # the flames over the lake while it swells
var _tick := 0.0
var _bubble := 0.0


func _ready() -> void:
	add_to_group("danger")
	add_to_group("fires")
	_fire = Flames.lay(self, Rect2(global_position + Vector2(0.0, -8.0), Vector2(width, 12.0)),
		int(global_position.x), 40.0, 0.8)
	_fire.visible = false


## How far through its rhythm the lake is, in seconds.
func _into() -> float:
	return fmod(seconds + phase, PERIOD)


## How high the flame stands now, from 0 to 1.
func rise() -> float:
	var into := _into() - BUBBLING
	if into < 0.0 or into > SWELL:
		return 0.0
	return clampf(minf(into, SWELL - into) / 0.6, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_physics_body(delta)
	PerfTimer.end(&"scenery")


## The body of _physics_process (the wrapper above times it for the performance recorder).
func _physics_body(delta: float) -> void:
	var into := _into()
	var up := rise()
	_fire.visible = up > 0.0
	_fire.scale = Vector2(1.0, maxf(up, 0.01))
	_bubble -= delta
	if into < BUBBLING and into > BUBBLING - 1.6 and _bubble <= 0.0:  # it bubbles before it swells
		_bubble = 0.2
		Fx.burst(get_parent(), global_position + Vector2(Dice.looks.randf() * width, 0.0),
			Color(1.0, 0.5, 0.15), 4, 60.0, 0.5, true)
	_tick -= delta
	if stands() and _tick <= 0.0:
		_tick = TICK
		var zone := _flame()
		for body: Node2D in SpellTargets.all(get_tree()):
			if zone.has_point(SpellTargets.center_of(body)) and not (body is Wizard and body.is_likeness()):
				SpellTargets.hurt(body, DAMAGE, "Fire", false, true)


## Whether the flame is high enough to burn.
func stands() -> bool:
	return rise() > 0.5


## Where the flame is while it stands: over the whole lake, as high as it has risen.
func _flame() -> Rect2:
	var height := HEIGHT * rise()
	return Rect2(global_position + Vector2(0.0, -height), Vector2(width, height + 10.0))


## What this fire is to everything else that cares about fire (FireQueries.fire_points): points
## over the whole of the flame while it stands, and nothing while it does not.
func fire_profile() -> Array:
	var fires := []
	if not stands():
		return fires
	var flame := _flame()
	var across := ceili(flame.size.x / POINT_GAP)
	var up := ceili(flame.size.y / POINT_GAP)
	for i in across:
		for j in up:
			var at := flame.position + flame.size * Vector2((i + 0.5) / across, (j + 0.5) / up)
			fires.append({"at": at, "heat": 1.0, "size": POINT_GAP * 0.5, "shot": false})
	return fires


## Where it is (`Elements.box_of`; the node is at the lake's left end): the whole lake, as high as
## the flame goes.
func extent() -> Rect2:
	return Rect2(global_position + Vector2(-8.0, -HEIGHT - 8.0), Vector2(width + 16.0, HEIGHT + 28.0))


## True over the lake while it bubbles up to a swell, and while the flame stands.
func danger_at(point: Vector2) -> bool:
	var into := _into()
	if into < BUBBLING - 1.0 or into > BUBBLING + SWELL:
		return false
	return (point.x > global_position.x - 8.0 and point.x < global_position.x + width + 8.0
			and point.y > global_position.y - HEIGHT - 8.0 and point.y < global_position.y + 20.0)
