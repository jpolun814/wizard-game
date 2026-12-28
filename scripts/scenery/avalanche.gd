class_name Avalanche
extends Node2D

## Now and then, high on a slope of the snowy peaks, the snow lets go. It rumbles and smokes at the
## place for a few seconds, then a wall of
## snow rolls down the slope and sweeps along every wizard in its way. It follows a timetable made
## from the world's seed and the world's age,
## so every machine of a match sees the same one at the same time. It hurts whoever is run down, and
## shoves them down the hill.

const PERIOD := 28.0   # seconds from one to the next
const FIRST := 10.0    # seconds into the world before the first
const WARNING := 3.5   # seconds of rumbling before the snow moves
const SPEED := 260.0   # pixels a second the front travels
const REACH := 70.0    # how far each way from the front it sweeps
const HEIGHT := 150.0  # how high above the slope it reaches
const RUMBLE_REACH := 200.0  # how far each way from where it starts is dangerous while it rumbles
const PUSH := 300.0
const DAMAGE := 6
const MAX_RUN := 70    # columns it runs, at the most
const SHAKE_REACH := 2200.0  # how far off the ground still shakes under a wizard, as at a volcano

var floors := PackedInt32Array()
var seed_value := 0
var seconds := 0.0  # the world's age in ticks, in seconds (World.seconds_of)

var _slot := -1
var _from := 0         # the column it starts at
var _way := 1          # which way it runs: 1 east, -1 west
var _length := 0       # how many columns it runs
var _hit := {}         # the wizards already hurt by this one
var _smoke := 0.0
var _rumbled := -1  # the slot whose rumble has been heard


func _ready() -> void:
	add_to_group("danger")
	add_to_group("touchers")


## Works out where the avalanche of a slot of time begins and where it runs.
func _plan(slot: int) -> void:
	_slot = slot
	_hit = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + slot * 9176
	var best := SurfaceGen.MARGIN + 40
	var high := 1000000
	for k in 30:  # a high place, from a handful the seed tries
		var c := rng.randi_range(SurfaceGen.MARGIN + 40, floors.size() - SurfaceGen.MARGIN - 40)
		if floors[c] < high:
			high = floors[c]
			best = c
	_from = best
	# runs downhill
	_way = 1 if floors[mini(best + 20, floors.size() - 1)] > floors[maxi(best - 20, 0)] else -1
	_length = 0
	var c := _from
	while (_length < MAX_RUN and c + _way >= SurfaceGen.MARGIN and c + _way < floors.size()
			- SurfaceGen.MARGIN):
		c += _way
		_length += 1
		if floors[c] >= SurfaceGen.BASE_ROW - 1 and _length > 8:
			break


## Seconds since the one of the current slot began (before it, negative).
func _into() -> float:
	return seconds - FIRST - _slot * PERIOD


func _physics_process(delta: float) -> void:
	PerfTimer.begin(&"scenery")
	_physics_body(delta)
	PerfTimer.end(&"scenery")


## The body of _physics_process (the wrapper above times it for the performance recorder).
func _physics_body(delta: float) -> void:
	seconds = World.seconds_of(get_tree())
	if seconds < FIRST:
		return
	var slot := int((seconds - FIRST) / PERIOD)
	if slot != _slot:
		_plan(slot)
	var into := _into()
	var tile := float(ArenaGen.TILE)
	var top := Vector2((_from + 0.5) * tile, floors[_from] * tile)
	_smoke -= delta
	if into < WARNING:  # the slope rumbles and smokes
		_shake(top, 0.04)
		if _rumbled != _slot and into >= 0.0:
			_rumbled = _slot
			Sfx.cue("avalanche", "rumble", top, -2.0)
		if _smoke <= 0.0:
			_smoke = 0.25
			Fx.smoke(get_parent(), top + Vector2(Dice.looks.randf_range(-60.0, 60.0), -10.0),
				Color(0.95, 0.97, 1.0, 0.7), 2, 30.0, 30.0)
		return
	var front := _front_at(into)
	if front == Vector2.INF:
		return
	_shake(front, 0.08)
	if _smoke <= 0.0:
		_smoke = 0.05
		Fx.smoke(get_parent(),
			front + Vector2(Dice.looks.randf_range(-REACH, REACH), -Dice.looks.randf_range(10.0, 90.0)),
			Color(0.96, 0.98, 1.0, 0.85), 4, 80.0, 30.0)
		Fx.burst(get_parent(), front + Vector2(0.0, -30.0), Color(0.95, 0.98, 1.0), 8, 220.0, 0.7, true)
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if not wizard.is_likeness() and _caught(wizard, front):
			if not _hit.has(wizard):
				_hit[wizard] = true
				SpellTargets.hurt(wizard, DAMAGE, "Air")


