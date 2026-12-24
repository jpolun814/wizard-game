class_name Gust
extends SpellEffect

## A blast of wind along the stroke. It carries light things: shots are turned along it, smoke and
## spores are blown clear,
## and wizards and creatures are shoved sideways (never up: only Push lifts). A giant does not move.

# the gust's own term and its size, read at this gust's level in _begin (a level grows its speed)
var wind: Dictionary = {}
var life := 0.0
var length := 0.0
var width := 0.0
# how far behind its start it blows: it starts out from the caster's body when someone is in the way
# (see SpellSpawner), and then reaches back to them. Set before setup.
var back := 0.0

var _aim := Vector2.RIGHT
var _turned := {}  # shots already turned, so each is sent along once
var _streaks: Array[AnimatedSprite2D] = []


func _begin(origin: Vector2, aim_angle: float) -> void:
	wind = Motion.of_level("Gust", "throw", level)
	life = float(wind["for"])
	length = float(wind["long"])
	width = float(wind["wide"])
	add_to_group("winds")  # moving air, to everything that is scattered or blown by it
	_life = life
	_aim = Vector2.from_angle(aim_angle)
	rotation = aim_angle
	var rect := RectangleShape2D.new()
	rect.size = Vector2(back + length, width)
	_add_shape(rect, Vector2((length - back) * 0.5, 0))
	collision_mask = 7  # shots, enemies and the wizard
	# Streaks of wind racing along the gust, from the pixel-art wind.
	for i in 5:
		var streak := PixelFx.sprite("wind_bolt", 14.0)
		# every air spell is the same pale wind
		streak.modulate = Color(SpellData.SCHOOL_COLORS["Air"], 0.85)
		streak.position = Vector2(0, (i - 2) * width * 0.2)
		streak.frame = i
		add_child(streak)
		_streaks.append(streak)
	Sfx.cue("Gust", "whoosh", origin, -4.0)


func _act(delta: float) -> void:
	for i in _streaks.size():
		var x := fmod(_age * 700.0 + i * length * 0.37, length)
		_streaks[i].position.x = x
		_streaks[i].modulate.a = 0.85 * _fade()
	# (every shot there is, asked where it is: some are bodies, or have no shape for an area to meet)
	for shot: Node2D in get_tree().get_nodes_in_group("shots"):
		if not _turned.has(shot) and _reaches(shot.global_position):
			_turned[shot] = true
			shot.reflect(_aim)
	for body in get_overlapping_bodies():
		_blow(body, delta)
	for item in get_tree().get_nodes_in_group("items"):
		if _reaches(item.global_position):
			item.knock(Motion.thrown(wind, _aim, "things"))


## Shoves one body along the wind. Only sideways: whatever way the stroke points, the push is
## horizontal.
func _blow(body: Node2D, _delta: float) -> void:
	if not SpellTargets.affects(body):
		return
	# (reaching back to the caster, it takes neither them nor anyone behind them)
	if back > 0.0 and (body == SpellTargets.still_here(caster)
			or to_local(SpellTargets.center_of(body)).x < -back - 0.5):
		return
	var along := Vector2(_aim.x, 0.0)
	if body is Mob:
		if Mob.kinds[body.kind].effect != "smash":  # (a giant does not move)
			body.knock_back(Motion.thrown(wind, along, "creatures"))
	else:
		body.push(Motion.thrown(wind, along))


## True when a point lies in the gust's path.
## Whether the wind blows at a point (Elements: wind thins clouds away and puts small flames out,
## whatever the wind is).
func blows_at(point: Vector2) -> bool:
	return _reaches(point)


func _reaches(point: Vector2) -> bool:
	var local := to_local(point)
	var behind := back + 0.5 if back > 0.0 else 20.0
	return local.x >= -behind and local.x <= length and absf(local.y) <= width * 0.5 + 20.0
