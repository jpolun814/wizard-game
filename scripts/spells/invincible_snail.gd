class_name InvincibleSnail
extends CharacterBody2D

## Immortal Snail: a ring with a level line out of it, drawn over someone. A snail crawls after
## them, very slowly, and never stops. Whatever it touches dies at once, and
## nothing harms it. It is stopped only by the world: a wall in its way, a pit it falls into, a gap
## it cannot cross, or the one it hunts falling, which makes it fade away.
## It goes with its quarry from world to world (see `carry_on` and `arrive`), appearing near the
## middle of the new one, clear of every starting wizard.

const SPEED := 50.0  # a sixth of a wizard's walking pace (300)
# its picture, shell, neck and slime (art/mobs/snail), and how far under its middle that lies:
# what a wizard's hitbox must meet to be touched. It crawls on a smaller body (see _ready).
const PICTURE := Vector2(22.0, 13.0)
const PICTURE_LOW := 1.5
const REACH := 70.0  # how close to the ring's middle someone must be to be the one hunted
const DANGER := 48.0
const ARRIVE_CLEAR := 160.0  # minimum gap from any starting wizard when arriving in a new world
const SHOVE_DRAG := 1500.0  # how fast a shove dies away, px/s each second
const FRAMES := [preload("res://art/mobs/snail/frame_0.png"),
	preload("res://art/mobs/snail/frame_1.png"), preload("res://art/mobs/snail/frame_2.png"),
	preload("res://art/mobs/snail/frame_3.png")]
const SLIME := Color("#9ab4a6")
const FADE := 0.6  # seconds it takes to fade once it has lost the one it was after

var caster: Wizard
var target: Wizard  # the one it hunts
var flies := false  # in a world with no ground it drifts through the air toward them
var _sprite: AnimatedSprite2D
# counts down from FADE once it is going: a clock, so a latecomer is told how far it is
var _fading := -1.0
var _shove := Vector2.ZERO  # a push (the Push spell's) carries it along, and dies away
var _touch := RectangleShape2D.new()
var _feeler: Area2D  # carries `_touch`, where the picture is


## Whoever is under the ring: the wizard nearest its middle, if near enough (a snail hunts wizards,
## not creatures, and never the one who conjures it: it is
## drawn over someone else).
static func nearest_under(tree: SceneTree, point: Vector2, radius := 0.0,
	caster: Wizard = null) -> Wizard:
	var others := SpellTargets.wizards(tree).filter(func(w: Node) -> bool: return w != caster)
	return SpellTargets.nearest_to(others, point, maxf(REACH, radius * 1.2)) as Wizard


## Puts a snail on the ground at a place, hunting a wizard. A caster has one at a time: a new one
## replaces the old. `called` is its name, the same on every machine (see ThingNet).
static func conjure(parent: Node, at: Vector2, hunted: Wizard, by: Wizard,
	called: String, quiet := false) -> InvincibleSnail:
	if by != null:
		for old: InvincibleSnail in parent.get_tree().get_nodes_in_group("snails"):
			if old.caster == by:
				old.queue_free()
	var snail := InvincibleSnail.new()
	snail.caster = by
	snail.target = hunted
	snail.name = called
	snail.set_multiplayer_authority(hunted.get_multiplayer_authority())
	snail.flies = (parent as Arena).state.plan()["biome"] == "sky"
	snail.position = at
	parent.add_child(snail)
	if not quiet:
		Sfx.cue("Immortal Snail", "summon", at, -4.0)
	Fx.burst(parent, at, SpellData.SCHOOL_COLORS["Blood"], 10, 80.0, 0.5, true)
	return snail


## What is carried on when a world gives way: each snail's quarry, by seat.
static func carry_on(world: World) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for snail: InvincibleSnail in world.get_tree().get_nodes_in_group("snails"):
		var seat := world.seats.find(snail.target)
		if seat >= 0 and SpellTargets.affects(snail.target):
			out.append({"seat": seat, "by": world.seats.find(MatchStats.owner_of(snail))})
	return out


## In the new world of a match: every snail that was crawling arrives near the middle of it,
## stepping to the nearest column clear of every starting wizard so none is touched on arrival.
static func arrive(world: World) -> void:
	var floors: PackedInt32Array = world.graph.surface["floor"]
	var sky: bool = world.state.plan()["biome"] == "sky"
	var brought := {}  # how many so far, for each seat
	for each: Dictionary in world.state.snails:
		var seat: int = each["seat"]
		brought[seat] = brought.get(seat, 0) + 1
		var hunted: Wizard = (world.seats[seat]
			if seat >= 0 and seat < world.seats.size() else null)
		if hunted == null or not SpellTargets.affects(hunted):
			continue
		var at := _arrive_spot(world, hunted, sky, floors)
		# (named for its quarry: a machine that was not told of every snail has fewer to bring, and must
		# not take one for another)
		var snail := conjure(world, at, hunted, null, "Snail_brought_%d_%d" % [seat, brought[seat]],
			true)
		var by: int = each["by"]
		if by >= 0 and by < world.seats.size() and is_instance_valid(world.seats[by]):
			# whose it still is, for the count of what they do (see MatchStats.owner_of); not its
			# `caster`, which is what lets a new cast take its place
			snail.set_meta("caster", world.seats[by])
	world.state.snails = []


