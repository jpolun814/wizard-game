class_name Stomp
extends RefCounted

## A giant's stomp: its club comes down in front of it, breaking any stone wall or boulder it
## meets (see MobBlow), hurting every other enemy it meets, and sticking every wizard it catches in
## the ground or throwing them. Reached as `mob.stomp`. (Only "smash" creatures use it.)

const WINDUP := 0.9  # a giant draws its leg back this long before it stomps
const HEIGHT := -50.0  # how high up its club lands, where the noise and the splinters are
const WALL_DAMAGE := 200.0  # a smash breaks a stone wall or a boulder outright
const MOB_DAMAGE := 20  # and hurts any other enemy close to it
const STUCK := 3.0  # the first stomp sticks the player in the ground this long
# the ground the stomp lands on is marked at this many points, from the giant out to its reach
const SPOTS := 8

var mob: Mob


func _init(owner_mob: Mob) -> void:
	mob = owner_mob


## The ground the stomp of a giant standing at `from` lands on: points along the ground in front of
## it, out to as far as its blow reaches.
func _spots(from: Vector2, facing: float) -> Array:
	var out := []
	for i in range(1, SPOTS + 1):
		var x := from.x + facing * mob.reaching.reach() * float(i) / SPOTS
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
		mob.global_position + Vector2(mob.reaching.reach() * mob.facing, HEIGHT))
	query.collision_mask = 1
	var hit := mob.get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var blocker: Object = hit["collider"]
	return blocker.is_in_group("stone_walls") or blocker.is_in_group("rocks")


## Breaks a stone wall or a boulder that the club comes down on: one that the blow meets.
func _break(thing: Node2D, shapes: Array[ConvexPolygonShape2D], at: Transform2D) -> void:
	for shape in shapes:
		if thing.take_blow(shape, at, WALL_DAMAGE):
			return


## What everyone sees and hears of the blow coming down, `from` where the giant stood. The machine
## that drives the giant tells the others when it lands, since a swing they saw begin may have been
## stopped.
func show_landing(from: Vector2, facing: float) -> void:
	var point := from + Vector2(mob.reaching.reach() * facing, HEIGHT)
	Sfx.cue("mob_giant", "rocks", point, -2.0)
	Sfx.cue("mob_giant", "whoosh", point, -6.0)
	Fx.debris(mob.get_parent(), point, Color("#a08060"), 10, 180.0)
	GameCamera.shake_near(mob.get_tree(), from, 0.3, Mob.SHAKE_REACH)
	# The impact shows on every spot the stomp landed on.
	for spot in _spots(from, facing):
		Fx.smoke(mob.get_parent(), spot, Color(0.5, 0.43, 0.34, 0.85), 5, 26.0, 40.0)
		Fx.debris(mob.get_parent(), spot, Color("#8a7058"), 6, 150.0)


## The blow comes down, on whatever it meets.
func land() -> void:
	var tree := mob.get_tree()
	var facing := mob.facing
	var blow := mob.reaching.shape(facing)
	var at := mob.reaching.at(mob.global_position)
	show_landing(mob.global_position, facing)
	if Blows.is_everyones(mob):
		NetSend.near(mob, &"_stomped", mob.global_position, [mob.global_position, facing])
	for group: String in ["walls", "rocks"]:
		for thing: Node2D in tree.get_nodes_in_group(group):
			_break(thing, blow.shapes(), at)
	for other in tree.get_nodes_in_group("mobs"):
		if other != mob and not other.is_dead() and blow.meets(Touching.of(other), at):
			Blows.land(other, MOB_DAMAGE, mob)
	var damage: int = Mob.kinds[mob.kind].damage
	for decoy: Decoy in tree.get_nodes_in_group("decoys"):
		if blow.meets(Touching.of(decoy), at):
			Blows.land(decoy, damage, mob)
	# The first stomp that catches a wizard sticks them in the ground; a stomp that catches them
	# while they are stuck throws them far away and frees them. (Their own machine sees to it,
	# wherever that is: see Blows.)
	for wizard: Wizard in tree.get_nodes_in_group("wizards"):
		if not wizard.dead and blow.meets(Touching.of(wizard), at):
			Blows.land(wizard, damage, mob, "Earth", Vector2(facing * 900.0, -220.0), STUCK)