## Where the front of the snow is, a time into the slot (infinite when it is not running).
func _front_at(into: float) -> Vector2:
	if into < WARNING:
		return Vector2.INF
	var tile := float(ArenaGen.TILE)
	var traveled := (into - WARNING) * SPEED
	if traveled > _length * tile:
		return Vector2.INF
	var column := clampi(_from + _way * int(traveled / tile), 0, floors.size() - 1)
	return Vector2(((_from + 0.5) * tile) + _way * traveled, floors[column] * tile)


## Whether the snow touches a wizard, where the front is.
func _caught(wizard: Wizard, front: Vector2) -> bool:
	return Touching.of(wizard).meets_box(_snow(front))


## The snow as it is drawn round its front: its puffs go `REACH` to each side and up the slope.
static func _snow(front: Vector2) -> Rect2:
	return Rect2(front.x - REACH, front.y - HEIGHT, REACH * 2.0, HEIGHT + 20.0)


## The push on a person's own wizard on their machine (the group "touchers"): the server's snow
## shoves them every tick it is on them, and their machine asks again for every tick it plays over,
## by the world's clock, which the replay counts on a tick at a time.
func touch(wizard: Wizard) -> void:
	if wizard.is_likeness():
		return  # (the machine that plays them shoves them)
	if seconds < FIRST or _slot < 0:
		return
	var front := _front_at(World.seconds_of(get_tree()) - FIRST - _slot * PERIOD)
	if front != Vector2.INF and _caught(wizard, front):
		wizard.push(Vector2(_way * PUSH, 0.0))


## The ground shakes the screen of anyone near enough: the more the closer.
func _shake(from: Vector2, amount: float) -> void:
	GameCamera.shake_near(get_tree(), from, amount, SHAKE_REACH)


## True over the slope while it rumbles, and along the front of the snow while it runs.
func danger_at(point: Vector2) -> bool:
	var band := _band()
	return absf(point.x - band.x) < band.y


## The stretch that is dangerous now, as (its middle, how far it reaches each way): the slope while
## it rumbles, the front while it runs, and a reach of nothing between slides.
func _band() -> Vector2:
	if seconds < FIRST or _length == 0:
		return Vector2.ZERO
	var start_x := (_from + 0.5) * float(ArenaGen.TILE)
	var into := _into()
	if into < WARNING:
		return Vector2(start_x, RUMBLE_REACH)
	var gone := (into - WARNING) * SPEED
	if gone > _length * float(ArenaGen.TILE):
		return Vector2.ZERO
	return Vector2(start_x + _way * gone, REACH + 60.0)


## Where it is (`Elements.box_of`; the node stays at the world's origin): the snow over the
## dangerous stretch of the slope, and an empty box between slides, when it is nowhere.
func extent() -> Rect2:
	var band := _band()
	if band.y <= 0.0:
		return Rect2()
	var tile := float(ArenaGen.TILE)
	var top := INF
	var bottom := -INF
	for column in range(int((band.x - band.y) / tile), int((band.x + band.y) / tile) + 1):
		var ground := floors[clampi(column, 0, floors.size() - 1)] * tile
		top = minf(top, ground)
		bottom = maxf(bottom, ground)
	return Rect2(band.x - band.y, top - HEIGHT, band.y * 2.0, bottom - top + HEIGHT + 20.0)


## Rewind: nothing it reads changes (its place and reach are fixed).
