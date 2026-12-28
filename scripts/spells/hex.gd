class_name Hex
extends Node2D

## Hex: a pentagram drawn over someone. They are cursed for a while, and take half again as much
## damage from everything.
## It marks whoever is under the star, friend or foe: no spell has a side.

const SECONDS := 30.0
const BONUS := 1.5
const REACH := 70.0  # how close to the star's middle someone must be to be marked

# a pentagram in pixels, made for the game (tools/make_marks.py)
const MARK := preload("res://art/fx/hex_mark.png")

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var bonus := BONUS  # grown with the level in _ready
var target: Node2D  # set by the arena, which finds who is under the star
# who cast it: only the caster sees the curse on the hexed, and only the caster's blows are hexed
# (owner, 2026-12-04)
var caster: Wizard
var _age := 0.0


## The extra damage a body takes from being hexed: 1 if it is not.
## The hex a body is under, if any.
static func on(tree: SceneTree, body: Node) -> Hex:
	for hex: Hex in tree.get_nodes_in_group("hexes"):
		if hex.target == body:
			return hex
	return null


## Every hex on a body is lifted, whoever cast it.
static func lift_all(tree: SceneTree, body: Node) -> void:
	for hex: Hex in tree.get_nodes_in_group("hexes"):
		if hex.target == body:
			ThingNet.end(hex)


## The machine that drives the cursed body says the curse is lifted.
func heard(_what: Array) -> void:
	queue_free()


## The hex on a body that the viewer cast, if any: the only curse a viewer may see on someone else.
static func on_for(tree: SceneTree, body: Node, viewer: Node) -> Hex:
	if viewer == null:
		return null
	for hex: Hex in tree.get_nodes_in_group("hexes"):
		if hex.target == body and is_instance_valid(hex.caster) and hex.caster == viewer:
			return hex
	return null


## Seconds the curse has left.
func left() -> float:
	return maxf(SECONDS - _age, 0.0)


## The damage factor a blow by `by` gets on `body`: BONUS only when the blow comes from the one who
## cast the hex on it. The striker is
## whoever owns the blow (MatchStats.owner_of: a wizard, a spell's caster, a skeleton's master), so
## a blow with no owner gets none.
static func multiplier(tree: SceneTree, body: Node, by: Node) -> float:
	var striker := MatchStats.owner_of(by)
	if striker == null:
		return 1.0
	for hex: Hex in tree.get_nodes_in_group("hexes"):
		if hex.target == body and is_instance_valid(hex.caster) and hex.caster == striker:
			return hex.bonus
	return 1.0


## Whoever is closest to a point, if they are near enough to be under the star.
static func nearest_under(tree: SceneTree, point: Vector2) -> Node2D:
	return SpellTargets.nearest_to(SpellTargets.all(tree), point, REACH)


func _ready() -> void:
	bonus = Spell.grown_for("Hex", "bonus", BONUS, level)
	add_to_group("hexes")
	add_to_group("lasting")
	z_index = 9
	var mark := Sprite2D.new()
	mark.texture = MARK
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# a wizard's status bubble already says they are hexed; a creature has none, so it keeps the star
	mark.visible = not target is Wizard
	add_child(mark)
	Sfx.cue("Hex", "dark_whoosh", global_position, -6.0)
	Fx.burst(get_parent(), global_position, Color("#a070e0"), 12, 100.0, 0.5, true)


func _physics_process(delta: float) -> void:
	_age += delta
	if (not is_instance_valid(target) or _age >= SECONDS or (target is Mob and target.is_dead())
			or (target is Wizard and target.dead) or not is_instance_valid(caster) or caster.dead):
		queue_free()
		return
	# The mark floats above the head, bobbing, and blinks out over its last moments.
	global_position = SpellTargets.center_of(target) + Vector2(0, -52.0 + sin(_age * 3.0) * 3.0)
	modulate.a = clampf((SECONDS - _age) / 1.0, 0.0, 1.0)
	queue_redraw()


## The violet glow behind the star.
func _draw() -> void:
	if not is_instance_valid(target) or target is Wizard:
		return
	var glow := Color(0.65, 0.4, 1.0)
	Fx.draw_glow(self, Vector2.ZERO, 24.0, Color(glow.r, glow.g, glow.b, 0.5))


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age"])
