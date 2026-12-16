extends GdUnitTestSuite
## Layer: scene. What a person's machine does with what the dedicated server tells it of the wizards it cannot see (Interest, Stage 4 of
## docs/handoff/29_authoritative_server.md), in a real world: a rival that falls where this machine is told nothing of it still counts, so the match is
## won when the last of them has fallen out of sight; and when the person's own wizard falls, the fall is shown here once (the server's word is all there
## is) and the screen follows the wizard the server gives the view of, not the stale copies of the ones out of sight.
## The machine is made a person's machine by handing its own `_receive_snapshot` the packets the server would send; the world is the offline one, so the
## wizards are given the synchronizer node the server's wizards have (Interest tells wizards of a network game by it).
## Stays on a real world for now (2026-12-15): it mixes networked tests that could move to the stage with world-only ones (gates, underground light, darkvision), and the move is planned per test on #62.

const SETTLE_FRAMES := 60

var world: World = null
var person: Wizard = null


func before() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	world = host.current as World
	person = world.player
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != person:
			wizard.brain = null  # (no brain thinks: this file is about what the machine is told)
	person.name = WizardNet.name_for(Net.my_id())
	person.peer = Net.my_id()
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		var sync := Node.new()
		sync.name = &"Sync"
		wizard.add_child(sync)


# The autoload Net outlives this file: each test puts back what it found (the server flag, the netserver flag, the watch list and the
# Interest), so a test that sets the server's word on for itself leaves nothing for the next one.
var _kept_drives := false
var _kept_netserver := false
var _kept_watching: Array = []
var _kept_interest: Interest = null


func before_test() -> void:
	_kept_drives = Net.server_drives
	_kept_netserver = Net.netserver
	_kept_watching = Net.watching.duplicate()
	_kept_interest = Net.interest
	Net.interest = Interest.new()


func after_test() -> void:
	Net.server_drives = _kept_drives
	Net.netserver = _kept_netserver
	Net.watching = _kept_watching
	Net.interest = _kept_interest


func after() -> void:
	Net.watching = []
	Net.server_drives = false


func _packet(own: Dictionary, shown: PackedStringArray, fallen: PackedStringArray, watch: Array) -> PackedByteArray:
	return NetSnapshot.encode(1, 0, own, {}, shown, fallen, watch)


## The server's word on the person's own wizard is taken inside a physics tick, not when the packet
## arrives: a replay between ticks moves a body by the length of the frame, not of the tick, and the
## wizard fell behind at every snapshot (2026-12-11).
func test_a_correction_is_made_in_the_next_physics_tick_not_when_the_packet_arrives() -> void:
	Net.server_drives = true
	person.dead = false
	var here := person.global_position
	var own := WizardState.snapshot(person)
	own["position"] = here + Vector2(60.0, 0.0)
	Net._receive_snapshot(_packet(own, PackedStringArray([String(person.name)]), PackedStringArray(), []))
	assert_vector(person.global_position).override_failure_message("the packet alone moves nothing").is_equal(here)
	await SuiteRoom.frames(self, 3)
	assert_float(person.global_position.x).override_failure_message("the next tick took the server's word (%s)" % str(person.global_position)).is_greater(here.x + 30.0)


## A caster made on the person's own wizard (Fight or Flight casts for them through one) must not take
## over reading their strokes: it is never drawn, so the trail would vanish from their screen.
func test_a_caster_made_on_the_persons_wizard_does_not_take_over_their_hand() -> void:
	var made := person.caster == null
	WizardHand.ensure_caster(person)
	assert_object(WizardHand.hand_of(person)).override_failure_message("the person's strokes are read by the arena's caster, which draws").is_same(world.caster)
	if made:
		person.caster.queue_free()
		person.caster = null


## A shot comes out of the gem of the staff where the SERVER put it (the wizard there has turned to
## cast; this machine's copy may not have yet): drawn from the machine's own gem, a shot cast the
## other way was cut off behind a gem on the wrong side of the body and was not seen leave it.
func test_a_shot_comes_out_of_the_gem_the_server_says() -> void:
	var gem := person.global_position + Vector2(-90.0, -40.0)
	var before := get_tree().get_nodes_in_group("projectiles").size()
	world.spawn_spell("Ignite", "directional", gem + Vector2(-8.0, 0.0), PI, {"gem": gem}, person)
	var shots := get_tree().get_nodes_in_group("projectiles")
	assert_int(shots.size()).override_failure_message("the fireball was made").is_greater(before)
	var shot := shots[shots.size() - 1] as Projectile
	assert_vector(shot.emerge_from).override_failure_message("it comes out of the server's gem").is_equal(gem)
	shot.queue_free()


