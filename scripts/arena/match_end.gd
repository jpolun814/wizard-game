class_name MatchEnd
extends RefCounted

## How a match ends for the person at this machine: falling out of it (and watching the others),
## winning it, the stats that come up, and the epilogue or
## the way back to the waiting room.

# seconds after a match is won, in a game on this machine alone, before the winner is shown putting
# the book back (when the person won, after they have put their stats away)
const EPILOGUE_AFTER := 4.0
const STATS_AFTER := 3.0  # seconds after the person wins before their stats come up on their own
# seconds after a network match is won before everyone is back in the waiting room
const BACK_TO_ROOM := 10.0

var won := false
var win_stats_due := false  # the person has won and their stats have not come up yet
var spectating := false
var stats: StatsScreen  # what is shown when the person falls

var world: World


var _since_count := 0.0
var _watched := 0  # while out of the match: which of the other wizards the camera follows
func _init(owner: World) -> void:
	world = owner


## Out of the match: while other wizards still live the match goes on, and the camera follows one of
## them. Otherwise the run is over.
func on_player_died() -> void:
	if Net.dedicated:
		# nobody is here to watch the others, or to see the stats: the match goes on for the people on
		# other machines
		return
	PerfRecorder.finish(world)
	# (in a network match the person's play is sent to the machine that keeps the game)
	MatchRecorder.finish(world)
	_record_match(world.living().size() + 1)
	_show_stats()
	if world.living().is_empty():
		world.end_run()
		return
	world.caster.set_casting_enabled(false)
	world.player.chant_box.cancel()
	Sfx.cue("match_end", "game_over")
	spectating = true
	if not world.player.watch_asked.is_connected(_watch_next):
		world.player.watch_asked.connect(_watch_next)
	world.player.collision_layer = 0
	world.player.collision_mask = 0
	world.player.gone = true
	world.hud.banner("", "Click to watch another wizard")


## The match goes into the Chronicle, once: where the person came, and what they did.
func _record_match(place: int) -> void:
	if world.state.stats.recorded:
		return
	world.state.stats.recorded = true
	world.state.stats.place = place
	Library.record_match_end(world.state.stats.summary(place, world.rivals.size() + 1, world.state))
	Library.flush()


## The story of the match so far, over the screen: where the person came, and charts of what they
## did.
func _show_stats() -> void:
	if is_instance_valid(stats):
		return
	stats = StatsScreen.new()
	stats.data = world.state.stats
	world.hud.add_child(stats)
	world.hud.keep_menu_on_top()
	world.hud.offer_stats()
	if not world.hud.stats_requested.is_connected(_look_at_stats):
		world.hud.stats_requested.connect(_look_at_stats)
	stats.show_stats(world.state.stats.place, world.rivals.size() + 1, not world.living().is_empty())


## A few seconds after the person wins, their stats come up on their own, and the ending waits for
## them to be put away. (The crystal ball on the screen is
## only for one who has fallen and wants to look again while the match goes on.)
func _show_win_stats() -> void:
	win_stats_due = false
	if world.leaving:
		return
	if not is_instance_valid(stats):
		stats = StatsScreen.new()
		stats.data = world.state.stats
		world.hud.add_child(stats)
	world.hud.move_child(stats, -1)
	world.hud.keep_menu_on_top()
	stats.show_stats(1, world.rivals.size() + 1, false)


## The F1 panel's way to a won match: every other wizard falls, and the match ends as it does when
## the last of them is beaten.
func debug_win() -> void:
	for rival in world.living():
		_beat(rival)


## The F1 panel's way to a lost match: the person falls, as when beaten.
func debug_lose() -> void:
	if not world.player.dead:
		_beat(world.player)


