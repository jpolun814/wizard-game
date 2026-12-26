class_name Bramble
extends FloraSpell

## Bramble: a thicket of thorns that grows along the line you drew, on the ground under it. Whoever
## walks through it is
## nearly stopped and pricked with every step, and cannot jump while caught, but standing still is
## safe. Fire
## burns it away. The world has the same thorns growing over stretches of its floor.

const HOLD_FOR := 0.3  # how long the thorns hold a walker back after the last step in them
const STEP := 0.3     # seconds between one footfall and the next while walking
const DAMAGE := 8     # what each footfall costs
const HEIGHT := 34.0  # how high the thorns stand, which is how high you have to jump
const SPACING := 26.0
const SPRITES := ["bramble_1", "bramble_2", "bramble_3"]

# the drawn line, in world points; set before the thicket enters the tree
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var damage: float = DAMAGE  # grown with the level in _ready
var owed := {}  # per body, the fraction of a footfall still owed (see WholeHits)
var line := PackedVector2Array()
# for a thicket the world grows: the ground it stands on, a point every SPACING, so nothing is
# looked up
var planted_ground := PackedVector2Array()
var _surface: Array[Vector2] = []  # the ground under the thicket, a point every SPACING
var _stride := {}  # body -> seconds since its last footfall in the thorns
var _box := Rect2()


## Whose sounds it makes (see FloraSpell).
func spell_owner() -> String:
	return "Bramble"


func _ready() -> void:
	damage = Spell.grown_for("Bramble", "damage", DAMAGE, level)
	add_to_group("danger")
	add_to_group("touchers")
	var planted := not planted_ground.is_empty()
	if planted:
		_surface.append_array(planted_ground)
	else:
		_grow_along(GestureTemplates.bounds(line))
	var rng := Dice.at(self).branch()
	for i in _surface.size():
		var foot := _surface[i]
		var sprite := Sprite2D.new()
		sprite.texture = load("res://art/props/%s.png" % SPRITES[rng.randi() % SPRITES.size()])
		# its feet stand on the ground
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5 + 2.0)
		sprite.flip_h = rng.randf() < 0.5
		sprite.position = foot
		var behind := _surface[maxi(i - 1, 0)]
		var ahead := _surface[mini(i + 1, _surface.size() - 1)]
		if absf(ahead.x - behind.x) > 1.0:
			# it leans with the slope it grows on, about its feet
			sprite.rotation = clampf(atan2(ahead.y - behind.y, ahead.x - behind.x), -0.8, 0.8)
		sprite.z_index = 1
		add_child(sprite)
		if not planted:
			sprite.scale = Vector2(1.0, 0.05)
			var grow := sprite.create_tween()
			grow.tween_property(sprite, "scale:y", 1.0,
				0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var top := _surface[0].y
	var bottom := top
	for p in _surface:
		top = minf(top, p.y)
		bottom = maxf(bottom, p.y)
	var left := _surface[0].x
	var right := _surface[_surface.size() - 1].x
	_box = Rect2(left - 10.0, top - HEIGHT, right - left + 20.0, bottom - top + HEIGHT + 14.0)
	if not planted:
		Sfx.cue("Bramble", "rustle", _surface[0], -6.0)  # a rustle of leaves


## The ground under the line, a point every SPACING. A thicket whose middle is on a bough runs
## along the wood and ends where it does (see `OpenGround.run`), not dropping to the ground far
## below.
func _grow_along(span: Rect2) -> void:
	var middle := _ground_at(span.get_center())
	if OpenGround.on_wood(get_world_2d(), middle):
		var count := maxi(floori(span.size.x / SPACING) + 1, 2)
		var heights := OpenGround.run(get_world_2d(), middle, span.size.x, count)
		for i in count:
			if not is_nan(heights[i]):
				var x := span.position.x + span.size.x * i / (count - 1)
				_surface.append(Vector2(x, middle.y + heights[i]))
		return
	var x := span.position.x
	while x <= span.end.x:
		_surface.append(_ground_at(Vector2(x, span.get_center().y)))
		x += SPACING


## What standing here does to a wizard's walk (the group "touchers"): a person's machine asks again
## for every tick it plays over, since this node does not run in a replay.
func touch(body: Wizard) -> void:
	if _caught(body):
		body.apply_debuff("tangle", HOLD_FOR)


func _physics_process(delta: float) -> void:
	var caught := []
	for body in SpellTargets.all(get_tree()):
		if not _caught(body):
			continue
		caught.append(body)
		if body is Mob:
			body.apply_slow(0.3)
		elif not body is Wizard:
			touch(body)  # (a wizard's tangle is put on by WizardStep, on every tick: see touch)
		# Only a walker is pricked, once with each footfall; whoever stands still in the thorns is left
		# alone.
		var stands: bool = WizardNet.stands(body) if body is Wizard else body.is_on_floor()
		if absf(body.velocity.x) > 10.0 and stands:
			_stride[body] = _stride.get(body, STEP * 0.5) + delta
			if _stride[body] >= STEP:
				_stride[body] = 0.0
				if not _footfall(body):
					continue
				var whole := WholeHits.take(owed, body, damage)
				# every footfall counts: the wizard's pause after a hit would let some through
				SpellTargets.hurt(body, whole, "Flora", false, false, self, false)
	for body in _stride.keys():
		if not caught.has(body):
			_stride.erase(body)
	_burn(delta, _box)


## One footfall pricks once, however many thickets lie over one another there (owner, 2026-11-25).
## True when this one is not counted yet.
static func _footfall(body: Node) -> bool:
	var now := Engine.get_physics_frames()
	var last: int = body.get_meta(&"thorn_step", -1000)
	if now >= last and now - last < roundi(STEP * Engine.physics_ticks_per_second) - 1:
		return false
	body.set_meta(&"thorn_step", now)
	return true


## True for a walker standing in the thorns: on the ground within the thicket (whatever the slope
## under it), not jumping over it.
func _caught(body: Node2D) -> bool:
	var feet := body.global_position
	if feet.x < _box.position.x or feet.x > _box.end.x:
		return false
	var ground := _surface_at(feet.x)
	return feet.y >= ground - HEIGHT * 0.7 and feet.y <= ground + 14.0


## The ground's height under the thicket at an x position.
func _surface_at(x: float) -> float:
	var best := _surface[0]
	for p in _surface:
		if absf(p.x - x) < absf(best.x - x):
			best = p
	return best.y


func danger_at(point: Vector2) -> bool:
	if point.x < _box.position.x or point.x > _box.end.x:
		return false
	var ground := _surface_at(point.x)
	return point.y >= ground - HEIGHT and point.y <= ground + 14.0


## What going through it does (see Perils).
func peril_at(point: Vector2) -> Dictionary:
	return {"harm": damage / STEP, "still": 0.0, "shared": "thorns",
		"pace": BodyStates.pace("tangled"),
		"jump": BodyStates.jumps("tangled")} if danger_at(point) else {}


func peril_box() -> Rect2:
	return _box.grow(4.0)


## Seconds it takes to go, once what undoes it has got to it.
func goes_in() -> float:
	return burn_seconds


func undone_by() -> Array:
	return Perils.PLANT


## Rewind: nothing it reads changes (its place and reach are fixed).