## What the server reads of a person's hand it tells the others, so they see the stroke being drawn
## as they see a brain's.
func test_a_stroke_the_server_reads_is_shown_to_the_others() -> void:
	var rival: Wizard = world.rivals.filter(func(w: Wizard) -> bool: return is_instance_valid(w))[0]
	var hand := WizardHand.ensure_caster(rival)
	var record := InputRecord.new()
	record.buttons = SpellData.LEFT
	for step in 12:
		record.cursor.append(rival.global_position + Vector2(40.0 + float(step) * 6.0, -30.0))
	hand.read(record)
	var was := Net.netserver
	Net.netserver = true
	WizardNet.tell_others(rival)
	Net.netserver = was
	assert_bool(rival.shown_stroke.size() >= 2).override_failure_message("the stroke is shown (%d points)" % rival.shown_stroke.size()).is_true()
	assert_float(rival.shown_stroke[0].distance_to(rival.shown_stroke[1])).override_failure_message("thinned, not every sample").is_greater_equal(WizardNet.STROKE_STEP - 0.01)


## With the pause menu up a network game goes on, and this machine's wizard does not move (the arena takes its movement away): the keys held then must
## not be sent as a walk, or the server walks a wizard its person has stopped (found by sweeping what the server does that the client does not, 2026-12-11).
func test_keys_held_over_the_pause_menu_are_not_sent_as_a_walk() -> void:
	Input.action_press("move_right")
	var free := person.keys.record(1)
	assert_float(free.walk).override_failure_message("the walk is sent when nothing is up").is_equal(1.0)
	world.hud.toggle_pause()
	var held := person.keys.record(2)
	world.hud.toggle_pause()
	Input.action_release("move_right")
	assert_float(held.walk).override_failure_message("no walk is sent over the pause menu").is_equal(0.0)


## A wizard waiting at the book of the waiting room is stopped on this machine (`movement_enabled`), and the
## server's copy takes the shared step: the held keys must not be sent as a walk.
func test_keys_held_by_a_wizard_waiting_at_the_book_are_not_sent_as_a_walk() -> void:
	Input.action_press("move_right")
	person.movement_enabled = false
	var held := person.keys.record(3)
	person.movement_enabled = true
	Input.action_release("move_right")
	assert_float(held.walk).override_failure_message("no walk is sent while the wizard is stopped").is_equal(0.0)


## Only a large difference is taken back and played again (Rocket League's slides: "large difference requires correction"): a body the server says is half a
## pixel from where this machine has it is left alone, and one farther is put where the server says.
func test_only_a_large_difference_from_the_server_is_corrected() -> void:
	person.unacked.clear()
	var here := person.global_position
	person.predicted[7] = WizardState.snapshot(person)
	var near := WizardState.snapshot(person)
	near["position"] = here + Vector2(WizardPredict.POSITION_ROOM * 0.8, 0.0)
	var skipped := Net.snaps_skipped
	WizardPredict.reconcile(person, near, 7)
	assert_int(Net.snaps_skipped).override_failure_message("a difference inside the room is left alone").is_equal(skipped + 1)
	assert_vector(person.global_position).override_failure_message("and the body is not moved").is_equal(here)
	var far := WizardState.snapshot(person)
	far["position"] = here + Vector2(WizardPredict.POSITION_ROOM * 3.0, 0.0)
	var applied := Net.snaps_applied
	WizardPredict.reconcile(person, far, 7)
	assert_int(Net.snaps_applied).override_failure_message("a difference past it is corrected").is_equal(applied + 1)
	assert_vector(person.global_position).override_failure_message("and the body is put where the server says").is_equal(far["position"])
	var slow := WizardState.snapshot(person)
	person.predicted[8] = WizardState.snapshot(person)
	slow["slow_time"] = 0.3  # (a pond the server has put the body in: not a place, but it changes every step after it)
	applied = Net.snaps_applied
	WizardPredict.reconcile(person, slow, 8)
	assert_int(Net.snaps_applied).override_failure_message("a condition the machine does not have is corrected").is_equal(applied + 1)
	person.predicted.clear()
	person.global_position = here


## After a correction the machine has played the unconfirmed records again, so what it kept for them is
## the replayed state: the next snapshot is judged against that, not against what was thrown away.
func test_the_history_is_the_replayed_one_after_a_correction() -> void:
	person.unacked.clear()
	var here := person.global_position
	var rec := InputRecord.new()
	rec.tick = 11
	person.unacked.append(rec)
	person.predicted[10] = WizardState.snapshot(person)
	person.predicted[11] = WizardState.snapshot(person)  # (what was kept before: here)
	var far := WizardState.snapshot(person)
	far["position"] = here + Vector2(0.0, -40.0)
	WizardPredict.reconcile(person, far, 10)
	var replayed: Vector2 = person.predicted[11]["position"]
	assert_bool(replayed.distance_to(here) > 5.0).override_failure_message("the entry for the replayed record is replaced").is_true()
	var skipped := Net.snaps_skipped
	var again := WizardState.snapshot(person)
	WizardPredict.reconcile(person, again, 11)
	assert_int(Net.snaps_skipped).override_failure_message("a snapshot matching the replayed state is left alone").is_equal(skipped + 1)
	person.predicted.clear()
	person.unacked.clear()
	person.global_position = here