## A wizard falls as a beaten one does, whatever safety it is in: not by a blow, which the safety
## after a hit or after a second chance would turn away. Its own body again first (a beaten bear is
## not the wizard), and no second chance waiting. One another machine plays is that machine's to
## end.
func _beat(wizard: Wizard) -> void:
	if wizard.is_likeness():
		return
	wizard.bear.end()
	wizard.golem.end()
	wizard.ledger.armed = false
	wizard.max_stamina = 0.0
	WizardBody.check_death(wizard)


## The person asks to see their stats again, once the match is over for them.
func _look_at_stats() -> void:
	if not is_instance_valid(stats):
		stats = StatsScreen.new()
		stats.data = world.state.stats
		world.hud.add_child(stats)
	world.hud.move_child(stats, -1)  # over everything else on the layer
	stats.show_stats(world.state.stats.place, world.rivals.size() + 1, not world.living().is_empty())


## The camera goes where the watched wizard is: the body of the world.player, hidden, is moved
## there.
func follow_watched() -> void:
	if not spectating:
		return
	var living := world.living()
	if living.is_empty():
		spectating = false
		world.end_run()  # the last of the world.rivals fell too: nobody is left to watch
		return
	world.player.velocity = Vector2.ZERO
	if Net.server_drives and not Net.watching.is_empty():
		# the server picks whom a fallen person watches, and sends only what that wizard's screen
		# shows: the wizards here that are out of sight are stale, so the view goes where it says
		world.player.global_position = Net.watching[1]
		return
	_watched = _watched % living.size()
	world.player.global_position = living[_watched].global_position


## On the machine that keeps the match: it is decided, and its ending comes in this world. No
## machine goes on to the next one. Each is told who won ("" for nobody).
func decide(winner := "") -> void:
	won = true
	_keep_safe()
	world.stages.stay()
	Net.send(world, &"_stay_here", [winner])


## On a joiner's machine: the host has decided the match, and this wizard won it ("" for nobody).
## The host's word names the winner, and nobody is counted here: who has fallen may reach this
## machine after the word does.
func told_decided(winner: String) -> void:
	if winner != String(world.player.name) or won:
		return
	# (among friends this machine drives its own person, who may have fallen before the word came:
	# the host's word stands)
	if world.player.dead:
		_take_back_the_fall()
	_win()


## The person fell here as the host was naming them the winner: what the fall began is undone, so
## that the match is not also written down as lost, and nothing of it covers the win.
func _take_back_the_fall() -> void:
	spectating = false
	world.hud.hide_game_over()
	if is_instance_valid(stats):
		stats.visible = false  # (the figures of a run that was not lost after all)
	if world.state.stats.recorded:
		Library.take_back_match_end()
		world.state.stats.recorded = false


## Nothing the world still does beats the one who won while the stats are read: not the closing
## walls, a creature or lava. (Whoever drives the winner decides that: their own machine, or the
## host's for a brain, or the dedicated server's.)
func _keep_safe() -> void:
	for winner: Wizard in SpellTargets.standing(world.get_tree()):
		if not winner.is_likeness():
			WizardBody.give_grace(winner, WizardBody.FOR_GOOD)


## The machine that keeps the match counts who is left, and decides it. The others count nobody:
## one that declared a win by its own count did so for a match the host then took on to the next
## world, or that nobody won.
func count_wizards(delta: float) -> void:
	if not Net.is_host():
		return
	_since_count += delta
	# (a world that has given way counts nobody: a match won as it goes dark is won in the next)
	if _since_count < 0.5 or won or world.leaving:
		return
	_since_count = 0.0
	var standing := SpellTargets.standing(world.get_tree())
	var winner := String(standing[0].name) if standing.size() == 1 else ""
	if standing.size() == 1 and standing[0] == world.player and not Net.dedicated:
		_win()
	if standing.size() == 1 and Library.real_match():
		decide(winner)
		var champion: Wizard = standing[0]
		WizardShow.celebrate(champion)  # (a wizard made of parts has a way of winning)
		# the winner is shown putting the book back, on every machine
		world.get_tree().create_timer(EPILOGUE_AFTER, false).timeout.connect(
			epilogue_when_stats_are_away.bind(champion.look)
		)
	elif standing.size() <= 1 and Net.online():
		decide(winner)
		# no winner, or a dedicated server: everyone just goes back to the waiting room
		world.get_tree().create_timer(BACK_TO_ROOM, false).timeout.connect(room_when_stats_are_away)
	elif standing.is_empty() and Library.real_match() and not Net.online():
		decide()
		# no winner, playing alone: the person reads their stats, and then it is the waiting room
		if not (is_instance_valid(stats) and stats.visible):
			_look_at_stats()
		room_when_stats_are_away()


