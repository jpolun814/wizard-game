class_name SpellCast
extends RefCounted

## One cast, as it reaches the world: which spell, where it was drawn, which way it points, what the
## stroke measured and who cast it. Every spell's recipe
## (see SpellSpawner) is given one of these.

const THRUST := 8.0      # how far past the gem a thrust-out thing starts (`Spell.leaves`)
const IN_THE_WAY := 28.0  # how near the line from body to gem someone's middle is, to be in the way
const PUT_BESIDE := 24.0  # how far to one side a thing is put for the cast to turn its caster to it

var arena: Arena
var spell: String
var targeting: String
var origin: Vector2
var aim: float
var info: Dictionary
var caster: Wizard
## what this cast set to work again that was already in the world (it counts as what the cast made)
var kept: Array[Node] = []
## which of the caster's casts this is, 1 for the first: what a thing it makes is named by, so it is
## said with the cast. Each machine's own count (Wizard.casts_made) leaves out the casts it was not
## there for, or was not told of.
var number := 0
## the caster's name, said with the cast: one made again after its wizard has left has no wizard
var caster_name := ""
## true when this is made again on a machine that came in after the cast (see StandingCasts)
var late := false
## when it is made again, how its things are on the machine that told of it (see StandingCasts)
var states: Array = []
## the spell's level for this caster (1 when no ledger says otherwise: see `SpellSpawner.spawn`)
var level := 1


func _init(in_arena: Arena, spell_name: String, how_aimed: String, where: Vector2, angle: float,
	measured: Dictionary, by: Wizard) -> void:
	arena = in_arena
	spell = spell_name
	targeting = how_aimed
	origin = where
	aim = angle
	info = measured
	caster = by
	if by != null:  # (none while a stroke is only being measured: see ShapeSpells)
		number = info.get("number", by.casts_made + 1)
		caster_name = by.name


## Where the caster's staff gem was when the cast was made, by the machine that made it: every
## machine starts what comes out of the gem there, not at its own copy of the caster (which is a
## little behind or ahead).
func gem() -> Vector2:
	if info.has("gem") or caster == null:  # (none for one made again after its caster left)
		return info.get("gem", origin)
	return WizardStance.launch_tip(caster)


## Which way the caster's body was turned as the cast went off, by the machine that made it (the
## word of the turn itself may not have come to this one yet).
func turned_at_cast() -> float:
	if info.has("turned") or caster == null:
		return float(info.get("turned", 1.0))
	return WizardStance.turned(caster)


## Where what this cast sends starts (see `start_of`).
func start() -> Vector2:
	return start_of(SpellData.spells[spell], caster, aim, gem())


## Where a cast of `spell` by `who`, pointed along `aim`, starts, with the staff's gem at `gem_at`:
## the one answer, for the recipe that makes it and for whoever would know before it is made (an
## AI aiming). With a wall or someone between the middle of the caster's body and the place it
## should leave from (a rival at arm's length), it would start beyond them and pass them by, so it
## starts at the body instead: at its middle, and a wind, which would catch the caster, at its
## edge. `who` is null for one made again after its caster left. `others` is who may be in between,
## as the middles of their bodies: everyone there is, unless the one asking knows of fewer.
static func start_of(spell: Spell, who: Wizard, aim: float, gem_at: Vector2,
	others: Variant = null) -> Vector2:
	var body := who.center() if who != null else gem_at
	var from := gem_at
	var shut_off := body  # where it starts when the way to `from` is not open
	match spell.leaves:
		"body":
			return body
		"mouth":
			return WizardStance.mouth(who)
		"thrust":
			from += Vector2.from_angle(aim) * THRUST
			if not spell.made_of.has("shot"):  # (a shot passes its caster by until it is clear of them)
				shut_off += Vector2.from_angle(aim) * 26.0
		"low":
			from += Vector2(14.0 if cos(aim) >= 0.0 else -14.0, 6.0)
	return from if open_to(who, from, others) else shut_off


## The same asked before the cast is made: from where the gem and the mouth will be as it goes off,
## the body turned as the cast will turn it. `at` is where its shape or place is, which turns the
## caster of a spell that is not pointed, and `pen` is where its stroke will end (see `turns_to`).
static func start_ahead(spell: Spell, who: Wizard, aim: float, others: Variant = null,
	at := Vector2.INF, pen := Vector2.INF) -> Vector2:
	var way := WizardStance.turned_after(who, turns_to(spell, at, aim, who, pen))
	if spell.leaves == "mouth":
		return WizardStance.mouth(who, way)
	return start_of(spell, who, aim, WizardStance.launch_tip(who, way), others)


## Whether it is the way a spell is pointed that turns its caster, and not where it is put.
static func turns_by_aim(targeting: String) -> bool:
	return targeting in ["directional", "pointed", "angled", "cone"]


