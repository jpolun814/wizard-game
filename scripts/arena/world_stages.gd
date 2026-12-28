class_name WorldStages
extends RefCounted

## A world gives way to the next: the portal in the sky grows unstable, warns, pulls everyone toward
## it and gives way, and the match goes on in a world
## that is smaller. The clock is the host's in a network game.

const TIME_SYNC_EVERY := 0.2  # seconds between host stage_time broadcasts

var tear: Node2D  # the portal giving way, while it does
var pulling := false

var world: World

var _in := -1.0  # seconds until the portal gives way, once it has begun to
var _stays := false  # the match was decided in this world: it gives way to no other
var _time_sent := TIME_SYNC_EVERY  # sends right away on the first host tick


func _init(owner: World) -> void:
	world = owner


## Counts down to the collapse of the portal: the warning, the shaking, and then the new world.
func watch(delta: float) -> void:
	var seconds: float = world.state.plan()["seconds"] * world.state.hurry
	# (a server's own wizard may fall, and the clock goes on for the people on other machines)
	if world.player.dead and not world.match_end.spectating and not Net.dedicated:
		return
	world.stage_time += delta
	# keep drifting scenery (sky pages and familiar bells) and weather synced to the host's clock
	if Net.online() and Net.is_host():
		_time_sent += delta
		if _time_sent >= TIME_SYNC_EVERY:
			_time_sent = 0.0
			Net.send(world, &"_sync_stage_time", [world.stage_time])
	# the last world, or the one the match was decided in: its clock runs (the portals and the weather
	# go by it), but it stays
	if seconds <= 0.0 or _stays:
		return
	# in a network game the host's clock is the one that counts
	if _in < 0.0 and world.stage_time >= seconds - MatchState.WARNING and Net.is_host():
		begin()
		Net.send(world, &"_begin_collapse")
	if _in < 0.0:
		return
	# (it stands at nothing on a joiner's machine that has counted ahead of the host's)
	_in = maxf(_in - delta, 0.0)
	GameCamera.shake_scene(world.get_tree(), 0.03 + 0.06 * (1.0 - _in / MatchState.WARNING))
	if not pulling and _in <= World.PortalCollapse.PULL:
		pulling = true
		tear.pull(SpellTargets.wizards(world.get_tree()))  # everyone still standing
	# Only the host's count sends anyone on: a machine that went by its own could be gone from a world
	# the match is then decided in.
	if _in <= 0.0 and not world.leaving and Net.is_host():
		Net.send(world, &"_give_way")
		collapse()


## True once the world is shaking: the warning anyone standing in it has.
func collapsing() -> bool:
	return _in >= 0.0


## Seconds until the world gives way, once everyone has been warned; INF before.
func seconds_left() -> float:
	return _in if _in >= 0.0 else INF


## The warning: the portal is growing unstable, and gives way in a little while.
func begin() -> void:
	if _in >= 0.0:
		return
	_in = MatchState.WARNING
	world.hud.banner("The portal is growing unstable")
	Sfx.cue("world_stages", "thunder", world.player.center(), -4.0)
	tear = World.PortalCollapse.new()
	# high in the middle of the world
	tear.position = Vector2(world.gen.world_size.x * World.TILE * 0.5, 8.0 * World.TILE)
	world.add_child(tear)


## The match has been decided in this world, so the ending comes here and not in another: the portal
## does not give way, and one that had begun to closes. The host tells every machine (see
## MatchEnd.decide).
func stay() -> void:
	_stays = true
	if _in < 0.0:
		return
	_in = -1.0
	pulling = false
	tear.let_go()


## The portal gives way: everyone who is left is thrown into the next world, smaller than this one.
## For the F1 panel: leaves for a world of the match now, as the collapse would (the one stood in
## too: it is built again).
func go_to_stage(at: int) -> void:
	if world.leaving:
		return
	world.state.stage = at - 1  # the collapse moves on to the next
	collapse()


## For the F1 panel: leaves for a world of any biome now, whether or not this match's seed would
## deal it, keeping this world's place in the match.
func go_to_biome(biome: String) -> void:
	if world.leaving:
		return
	go_to_stage(world.state.stage)
	world.state.forced_biome = biome


func collapse() -> void:
	if world.leaving:
		return
	world.leaving = true
	var state: Array[Dictionary] = []
	for wizard in world.seats:
		if is_instance_valid(wizard):
			wizard.bear.end()  # the bear does not travel: the wizard's own stamina is what is carried on
			wizard.golem.end()
		if wizard == world.player:
			state.append({"alive": not world.player.dead, "max": world.player.max_stamina,
				"stamina": world.player.stamina})
		elif is_instance_valid(wizard) and not wizard.dead:
			state.append({"alive": true, "max": wizard.max_stamina, "stamina": wizard.stamina})
		else:
			state.append({"alive": false})
	world.state.snails = InvincibleSnail.carry_on(world)
	world.state.next_seed = world.state.advance(world.ledgers, state, Incantation.seed_count())
	MatchHost.leave_network_scene()
	Sfx.cue("world_stages", "portal_enter", world.player.center(), -2.0)
	ScreenFade.to_black(world, 0.7, func() -> void:
		world.host.go(Loading.SCREEN))
