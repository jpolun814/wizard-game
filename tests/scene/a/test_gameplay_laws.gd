extends GutTest

const DUEL_SCENE := preload("res://scenes/duel.tscn")
const SPARRING_SCENE := preload("res://scenes/sparring.tscn")
const TUTORIAL_SCENE := preload("res://scenes/tutorial.tscn")
const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func test_splash_extinguishes_fire_and_force_shatters_frozen() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var wizard := _lab.player
	TestStage.reset_wizard(wizard, spot)
	var fire := Firewall.new()
	_lab.add_child(fire)
	fire.setup("Firewall", spot + Vector2(30.0, 0.0), 0.0)
	await wait_physics_frames(2)
	var put_out := Elements.splash(_lab.get_tree(), spot + Vector2(30.0, -20.0), 140.0)
	assert_true(put_out, "Water splash must put out nearby fire")
	fire.queue_free()

	var victim: Wizard = WIZARD_SCENE.instantiate()
	victim.human = false
	_lab.add_child(victim)
	victim.global_position = spot + Vector2(80.0, 0.0)
	await wait_physics_frames(2)
	victim.frozen_time = 3.0
	var hp_before := victim.max_stamina
	SpellTargets.hurt(victim, 20, "Air")
	var dealt := hp_before - victim.max_stamina
	assert_almost_eq(dealt, float(roundi(20 * Damage.SHATTER)), 1.0)
	assert_false(victim.is_frozen(), "Force blow must shatter ice")
	victim.queue_free()


func test_familiar_spawns_and_removes_with_ledger() -> void:
	var wizard := _lab.player
	TestStage.reset_wizard(wizard, TestStage.floor_spot(_lab, -10))
	wizard.ledger.set_familiar("Fire")
	Familiar.keep(wizard)
	await wait_physics_frames(1)
	assert_true(wizard.has_meta(&"familiar"))
	var fam: Familiar = wizard.get_meta(&"familiar")
	assert_not_null(fam)
	assert_eq(fam.school, "Fire")

	wizard.ledger.set_familiar("")
	Familiar.keep(wizard)
	await wait_physics_frames(2)
	assert_false(wizard.has_meta(&"familiar"))


func test_minimap_click_hide_persists_until_rechanted() -> void:
	var wizard := _lab.player
	wizard.ledger.settle("minimap")
	_lab.revealed["minimap"] = true
	await wait_physics_frames(2)
	var minimap: Control = null
	for child: Node in _lab.hud.get_children():
		if child is Minimap:
			minimap = child as Control
			break
	assert_not_null(minimap)
	assert_true(minimap.visible)

	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	minimap.gui_input.emit(click)
	await wait_physics_frames(4)
	assert_false(minimap.visible, "Clicked minimap must stay hidden")


func test_duel_sparring_and_tutorial_have_clean_setup() -> void:
	var duel := _open_sub(DUEL_SCENE)
	await wait_physics_frames(3)
	assert_eq(duel.get_script(), load("res://scripts/arena/duel.gd"))
	duel.get_parent().queue_free()
	await wait_physics_frames(1)

	var sparring := _open_sub(SPARRING_SCENE)
	await wait_physics_frames(3)
	assert_eq(_count_bells(sparring), 0, "Sparring must not spawn Lab familiar bells")
	sparring.get_parent().queue_free()
	await wait_physics_frames(1)

	var tutorial := _open_sub(TUTORIAL_SCENE)
	await wait_physics_frames(3)
	assert_lte(_count_bells(tutorial), 1, "Tutorial must not leak Lab's 7 familiar bells")
	tutorial.get_parent().queue_free()
	await wait_physics_frames(1)


func _open_sub(scene: PackedScene) -> Lab:
	var host := MatchHost.new()
	add_child(host)
	var room: Lab = scene.instantiate()
	room.host = host
	room.state = host.state
	host.current = room
	host.add_child(room)
	return room


func _count_bells(node: Node) -> int:
	var count := 0
	for child: Node in node.get_children():
		if child is FamiliarBell:
			count += 1
	return count


## An AI wizard whose stroke a blow breaks can draw the next one at once, in the same tick: its hand
## (the pen) has really let go.
func test_interrupted_brain_hand_draws_again() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(3)
	var bot := lab.player
	bot.human = false
	bot.brain = WizardBrain.new(bot)
	var hand := WizardHand.ensure_caster(bot)
	hand.read_lag = 0
	bot.eyes.snap()
	watch_signals(hand)
	var line := PackedVector2Array()
	for i in 20:
		line.append(bot.center() + Vector2(i * 4.0, -30.0))
	assert_true(bot.pen.begin(line, SpellData.LEFT))
	WizardHand.draw_on(bot, 1.0 / 60.0)
	bot.pad.end_tick()
	SpellTargets.hurt(bot, Wizard.INTERRUPT_DAMAGE * 2, "Air")
	assert_false(bot.pen.active(), "the blow broke the stroke")
	assert_true(bot.pen.begin(line, SpellData.LEFT))
	for i in 120:
		bot.pad.end_tick()
		WizardHand.draw_on(bot, 1.0 / 60.0)
		if not bot.pen.active():
			break
	assert_signal_emit_count(hand, "stroke_read", 1)
	TestStage.close(lab)