## Under the server the person's own wizard is the server's wizard seen from here. What a thicket or a
## pond does to the pace is taken here too (else it walks free until the server speaks); anything else
## the server does to it comes only in the server's word.
func test_the_persons_own_copy_takes_what_changes_the_pace_and_nothing_else() -> void:
	person.set_multiplayer_authority(2)
	person.dead = false
	person.slow_time = 0.0
	assert_bool(person.is_likeness()).override_failure_message("this wizard is driven from elsewhere").is_true()
	person.apply_debuff("slow", 0.3)
	person.launched = false
	person.push(Vector2(0.0, -500.0))
	var thrown := person.launched
	var slowed := person.slow_time > 0.0
	person.set_multiplayer_authority(Net.my_id())
	person.slow_time = 0.0
	assert_bool(slowed).override_failure_message("a slow is taken").is_true()
	assert_bool(thrown).override_failure_message("a shove from the world is taken").is_true()
	person.launched = false


func test_a_rival_that_falls_out_of_sight_still_ends_the_match() -> void:
	Net.server_drives = true
	var rivals := world.rivals.filter(func(w: Wizard) -> bool: return is_instance_valid(w))
	assert_int(rivals.size()).override_failure_message("the world has rivals").is_greater(0)
	var names := PackedStringArray()
	for rival: Wizard in rivals:
		names.append(String(rival.name))
	# every rival is out of sight (the server names none) and has fallen (it says so, in the list of the fallen)
	Net._receive_snapshot(_packet(WizardState.snapshot(person), PackedStringArray([String(person.name)]), names, []))
	for rival: Wizard in rivals:
		assert_bool(rival.visible).override_failure_message("a rival the server did not name is not drawn here").is_false()
		assert_bool(rival.dead).override_failure_message("and its fall, out of sight, is still known here").is_true()
	assert_int(SpellTargets.wizards(get_tree()).size()).override_failure_message("only the person is left standing").is_equal(1)
	world.match_end.count_wizards(1.0)
	assert_bool(world.match_end.won).override_failure_message("the last wizard standing wins, though the others fell out of sight").is_true()


func test_a_fallen_person_sees_the_fall_once_and_follows_the_view_the_server_gives() -> void:
	Net.server_drives = true
	world.match_end.won = false
	for rival: Wizard in world.rivals:
		if is_instance_valid(rival):
			rival.dead = false
			rival.visible = true
			rival.out_of_sight = false
	var rival: Wizard = world.rivals.filter(func(w: Wizard) -> bool: return is_instance_valid(w))[0]
	var falls := [0]
	person.died.connect(func() -> void: falls[0] += 1)
	var own := WizardState.snapshot(person)
	own["dead"] = true
	own["max_stamina"] = 0.0
	var given := Vector2(1234.0, 567.0)
	var shown := PackedStringArray([String(person.name), String(rival.name)])
	var packet := _packet(own, shown, PackedStringArray([String(person.name)]), [String(rival.name), given])
	Net._receive_snapshot(packet)
	await SuiteRoom.frames(self, 2)  # (the word is taken in the person's next tick)
	Net._receive_snapshot(packet)
	await SuiteRoom.frames(self, 2)
	assert_int(falls[0]).override_failure_message("the fall is shown here once (%d times)" % falls[0]).is_equal(1)
	assert_array(Net.watching).override_failure_message("the view the server gives is kept").is_equal([String(rival.name), given])
	assert_bool(world.match_end.spectating).override_failure_message("the person is watching now").is_true()
	world.match_end.follow_watched()
	assert_vector(person.global_position).override_failure_message("the screen goes where the server says").is_equal(given)
	# the body is not pulled back to the corpse by the next snapshots
	Net._receive_snapshot(packet)
	world.match_end.follow_watched()
	assert_vector(person.global_position).is_equal(given)


