extends Node
## A check of a running dedicated server (the Linux build in Docker, or a local one): this machine joins at 127.0.0.1 on WIZARD_PORT,
## goes into the waiting room, touches the book (as a person does), waits for the match to begin, walks its wizard, and reads the
## snapshots the server sends back. Passes when the server began a match, the wizard moved, and snapshots arrived.
## Run as a scene: godot --headless --path . tests/checks/match_check.tscn  (WIZARD_PORT set to the server's port).

const WAIT_ROOM_SECONDS := 60.0
const MENU_WAITING_ROOM := "res://scenes/lab.tscn"
const WALK_SECONDS := 3.0
const MIN_MOVE_PX := 20.0
# How far this machine's view of its own wizard may sit from the server's once the wizard has stopped and
# the snapshots have caught up. Standing still, nothing is predicted, so the two must agree. While walking
# the view is ahead of what the server has drawn by the delay and the latency, so that gap is printed for
# the record and is not a pass or fail bar.
const REST_TOLERANCE_PX := 4.0
const SETTLE_SECONDS := 1.5
# At rest, the server may be behind this machine's own records by the ones in flight: one round trip of
# ticks (the records go up, the ack comes down) plus one snapshot interval, plus a margin of 3 ticks.
# The reading is the smallest over the wait, which is the real lag: the ack moves in steps of a snapshot, and a lost
# snapshot leaves it stale, so any one reading can be higher (the owner's decision, 2026-12-09). The server must also
# have gone on taking records during the wait, or a stopped server would read low at the start.
const APPLY_MARGIN_TICKS := 3
const SNAPSHOT_TICKS := 3
# With no lag, the client and the server run the same records through the same code, so the server
# should hardly ever move the predicted wizard. What is left is one correction at the match's start (the
# records the client counted in the waiting room reach the new wizard on the server, about 5 px of fall)
# and tiny ones from timers that frames, not ticks, count. A property sync that wrote `velocity` back
# every frame made it 34 px and more (2026-12-11).
const NO_LAG_CORRECTION_PX := 8.0


