class_name Hailstorm
extends SpellEffect

## Hailstorm: a storm cloud along the drawn line from which stones of ice fall, one at a time, for a
## short while. A stone stops at the first ground or
## platform it meets, so a roof is shelter. A short violent volley, where a Blizzard lingers.

const SECONDS := 4.5
const EVERY := 0.07           # seconds between two stones
const CLOUDS := [preload("res://art/props/cloud_storm_big.png"),
	preload("res://art/props/cloud_storm_small_1.png"),
	preload("res://art/props/cloud_storm_small_2.png")]
const STEP := 8.0             # where the stones stop is measured in columns a stone wide
const THIN := 0.8              # seconds the wind takes to thin the cloud away

# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var dice: RandomNumberGenerator
# the cloud's line, from where it was drawn: its two ends, in the world
var line := PackedVector2Array()
# where its dice have got to: a copy made late throws on from there, not from the cast's seed
var _dice_state: int:
	get:
		return dice.state
	set(value):
		dice.state = value
var _harm := 0.0  # what each stone deals, grown with the level in _begin
var _left := 0.0
var _right := 0.0
var _y := 0.0
var _floors := PackedFloat32Array()  # for each column, the height at which a stone stops
var _ground: Terrain  # the world's rock, where it has any
# counts down from THIN once the wind has taken it: a clock, so a latecomer is told how far it is
var _thinning := -1.0
# what every stone of this storm hits as: not the storm itself, which its last stones outlive
var _stones := RefCounted.new()

func _begin(_origin: Vector2, _aim_angle: float) -> void:
	_harm = grown("harm", HailStone.HARM)
	add_to_group("clouds")
	add_to_group("danger")
	_life = SECONDS
	_left = minf(line[0].x, line[line.size() - 1].x)
	_right = maxf(line[0].x, line[line.size() - 1].x)
	_y = (line[0].y + line[line.size() - 1].y) * 0.5
	global_position = Vector2(_left, _y)
	_measure_floors()
	Sfx.cue("Hailstorm", "barrage", Vector2((_left + _right) * 0.5, _y), -10.0)


func _act(delta: float) -> void:
	if _thinning >= 0.0:
		_thinning = maxf(_thinning - delta, 0.0)
		modulate.a = _thinning / THIN
		if _thinning == 0.0:
			queue_free()
	_tick -= delta
	while _tick <= 0.0:
		_tick += EVERY
		var stone := HailStone.new()
		stone.caster = SpellTargets.still_here(caster)
		stone.harm = _harm
		stone.owed = owed
		stone.cast_source = _stones
		get_parent().add_child(stone)
		stone.global_position = Vector2(dice.randf_range(_left, _right), _y + 8.0)


## Where the stones of each column stop: at the first ground or platform under where they start, or
## where they are gone. Looked at once, as the cloud is made: a storm is short, and the places are
## asked about by the thousand.
func _measure_floors() -> void:
	_floors.clear()
	_ground = get_tree().get_first_node_in_group("terrain") as Terrain
	for column in maxi(ceili((_right - _left) / STEP), 1):
		var x := minf(_left + (column + 0.5) * STEP, _right)
		_floors.append(SpellTargets.ground_below(get_world_2d(), Vector2(x, _y + 8.0),
			HailStone.FALL_SPEED * HailStone.LIFE).y)


## True where the stones fall: under the cloud, down to where they stop. A point just in the rock
## they stop on counts too: on a slope between two tiles, those who walk by the tiles (a brain, a
## Bloodhound) ask of a point that lies a little in the ground.
func danger_at(point: Vector2) -> bool:
	if point.x < _left or point.x > _right or point.y < _y - 10.0 or is_queued_for_deletion():
		return false
	var stop := _floors[clampi(int((point.x - _left) / STEP), 0, _floors.size() - 1)]
	return point.y <= stop or (point.y <= stop + ArenaGen.TILE and _ground != null
			and _ground.solid_at(point))


## Where it harms (`Elements.harm_box`): under the cloud, down to the lowest place its stones
## reach. (Where the cloud itself hangs is its `span`.)
func peril_box() -> Rect2:
	var low := _y - 10.0
	for stop in _floors:
		low = maxf(low, stop)
	return Rect2(_left, _y - 10.0, _right - _left, low - (_y - 10.0))


func span() -> Vector2:
	return Vector2(_left, _right)


## The wind of a tornado or a gust thins the cloud away.
func dissipate() -> void:
	if _thinning < 0.0:
		_thinning = THIN


func _draw() -> void:
	var fade := clampf(minf(_age / 0.3, (_life - _age) / 0.6), 0.0, 1.0)
	var x := -10.0
	var i := 0
	var width := _right - _left
	while x < width + 10.0:
		var cloud: Texture2D = CLOUDS[i % CLOUDS.size()]
		var bob := roundf(sin(_age * 1.1 + i) * 2.0)
		var at := Vector2(x, -cloud.get_height() * 0.6 + bob)
		# the dark underside
		draw_texture(cloud, at + Vector2(3.0, 7.0), Color(0.2, 0.24, 0.34, 0.85 * fade))
		draw_texture(cloud, at, Color(0.55, 0.6, 0.74, fade))
		x += cloud.get_width() * 0.7
		i += 1


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_thinning", "_dice_state"])