## The person at this machine has won the match: it is written down, and they are told.
func _win() -> void:
	won = true
	_keep_safe()
	world.hud.banner("Last wizard standing", "You win")
	Library.record_win(world.player.ledger.pages.keys(), world.state.current_biome())
	world.state.stats.finish()  # the clock stops where the match was won
	PerfRecorder.finish(world)
	MatchRecorder.finish(world)
	_record_match(1)
	win_stats_due = true
	world.get_tree().create_timer(STATS_AFTER, false).timeout.connect(_show_win_stats)
	Library.flush()
	Sfx.cue("match_end", "chant", world.player.center())


## True while the person at this machine is reading their stats, or has won and is about to.
func _reading_stats() -> bool:
	return win_stats_due or (is_instance_valid(stats) and stats.visible)


## The ending waits while the person is reading their stats, so it never cuts in on them. Every
## machine waits for its own person: the host's word that it is over comes here on the others.
func epilogue_when_stats_are_away(look: String) -> void:
	if _reading_stats():
		world.get_tree().create_timer(0.5, false).timeout.connect(epilogue_when_stats_are_away.bind(look))
		return
	end_with_epilogue(look)


## A match that ends without the epilogue: back to the waiting room once the stats are put away, on
## every machine as above.
func room_when_stats_are_away() -> void:
	if _reading_stats():
		world.get_tree().create_timer(0.5, false).timeout.connect(room_when_stats_are_away)
		return
	back_to_room()


## The match is won: on the host and then on every other machine, the winner is shown putting the
## book back.
func end_with_epilogue(look: String) -> void:
	if not world.is_inside_tree():
		return
	if Net.is_host():
		Net.send(world, &"_end_with_epilogue", [look])
	# (in a game with others the ending plays for everyone)
	if GameSettings.skip_ending() and not Net.online():
		_fade_to_room()  # this machine's world.player would rather not watch it
		return
	_roll_the_epilogue(look)


## The F1 panel's way to the ending: the world.player's own wizard has won.
func go_to_epilogue() -> void:
	if world.leaving:
		return
	_roll_the_epilogue(world.player.look)


## The screen goes black, and the epilogue plays in the waiting room's place.
func _roll_the_epilogue(look: String) -> void:
	world.leaving = true
	MatchHost.leave_network_scene()
	world.state.winner_look = look
	world.state.next_seed = -1
	ScreenFade.to_black(world, 0.8, world.host.go.bind("res://scenes/epilogue.tscn"))


## The end of a network match: everyone is back in the waiting room, for the next one.
func back_to_room() -> void:
	if not world.is_inside_tree():
		return
	if Net.is_host():
		Net.send(world, &"_back_to_room")
	_fade_to_room()


## The screen goes black, and then it is the waiting room again.
func _fade_to_room() -> void:
	MatchHost.leave_network_scene()
	world.state.next_seed = -1
	ScreenFade.to_black(world, 0.8, world.host.go.bind("res://scenes/lab.tscn"))


## The fallen person asked to watch the next wizard.
func _watch_next() -> void:
	_watched += 1


func input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if spectating and click and click.pressed:
		# (a click is the record's `watch_next`: the wizard says so when the tick that has it is taken)
		world.player.keys.ask_to_watch_next()