func _ready() -> void:
	# the lagging line counts frames, taking sixty to a second (LagPeer)
	if OS.get_environment("WIZARD_LAG_MS") != "" and Engine.max_fps != 60 and not SteadyRun.on:
		print("match check: FAILED a run with lag needs --max-fps 60")
		get_tree().quit(1)
		return
	await get_tree().process_frame  # the root (the match host) adds itself to its group after its children are ready
	var failures := 0
	# the game's own match host shows each scene; the menu normally moves a joined machine into the waiting room
	# when the host gives it a seat, and this check does the same
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost  # the root, as in the game (scenes/main.tscn)
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go(MENU_WAITING_ROOM))
	var err := Net.join("127.0.0.1")
	print("match check: join asked, returned %d" % err)
	var lab: Node = await _wait_for(func() -> Node: return host.current if host != null and host.current is Lab else null, WAIT_ROOM_SECONDS)
	if lab == null:
		print("match check: state roster %s, seat %d, host current %s" % [str(Net.roster), Net.seat_of(multiplayer.get_unique_id()), str(host.current)])
		print("match check: FAILED never reached the waiting room")
		get_tree().quit(1)
		return
	print("match check: in the waiting room")
	lab.call("_on_book_touched", lab.get("player"))
	print("match check: touched the book")
	var our_wizard := func() -> Node:
		var shown: Node = host.current
		if shown == null or shown is Lab:
			return null
		return shown.find_child(WizardNet.name_for(multiplayer.get_unique_id()), true, false)
	var wizard: Node = await _wait_for(our_wizard, WAIT_ROOM_SECONDS)
	if wizard == null:
		print("match check: FAILED no match began (no wizard of ours in a world)")
		get_tree().quit(1)
		return
	print("match check: match began, our wizard is in the world at %s" % str(wizard.global_position))
	var start: Vector2 = wizard.global_position
	if not Net.server_drives:
		print("match check: FAILED this machine is not driven by the server (the join did not say so)")
		get_tree().quit(1)
		return
	Net.snapped_px = 0.0
	var corrections_from := Net.snapped_px
	Input.action_press("move_right")
	var gaps: Array[float] = []  # distance between the view and the server's own wizard, each half second
	for step in range(int(WALK_SECONDS * 2)):
		await get_tree().create_timer(0.5).timeout
		var body: Variant = _server_body(multiplayer.get_unique_id())
		if body != null:
			gaps.append(wizard.global_position.distance_to(body))
		print("match check: t=%.1f wizard at %s, walk held %s" % [(step + 1) * 0.5, str(wizard.global_position), str(Input.get_axis("move_left", "move_right"))])
	Input.action_release("move_right")
	var corrected: float = Net.snapped_px - corrections_from
	print("match check: corrections while walking: %.2f px in all (allowed %.0f with no lag)" % [corrected, NO_LAG_CORRECTION_PX])
	print("match check: the server's word on this wizard: %d taken back and played again, %d left alone" % [Net.snaps_applied, Net.snaps_skipped])
	if OS.get_environment("WIZARD_LAG_MS").to_int() == 0 and corrected > NO_LAG_CORRECTION_PX:
		failures += 1
		print("match check: FAILED the server keeps correcting this machine's prediction with no lag")
	var moved: float = (wizard.global_position - start).length()
	var got_snapshots := Net.snaps.at_delay().size() > 0
	print("match check: walked %.1f px" % moved)
	print("match check: snapshots from the server: %s" % str(got_snapshots))
	if moved < MIN_MOVE_PX:
		failures += 1
		print("match check: FAILED the wizard did not move")
	if not got_snapshots:
		failures += 1
		print("match check: FAILED no snapshots arrived")
	var mean := 0.0
	for gap in gaps:
		mean += gap / maxi(gaps.size(), 1)
	var worst := 0.0
	for gap in gaps:
		worst = maxf(worst, gap)
	print("match check: while walking, view vs server: %d samples, mean %.1f px, worst %.1f px (not a bar)" % [gaps.size(), mean, worst])
	var unsettled := await CheckWait.still(get_tree(), wizard)  # a wizard still sliding is not at rest, however well the network does
	if unsettled != "":
		print("match check: FAILED %s" % unsettled)
		get_tree().quit(1)
		return
	var samples: Array[int] = []  # how far behind the server is while settling
	var acked_before := Net.acked
	for step in range(int(SETTLE_SECONDS * 10)):
		await get_tree().create_timer(0.1).timeout
		samples.append(Net.input_ticks - Net.acked)
	print("match check: records behind while settling: %s" % str(samples))
	var behind: int = samples.min()
	var taking := Net.acked > acked_before
	var allowed := int(ceil(2.0 * float(OS.get_environment("WIZARD_LAG_MS").to_int()) * 60.0 / 1000.0)) + SNAPSHOT_TICKS + APPLY_MARGIN_TICKS
	print("match check: records the server has not applied yet, standing still: %d at least (allowed %d)" % [behind, allowed])
	if behind > allowed or not taking:
		failures += 1
		print("match check: FAILED the server is not taking this machine's records")
	var rest: Variant = _server_body(multiplayer.get_unique_id())
	var at_rest: float = wizard.global_position.distance_to(rest) if rest != null else -1.0
	print("match check: standing still, view vs server: %.1f px (tolerance %.0f)" % [at_rest, REST_TOLERANCE_PX])
	if at_rest < 0.0 or at_rest > REST_TOLERANCE_PX:
		failures += 1
		print("match check: FAILED the view disagrees with the server at rest (view %s, server body %s, server's own word %s, speed %.1f, dead %s)" % [wizard.global_position, rest, Net.own_position, wizard.velocity.length(), wizard.dead])
	print("match check: " + ("PASSED" if failures == 0 else "FAILED (%d)" % failures))
	get_tree().quit(0 if failures == 0 else 1)


## The server's position for a person's wizard, as the snapshots draw it at the delay (null when none).
func _server_body(peer: int) -> Variant:
	var bodies := Net.snaps.at_delay()  # seat-keyed [position, velocity], as drawn at the delay
	if not bodies.has(peer):
		return null
	return bodies[peer][0]


## Polls `look` every frame until it gives something, or the seconds run out. Returns what it gave, or null.
func _wait_for(look: Callable, seconds: float) -> Variant:
	# game time, not the clock's: the same number of frames every time in a steady run
	var limit := get_tree().create_timer(seconds)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null
