class_name Thunderstorm
extends Node2D

## Thunderstorms over a jungle (owner, 2026-12-04): while the downpour is on, lightning strikes at
## places all over the world, often (about 2 a second on
## average, irregularly; gaps from 0.2 s to 5 s). Each strike is a Spark: the same bolt, with the
## same roof, damage, wet, fire, flash and thunder
## (owner: "exactly the same as the spark"). Every roll comes from `Dice`, keyed on the storm's
## number, so every machine of a match sees the same strikes
## at the same times.

# seconds between strikes, on average (owner, 2026-12-04: strikes often enough that a wizard very
# likely sees one in a storm; with the 0.2 s floor the average gap is about 0.44 s)
const GAP_MEAN := 0.4
const GAP_LEAST := 0.2   # no two strikes come closer than this
const GAP_MOST := 5.0    # no gap is longer than this
# a strike begins this far over the surface: in the open air (the world's top row is solid rock),
# within a Spark's reach
const START_ABOVE := 380.0

var squall: Squall  # the downpour whose timetable the storms keep
# the surface of the world: the tile row of the ground in each column
var floors := PackedInt32Array()
var seconds := 0.0  # the world's age: the world sets it each frame

var _storm := -1       # the storm the plan below is for
var _start := 0.0      # the world's age when that storm began
var _plan: Array = []  # the storm's strikes, from plan_of
var _next := 0         # the first strike of the plan not yet fallen


func _ready() -> void:
	add_to_group("thunderstorms")


func _physics_process(_delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_physics_body(_delta)
	PerfTimer.end(&"scenery")


## The body of _physics_process (the wrapper above times it for the performance recorder).
func _physics_body(_delta: float) -> void:
	var storm := _storm_now()
	if storm < 0:
		return
	if storm != _storm:
		_storm = storm
		_start = squall.delay + storm * squall.period
		_plan = plan_of(Dice.at(self), storm, squall.length, _span())
		_next = 0
	var into := seconds - _start
	while _next < _plan.size() and _plan[_next]["at"] <= into:
		_fall(_plan[_next]["x"])
		_next += 1


## The strikes of one storm, from its number and the world's seed alone: `at` is the second into the
## storm when a strike falls, `x` the column
## (in pixels) it falls on. Gaps are drawn from a clamped exponential with a mean of GAP_MEAN, so
## most come quickly and a few come long after.
static func plan_of(world: Dice, storm: int, length: float, span: float) -> Array:
	var dice := world.of(["thunderstorm", storm])
	var plan: Array = []
	var at := 0.0
	while true:
		at += gap_of(dice)
		if at >= length:
			break
		plan.append({"at": at, "x": dice.randf() * span})
	return plan


## The gap before the next strike, in seconds.
static func gap_of(dice: RandomNumberGenerator) -> float:
	return clampf(-log(1.0 - dice.randf()) * GAP_MEAN, GAP_LEAST, GAP_MOST)


## The number of the storm on now, or -1 while the sky is clear.
func _storm_now() -> int:
	if squall == null or seconds < squall.delay:
		return -1
	var storm := floori((seconds - squall.delay) / squall.period)
	var into := seconds - squall.delay - storm * squall.period
	return storm if into < squall.length else -1


## The width of the world in pixels: the columns a strike may fall on.
func _span() -> float:
	return float(ArenaGen.of(self).world_size.x * ArenaGen.TILE)


## Where a strike in this column begins: in the open air over the surface, so that a roof or
## platform between there and the ground stops it.
func _origin_of(x: float) -> Vector2:
	var column := clampi(floori(x / float(World.TILE)), 0, floors.size() - 1)
	return Vector2(x, floors[column] * float(World.TILE) - START_ABOVE)


## The bolt is a Spark, made as a Spark is made: the same effect, the same setup, the same code for
## the roof, the damage, the wet and the flash.
func _fall(x: float) -> void:
	var bolt := SparkStrike.new()
	get_parent().add_child(bolt)
	bolt.setup("Spark", _origin_of(x), 0.0)