## The way a match is dark is not the waiting room's: the world's light falls with depth (`World.light_level_at`), and far enough down no light but a made one reaches.
func test_deep_underground_a_wizard_is_told_only_while_a_light_falls_on_them() -> void:
	var was := person.global_position
	person.process_mode = Node.PROCESS_MODE_DISABLED
	person.global_position = Vector2(person.global_position.x, float(WorldGraph.SURFACE_ROW + 2 + World.BLACKEN_ROWS + 8) * World.TILE)
	var deep := person.global_position
	var other: Wizard = Arena.WIZARD_SCENE.instantiate()
	other.human = false
	world.add_child(other)
	other.process_mode = Node.PROCESS_MODE_DISABLED
	other.global_position = person.global_position + Vector2(150.0, 0.0)
	var interest := Net.interest
	var eyes := Eyes.new(person)
	assert_float(eyes.light_level()).override_failure_message("far down it is dark").is_less(Eyes.SEEN_UNLIT)
	assert_bool(interest.shows(person, eyes, interest.view_of(world, person), other)).override_failure_message("in that dark with no light on them: not told").is_false()
	var lamp := PointLight2D.new()
	lamp.texture = GradientTexture2D.new()
	(lamp.texture as GradientTexture2D).width = 256
	(lamp.texture as GradientTexture2D).height = 256
	lamp.global_position = other.global_position
	person.get_parent().add_child(lamp)  # (the arena: where the eyes look for lights)
	await SuiteRoom.frames(self, Eyes.LIGHTS_EVERY + 2)
	# (the match puts a wizard back at its start while it has not begun: put them down again, and ask at once)
	person.global_position = deep
	other.global_position = deep + Vector2(150.0, 0.0)
	assert_bool(interest.shows(person, Eyes.new(person), interest.view_of(world, person), other)).override_failure_message("with a light on them: told").is_true()
	lamp.queue_free()
	other.queue_free()
	person.global_position = was
	person.process_mode = Node.PROCESS_MODE_INHERIT


## A copy the server has stopped telling this machine of stands where it was last seen: nothing that picks a wizard on this screen may pick it.
func test_a_hidden_copy_is_not_picked_by_the_mark_or_by_targeting() -> void:
	var others: Array = []
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard != person and not wizard.dead:
			others.append(wizard)
	assert_int(others.size()).is_greater(1)
	var ghost: Wizard = others[0]
	var told: Wizard = others[1]
	var was_ghost := ghost.global_position
	var was_told := told.global_position
	ghost.global_position = person.global_position + Vector2(40.0, 0.0)
	told.global_position = person.global_position + Vector2(900.0, 0.0)
	for wizard: Wizard in others:
		if wizard != told:
			wizard.out_of_sight = wizard == ghost or wizard.out_of_sight
	ghost.out_of_sight = true
	told.out_of_sight = false
	var point := person.center()
	var found := HuntersMark.nearest_other(get_tree(), point, person)
	assert_bool(found != ghost).override_failure_message("the mark does not point at the stale copy").is_true()
	assert_bool(SpellTargets.wizards(get_tree()).has(ghost)).override_failure_message("a hidden copy is not a target").is_false()
	assert_bool(SpellTargets.standing(get_tree()).has(ghost)).override_failure_message("but it still counts as standing").is_true()
	ghost.out_of_sight = false
	ghost.global_position = was_ghost
	told.global_position = was_told


## Darkvision is a light only its speaker's screen has, and the server keeps it for a person who is not the machine's own player: a rival in its reach must still be told.
func test_a_rival_in_a_persons_darkvision_is_told_in_the_dark() -> void:
	var deep := Vector2(person.global_position.x, float(WorldGraph.SURFACE_ROW + 2 + World.BLACKEN_ROWS + 8) * World.TILE)
	var seer: Wizard = Arena.WIZARD_SCENE.instantiate()
	seer.human = false
	world.add_child(seer)
	seer.process_mode = Node.PROCESS_MODE_DISABLED
	var rival: Wizard = Arena.WIZARD_SCENE.instantiate()
	rival.human = false
	world.add_child(rival)
	rival.process_mode = Node.PROCESS_MODE_DISABLED
	assert_bool(seer != world.player and seer.brain == null).override_failure_message("a person's wizard that is not this machine's own player").is_true()
	seer.global_position = deep
	rival.global_position = deep + Vector2(120.0, 0.0)
	world.rituals.give_sight(seer)
	await SuiteRoom.frames(self, Eyes.LIGHTS_EVERY + 2)
	seer.global_position = deep
	rival.global_position = deep + Vector2(120.0, 0.0)
	var interest := Net.interest
	var eyes := Eyes.new(seer)
	assert_float(eyes.light_level()).override_failure_message("it is dark here").is_less(Eyes.SEEN_UNLIT)
	var view := interest.view_of(world, seer)
	assert_bool(interest.shows(seer, eyes, view, rival)).override_failure_message("a rival in the reach of the seer's darkvision is told").is_true()
	for flare: Flare in get_tree().get_nodes_in_group("flares"):
		if flare.caster == seer:
			flare.free()
	await SuiteRoom.frames(self, Eyes.LIGHTS_EVERY + 2)
	seer.global_position = deep
	rival.global_position = deep + Vector2(120.0, 0.0)
	assert_bool(interest.shows(seer, Eyes.new(seer), view, rival)).override_failure_message("control: without it, in that dark, not").is_false()
	seer.queue_free()
	rival.queue_free()