static func _arrive_spot(world: World, hunted: Wizard, sky: bool,
	floors: PackedInt32Array) -> Vector2:
	var tile := float(World.TILE)
	var mid := int(world.gen.world_size.x * 0.5)
	var low := SurfaceGen.MARGIN
	var high := maxi(low, int(world.gen.world_size.x) - 1 - SurfaceGen.MARGIN)
	var living: Array[Wizard] = []
	for seat: Wizard in world.seats:
		if seat != null and SpellTargets.affects(seat):
			living.append(seat)
	var best_spot := _spot_at(mid, hunted, sky, floors, tile)
	var best_gap := -1.0
	var max_step := maxi(mid - low, high - mid)
	for step: int in range(max_step + 1):
		var candidates: Array[int] = [mid]
		if step > 0:
			candidates = [mid + step, mid - step]
		for col: int in candidates:
			if col < low or col > high:
				continue
			var spot := _spot_at(col, hunted, sky, floors, tile)
			var gap := _nearest_wizard_gap(spot, living)
			if gap >= ARRIVE_CLEAR:
				return spot
			if gap > best_gap:
				best_gap = gap
				best_spot = spot
	return best_spot


static func _spot_at(column: int, hunted: Wizard, sky: bool,
	floors: PackedInt32Array, tile: float) -> Vector2:
	var y := hunted.global_position.y if sky else float(
		floors[clampi(column, 0, floors.size() - 1)]) * tile - 24.0
	return Vector2((column + 0.5) * tile, y)


static func _nearest_wizard_gap(spot: Vector2, living: Array[Wizard]) -> float:
	var gap := INF
	for wizard: Wizard in living:
		gap = minf(gap, spot.distance_to(SpellTargets.center_of(wizard)))
	return gap


## What an AI wizard that sees it keeps of it (`Sighting`): who sent it and whom it hunts.
func sight_facts() -> Dictionary:
	return {"caster": caster, "target": target}


func _ready() -> void:
	add_to_group("snails")
	add_to_group("danger")
	z_index = 8
	collision_layer = 0
	collision_mask = 1 | 16
	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = 5.0
	capsule.height = 14.0
	shape.shape = capsule
	add_child(shape)
	_touch.size = PICTURE
	_feeler = ShapeView.area(_touch)
	_feeler.position.y = PICTURE_LOW
	add_child(_feeler)
	var frames := SpriteFrames.new()
	frames.add_animation("crawl")
	frames.set_animation_speed("crawl", 3.0)
	for texture: Texture2D in FRAMES:
		frames.add_frame("crawl", texture)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.play("crawl")
	add_child(_sprite)


## The AI wizards keep clear of it.
func danger_at(point: Vector2) -> bool:
	return (point.distance_to(global_position) < DANGER
		or SupposedWizard.would_touch(_touch, _feeler.global_transform, point))


func _physics_process(delta: float) -> void:
	if _fading >= 0.0:
		_fading = maxf(_fading - delta, 0.0)
		modulate.a = _fading / FADE
		if _fading == 0.0:
			queue_free()
		return
	if not is_instance_valid(target) or not SpellTargets.affects(target):
		_vanish()
		return
	var goal := SpellTargets.center_of(target)
	var toward := signf(goal.x - global_position.x)
	if toward != 0.0:
		_sprite.flip_h = toward < 0.0  # the picture faces right
	_shove = _shove.move_toward(Vector2.ZERO, SHOVE_DRAG * delta)
	if flies:
		velocity = (goal - global_position).limit_length(SPEED) + _shove
	else:
		velocity.x = (toward * SPEED if absf(goal.x - global_position.x) > 4.0 else 0.0) + _shove.x
		velocity.y += float(ProjectSettings.get_setting("physics/2d/default_gravity")) * delta
		if _shove.y != 0.0:
			velocity.y = _shove.y  # thrown up: gravity takes it from here
			_shove.y = 0.0
	move_and_slide()
	# a touch is the end of anyone, whoever conjured it too; only a veil that is still up negates it,
	# for a moment
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if Touching.touches(_touch, _feeler.global_transform, wizard):
			var stats := MatchStats.of(wizard)
			if MatchStats.owner_of(self) != null:
				stats.strike(self, SpellData.spells["Immortal Snail"].school)
			wizard.take_damage(99999, true, false, hit_source(), self)
			stats.strike(null)  # (a blow that was turned away is no longer waiting)


## Its touch is a blow of its own, which no other blow's safety holds off (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## A shove of air (Push) sends it flying, though nothing else harms or moves it.
func push(by: Vector2) -> void:
	_shove = by


## It loses the one it was after (they have washed it away, says the machine that drives them) and
## fades.
func heard(_what: Array) -> void:
	if _fading < 0.0:
		_vanish()


func _vanish() -> void:
	_fading = FADE
	Fx.burst(get_parent(), global_position, SLIME, 8, 60.0, 0.5, false)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_fading", "velocity"])
