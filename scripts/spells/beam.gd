class_name Beam
extends RefCounted

## What a straight strike out of the staff reaches (Eldritch Blast's beam, Jolt's bolt): a band from
## the staff to where the first stone stops it, as thick as the solid part of its picture. It
## strikes the first body it meets, and that is where it ends, picture and all.

const EXACT := 1.0  # how closely the place it meets a body is found

# (made when first asked for and kept, as Touching's circle is)
static var _band: RectangleShape2D

var tip: Vector2       # where it ends
var struck: Node2D     # the body it met there, or null


## The strike of `spell`, out from where it stands. The caster (null when they have left the world)
## is never struck, and nor is whoever stands at their back over where the beam starts.
static func from(spell: Node2D, way: Vector2, reach: float, thick: float, caster: Wizard) -> Beam:
	var start := spell.global_position
	var out := Beam.new()
	var length := to_stone(spell.get_world_2d(), start, way, reach)
	for body: Node2D in SpellTargets.all(spell.get_tree()):
		if body == caster:
			continue
		var hitbox := Touching.of(body)
		# a longer band touches all that a shorter one does: what this one misses is not nearer
		if not _meets(hitbox, start, way, length, thick):
			continue
		if (caster != null and _meets(hitbox, start, way, EXACT, thick)
				and (SpellTargets.center_of(body) - start).dot(way) < 0.0
				and (SpellTargets.center_of(body) - caster.center()).dot(way) < 0.0):
			continue
		var short := 0.0
		while length - short >= EXACT:
			var middle := (short + length) * 0.5
			if _meets(hitbox, start, way, middle, thick):
				length = middle
			else:
				short = middle
		out.struck = body
	out.tip = start + way * length
	return out


## How far along a line the ground or a wall stops it, or its whole reach.
static func to_stone(world: World2D, from: Vector2, way: Vector2, reach: float) -> float:
	var query := PhysicsRayQueryParameters2D.create(from, from + way * reach)
	query.collision_mask = 1  # ground and stone
	var hit := world.direct_space_state.intersect_ray(query)
	return from.distance_to(hit["position"]) if not hit.is_empty() else reach


static func _meets(hitbox: Touching, from: Vector2, way: Vector2, length: float,
	thick: float) -> bool:
	if _band == null:
		_band = RectangleShape2D.new()
	_band.size = Vector2(length, thick)
	return hitbox.meets(_band, Transform2D(way.angle(), from + way * length * 0.5))
