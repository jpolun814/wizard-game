class_name Stomp
extends RefCounted

## A giant's stomp: its foot comes down in front of it, breaking any stone wall or boulder there,
## hurting every other enemy close by, and sticking the player in the ground or throwing them if
## they are in reach. Reached as `mob.stomp`. (Only a creature of the "smash" kind uses it.)

const WINDUP := 0.9  # a giant draws its leg back this long before it stomps
const REACH := 130.0  # how far in front of it a smash lands
const HEIGHT := -50.0  # and how high up: about where a giant's stomp lands
const WALL_DAMAGE := 200.0  # a smash breaks a stone wall or a boulder outright
const MOB_DAMAGE := 20  # and hurts any other enemy close to it
const STUCK := 3.0  # the first stomp sticks the player in the ground this long
# the ground the stomp lands on is marked at this many points, from the giant out to its reach
const SPOTS := 8

var mob: Mob


func _init(owner_mob: Mob) -> void:
	mob = owner_mob


## The ground the stomp of a giant standing at `from` lands on: points along the ground in front of
## it, out to its reach.
func _spots(from: Vector2, facing: float) -> Array:
	var out := []
	for i in range(1, SPOTS + 1):
		var x := from.x + facing * REACH * float(i) / SPOTS
		out.append(SpellTargets.solid_below(mob.get_world_2d(), Vector2(x, from.y - 60.0)))
	return out


## Shows where the stomp will land: dust rising off the ground at each spot, as the giant draws its
## leg back.
func telegraph() -> void:
	for spot in _spots(mob.global_position, mob.facing):
		Fx.smoke(mob.get_parent(), spot, Color(0.82, 0.74, 0.6, 0.9), 6, 26.0, 40.0)


## True when a stone wall or boulder stands within a smash's reach in front of the giant.
func wall_ahead() -> bool:
	var query := PhysicsRayQueryParameters2D.create(mob.global_position + Vector2(0, HEIGHT),
		mob.global_position + Vector2(REACH * mob.facing, HEIGHT))
	query.collision_mask = 1
	var hit := mob.get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var blocker: Object = hit["collider"]
	return blocker.is_in_group("stone_walls") or blocker.is_in_group("rocks")


## Breaks a stone wall or a boulder anywhere under the stomp, from the giant out to its reach: one
## close to it is in the way as much as one at the far end.
func _break(thing: Node2D) -> void:
	for i in range(1, SPOTS + 1):
		var point := mob.global_position + Vector2(REACH * mob.facing * float(i) / SPOTS, HEIGHT)
		if thing.take_blow_near(point, WALL_DAMAGE):
			return


## True for a body on the ground the stomp covers: in front of the giant, from its feet up to the
## height of a standing player.
func _covers(middle: Vector2) -> bool:
	var rel := middle - mob.global_position
	return (signf(rel.x) == mob.facing and absf(rel.x) < REACH + 40.0 and absf(rel.y) < 120.0)


## What everyone sees and hears of the foot coming down, `from` where the giant stood. The machine
## that drives the giant tells the others when it lands, since a swing they saw begin may have been
## stopped.
func show_landing(from: Vector2, facing: float) -> void:
	var point := from + Vector2(REACH * facing, HEIGHT)
	Sfx.cue("mob_giant", "rocks", point, -2.0)
	Sfx.cue("mob_giant", "whoosh", point, -6.0)
	Fx.debris(mob.get_parent(), point, Color("#a08060"), 10, 180.0)
	GameCamera.shake_near(mob.get_tree(), from, 0.3, Mob.SHAKE_REACH)
	# The impact shows on every spot the stomp landed on.
	for spot in _spots(from, facing):
		Fx.smoke(mob.get_parent(), spot, Color(0.5, 0.43, 0.34, 0.85), 5, 26.0, 40.0)
		Fx.debris(mob.get_parent(), spot, Color("#8a7058"), 6, 150.0)


## The foot comes down. Of the wizards it hurts one: `meant`, whom it was begun at, if they are
## still on the ground it covers, and otherwise the one the giant has its eye on now.
func land(meant: Node2D = null) -> void:
	var tree := mob.get_tree()
	var facing := mob.facing
	var point := mob.global_position + Vector2(REACH * facing, HEIGHT)
	show_landing(mob.global_position, facing)
	if Blows.is_everyones(mob):
		Net.send(mob, &"_stomped", [mob.global_position, facing])
	for group: String in ["walls", "rocks"]:
		for thing: Node2D in tree.get_nodes_in_group(group):
			_break(thing)
	for other in tree.get_nodes_in_group("mobs"):
		if other != mob and not other.is_dead() and other.center().distance_to(point) <= 50.0:
			Blows.land(other, MOB_DAMAGE, mob)
	var damage: int = Mob.kinds[mob.kind].damage
	for decoy: Decoy in tree.get_nodes_in_group("decoys"):
		if _covers(decoy.center()):
			Blows.land(decoy, damage, mob)
	# The first stomp that catches the player sticks them
	# in the ground; a stomp that catches them while they are stuck throws them far away and frees
	# them. (Their own machine sees to it, wherever that is: see Blows.)
	var player: Node2D = mob.player if is_instance_valid(mob.player) else null
	if meant is Wizard and _covers(meant.center()):
		player = meant
	if player and not player.dead and _covers(player.center()):
		Blows.land(player, damage, mob, "", Vector2(facing * 900.0, -220.0), STUCK)
