class_name MobPrey
extends RefCounted

## Who a creature is after, and whether it can get at them or make them out. Reached as `mob.prey`.
## One that roams or guards looks round for itself (`pick`); any other is after the `player` it was
## given.

const DECOY_NOTICE := 520.0  # a decoy this close is noticed, and attacked instead of the player

var mob: Mob
var _foe: Mob  # a dead another wizard raised, which it has picked to fight
var _time := 0.0  # until it looks round again


func _init(owner_mob: Mob) -> void:
	mob = owner_mob


## A roamer goes after the nearest wizard who is still standing, whoever's they are (looked for a
## few times a second).
func pick(delta: float) -> void:
	_time -= delta
	if _time > 0.0:
		return
	_time = 0.4
	mob.player = null
	_foe = null
	var nearest := INF
	for wizard: Wizard in mob.get_tree().get_nodes_in_group("wizards"):
		var gap := wizard.global_position.distance_squared_to(mob.global_position)
		if wizard != mob.master and not wizard.dead and WizardStatus.is_seen_by(wizard,
			null) and gap < nearest:
			nearest = gap
			mob.player = wizard
	if mob.master == null:
		return
	# The dead another wizard raised are fought too, whichever is nearer.
	var foe_gap := minf(nearest, Mob.ROAM_NOTICE * Mob.ROAM_NOTICE)
	for other: Mob in mob.get_tree().get_nodes_in_group("mobs"):
		if (other.master == null or other.master == mob.master or other.is_dead()
				or other.spawn_left > 0.0):
			continue
		var gap := other.global_position.distance_squared_to(mob.global_position)
		if gap < foe_gap and can_reach(other):
			foe_gap = gap
			_foe = other


## Who it is after now: a raised one it fights, or a decoy it has noticed, otherwise the player.
## Null when there is no one.
func target() -> Node2D:
	if is_instance_valid(_foe) and not _foe.is_dead():
		return _foe
	# (no farther off than it notices anyone, or it would pick one and then take no notice of it)
	var decoy := Decoy.nearest(mob.get_tree(), mob.center(),
		minf(DECOY_NOTICE, Mob.GUARD_NOTICE) if mob.guards else DECOY_NOTICE)
	if decoy != null and can_reach(decoy):
		return decoy
	var player := mob.player
	# (a wizard who left the game a moment ago is a freed node, until the next look round)
	if not is_instance_valid(player):
		return null
	# one that does not look round for its prey is after `player` whatever became of them, so it
	# asks here: the fallen are no one's mark, and the faded are not seen
	if player is Wizard and (player.dead or not WizardStatus.is_seen_by(player, null)):
		return null
	return player


## True when nothing solid stands between the creature and a target.
func can_reach(at: Node2D) -> bool:
	var query := PhysicsRayQueryParameters2D.create(mob.center(), at.center())
	query.collision_mask = 1  # terrain only; platforms do not block
	return mob.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## True when it can see a target: no stone in the way, and no smoke or darkness either.
func sees(at: Node2D) -> bool:
	return can_reach(at) and not SpellTargets.sight_blocked(mob.get_tree(), mob.center(),
		at.center(), mob)