## A person's button is still down after a blow breaks their stroke (the server reads their hand
## with the wizard's own caster): nothing new begins until they let go.
func test_interrupted_person_on_the_server_waits_for_release() -> void:
	var person: Wizard = WIZARD_SCENE.instantiate()
	_lab.add_child(person)
	person.global_position = TestStage.floor_spot(_lab, -10)
	var hand := WizardHand.ensure_caster(person)
	var held := InputRecord.new()
	held.buttons = SpellData.LEFT
	held.cursor = PackedVector2Array([person.center(), person.center() + Vector2(10.0, 0.0)])
	hand.read(held)
	assert_true(hand.is_drawing())
	SpellTargets.hurt(person, Wizard.INTERRUPT_DAMAGE * 2, "Air")
	assert_false(hand.is_drawing(), "the blow broke the stroke")
	hand.read(held)
	assert_false(hand.is_drawing(), "the same press must not begin again")
	hand.read(InputRecord.new())
	hand.read(held)
	assert_true(hand.is_drawing(), "a new press draws")
	person.free()


## A packed play log that reads back empty is not sent: nothing would be kept of it, and its file
## would be deleted as kept.
func test_unreadable_play_log_stays() -> void:
	OS.set_environment("WIZARD_PORT", "0")  # (any free port)
	assert_eq(Net.host(), OK)
	var path := "user://net_unreadable.jsonl.zst"
	FileAccess.open(path, FileAccess.WRITE).close()  # (it reads back as nothing)
	MatchRecorder.send_packed(path)
	assert_true(FileAccess.file_exists(path), "the only copy stays")
	Net.leave()
	OS.unset_environment("WIZARD_PORT")
	DirAccess.remove_absolute(path)


## A log is deleted by whoever made it only once it is stored: the host's own, and that of someone
## who joined (a second Net under a multiplayer of its own, over a real connection).
func test_a_play_log_goes_only_when_the_host_has_stored_it() -> void:
	var aside := Net.LOG_DIR + ".aside"
	DirAccess.rename_absolute(Net.LOG_DIR, aside)
	OS.set_environment("WIZARD_PORT", "0")  # (any free port)
	assert_eq(Net.host(), OK)
	OS.unset_environment("WIZARD_PORT")
	var branch := Node.new()
	add_child(branch)
	get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var joined: Node = (Net.get_script() as GDScript).new()
	joined.name = "Net"
	branch.add_child(joined)
	var peer := Net.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	joined.join("127.0.0.1:%d" % peer.host.get_local_port())
	await wait_until(func() -> bool: return Net.roster.size() == 2, 5.0)
	FileAccess.open(Net.LOG_DIR, FileAccess.WRITE).close()  # a file where the folder should be
	assert_eq(await _logs_left(joined), [true, true], "the only copies are gone")
	DirAccess.remove_absolute(Net.LOG_DIR)
	assert_eq(await _logs_left(joined), [false, false], "stored, and kept here too")
	joined.leave()
	Net.leave()
	get_tree().set_multiplayer(null, branch.get_path())
	branch.free()
	for file in DirAccess.get_files_at(Net.LOG_DIR):
		DirAccess.remove_absolute(Net.LOG_DIR.path_join(file))
	DirAccess.remove_absolute(Net.LOG_DIR)
	DirAccess.rename_absolute(aside, Net.LOG_DIR)


## Sends a log from the host and one from the person who joined: whether each still has its file.
func _logs_left(joined: Node) -> Array:
	var paths := ["user://hosts_own.jsonl.zst", "user://joined.jsonl.zst"]
	# (the engine says it could not make the folder: meant, as in the test below)
	Engine.print_error_messages = false
	for index in 2:
		FileAccess.open(paths[index], FileAccess.WRITE).store_string("x")
		var sender: Node = [Net, joined][index]
		sender.send_play_log(paths[index].get_file(), PackedByteArray([1, 2, 3]), paths[index])
	await wait_seconds(0.5)
	Engine.print_error_messages = true
	var left := paths.map(func(path: String) -> bool: return FileAccess.file_exists(path))
	for path: String in paths:
		DirAccess.remove_absolute(path)
	return left


## K shows the fps counter, with its figures, even where the performance log cannot be written.
func test_fps_counter_works_without_a_log() -> void:
	var was := bool(GameSettings.get_value("perf_counter"))
	GameSettings.set_value("perf_counter", false)
	FileAccess.open("user://not_a_folder", FileAccess.WRITE).store_string("x")
	PerfRecorder.folder = "user://not_a_folder/perf"
	PerfRecorder.force = true
	# (the engine says it could not make the folder: meant, and tools/test.py takes a printed error
	# for a failure)
	Engine.print_error_messages = false
	PerfRecorder.attach(_lab)
	await wait_physics_frames(1)
	Engine.print_error_messages = true
	assert_false(_lab.perf.writing())
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	key.pressed = true
	_lab.get_viewport().push_input(key)
	OS.delay_msec(int(PerfRecorder.SUMMARY_MS) + 20)  # (the figures are renewed in real time)
	await wait_process_frames(2)
	var label: Label = _lab.perf.find_children("*", "Label", true, false)[0]
	assert_true((label.get_parent() as CanvasLayer).visible)
	assert_string_contains(label.text, "worst")
	_lab.perf.free()
	PerfRecorder.force = false
	PerfRecorder.folder = PerfRecorder.FOLDER
	DirAccess.remove_absolute("user://not_a_folder")
	GameSettings.set_value("perf_counter", was)


## On the dedicated server a brain plays the arena's own wizard: it has no arrow to follow either.
func test_hunters_mark_gives_a_brain_in_the_first_seat_the_scent() -> void:
	var me := _lab.player
	me.brain = WizardBrain.new(me)
	_lab.spawner.spawn("Hunter's Mark", "self", me.center(), 0.0, {}, me)
	assert_gt(me.brain.scent, 0.0)
	assert_eq(get_tree().get_nodes_in_group("hunts").size(), 0, "no arrow is made")
	me.brain = null