## Which way a cast turns the body of who casts it, as a sign (0 when it turns it nowhere): where
## it is aimed, or where it is put. What leaves the staff or the mouth goes from the side its stroke
## ended on (`pen`; with none, or one over the body, the side the body is turned), and turns them to
## where it is aimed only when, sent from that side, it would go through their own body; over their
## head or under their feet it goes without that turn. (Turned by every aim, no one could ever hit
## what is straight over them: the staff is held to one side, and would swap sides as it was pointed
## back.)
static func turns_to(spell: Spell, origin: Vector2, aim: float, who: Wizard,
	pen := Vector2.INF) -> float:
	if not turns_by_aim(spell.targeting):
		var gap := origin.x - who.global_position.x
		return signf(gap) if origin.is_finite() and absf(gap) > PUT_BESIDE else 0.0
	var side := signf(cos(aim))
	if not spell.leaves in ["gem", "thrust", "mouth"]:
		return side
	var base := WizardStance.pen_side(who, pen)
	if base == 0.0:
		base = WizardStance.turned(who)
	if side == base:
		return side
	var from := (WizardStance.mouth(who, base) if spell.leaves == "mouth"
		else WizardStance.launch_tip(who, base))
	return side if _through(who, from, aim) else base


## Whether what flies from `from` along `aim` passes through this wizard's own body.
static func _through(who: Wizard, from: Vector2, aim: float) -> bool:
	var path := SegmentShape2D.new()
	path.a = from
	# (long enough to have passed any part of the body)
	path.b = from + Vector2.from_angle(aim) * (from.distance_to(who.center()) + Wizard.BODY_HEIGHT)
	return Touching.of(who).meets(path, Transform2D.IDENTITY)


## Where what leaves the gem starts: the gem, or the middle of the body when that is shut off. Also
## for what goes on pouring from the staff after the cast: `gem_at` is where its gem is now.
static func start_from(who: Wizard, gem_at: Vector2, others: Variant = null) -> Vector2:
	return gem_at if open_to(who, gem_at, others) else who.center()


## Whether nothing stands between the middle of a wizard's body and a point: no wall, and no one
## (someone at their back is not between). See `start_of` for `others`.
static func open_to(who: Wizard, point: Vector2, others: Variant = null) -> bool:
	if who == null:  # (made again after its caster left: nothing of theirs stands between)
		return true
	var body := who.center()
	var query := PhysicsRayQueryParameters2D.create(body, point)
	query.collision_mask = 1
	if not who.get_world_2d().direct_space_state.intersect_ray(query).is_empty():
		return false
	if others == null:
		others = SpellTargets.all(who.get_tree()).filter(
			func(other: Node2D) -> bool: return other != who).map(SpellTargets.center_of)
	for middle: Vector2 in others:
		if (middle - body).dot(point - body) < 0.0:
			continue
		if Geometry2D.get_closest_point_to_segment(middle, body,
			point).distance_to(middle) < IN_THE_WAY:
			return false
	return true


## The name a thing this cast makes has on every machine, so that they can tell each other of it.
func named(kind: String) -> String:
	return "%s_%s_%d" % [kind, caster_name, number]


## A value its first thing is said to have, when the cast is made again for one who came in late,
## for a recipe that needs it before the thing is made; `otherwise` for a cast being made now.
func told(field: String, otherwise: Variant) -> Variant:
	return otherwise if states.is_empty() else states[0]["values"].get(field, otherwise)


## Whether it leaves the caster along the stroke (see Spell.DIRECTIONAL).
func is_directional() -> bool:
	return Spell.DIRECTIONAL.has(targeting)


## The line that was drawn, for the spells that follow it.
func line() -> PackedVector2Array:
	return info.get("line", PackedVector2Array())


## The middle of the line that was drawn.
func center() -> Vector2:
	return middle_of(line())


static func middle_of(points: PackedVector2Array) -> Vector2:
	var out := Vector2.ZERO
	for p in points:
		out += p / points.size()
	return out


## Which way along the ground the stroke points: 1 for right, -1 for left.
func side() -> float:
	return 1.0 if cos(aim) >= 0.0 else -1.0


## Puts what the spell made into the world.
## Adds a node a recipe made for this cast. A node that declares `level` is given the cast's level
## first, so it can read its grown numbers in `_ready` (it is not yet in the tree); one that
## declares `late` is told the same way that it is made again.
func add(node: Node) -> void:
	if "level" in node:
		node.set("level", level)
	if "late" in node:  # (one made again for a latecomer starts nothing that is heard or felt)
		node.set("late", late)
	arena.add_child(node)


## A number this spell grows with its level, from its base (see `Spell.grown`).
func grown(key: String, base: float) -> float:
	return SpellData.spells[spell].grown(key, base, level)


## A whole-number count this spell grows with its level (see `Spell.grown_int`).
func grown_int(key: String, base: int) -> int:
	return SpellData.spells[spell].grown_int(key, base, level)
