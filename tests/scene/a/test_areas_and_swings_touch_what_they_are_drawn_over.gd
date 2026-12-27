extends TouchRows

## The areas and the swings (#366): each touches a body where its shape meets the body's hitbox, at
## the head, the feet and the side, and nowhere else. A new one is a new row.


## A node of a spell, standing still at a middle (some move themselves as they are made).
func _placed(node: Node2D, middle: Vector2) -> Node2D:
	_still(node)
	node.global_position = middle
	return node


func _round(name: String, radius: float, make: Callable, strike: Callable) -> Dictionary:
	return {"name": name, "reach": _box(radius, radius), "make": make, "strike": strike}


func _spell(effect: SpellEffect, spell: String, middle: Vector2) -> Node:
	effect.position = middle
	_still(effect)
	effect.setup(spell, middle, 0.0)
	return effect


func _round_rows() -> Array[Dictionary]:
	var clap := _round("Thunderclap", 230.0,
		func(_at: Vector2, _who: Wizard) -> Node:
			return _still(Thunderclap.new()),
		func(effect: Thunderclap, at: Vector2, _who: Wizard) -> void:
			effect.setup("Thunderclap", at, 0.0))
	clap["landed"] = func(_effect: Variant, who: Wizard) -> bool: return who.daze_time > 0.0
	var nova := func(at: Vector2, _who: Wizard) -> Node: return _placed(Supernova.new(), at)
	var blast := _round("Supernova's blast", 320.0, nova,
		func(sun: Supernova, _at: Vector2, _who: Wizard) -> void: sun._explode())
	blast["danger"] = true
	var scorch := _round("Supernova's burn", 170.0, nova,
		func(sun: Supernova, _at: Vector2, _who: Wizard) -> void: sun._scorch())
	scorch["danger"] = true
	scorch["landed"] = func(_sun: Variant, who: Wizard) -> bool: return who.burning_time > 0.0
	var push := _round("Push", 40.0,
		func(at: Vector2, _who: Wizard) -> Node:
			var zone := PushZone.new()
			zone.zone_radius = 40.0
			return _spell(zone, "Push", at),
		func(zone: PushZone, _at: Vector2, _who: Wizard) -> void: zone._push_everything())
	push["pushes"] = true
	var headwind := _round("Headwind", 170.0,
		func(at: Vector2, _who: Wizard) -> Node: return _placed(Headwind.new(), at),
		func(wind: Headwind, _at: Vector2, who: Wizard) -> void: wind.touch(who))
	headwind["landed"] = func(_wind: Variant, who: Wizard) -> bool: return who.slow_time > 0.0
	var silence := _round("Silence", 200.0,
		func(at: Vector2, _who: Wizard) -> Node: return _placed(Silence.new(), at),
		func(_ring: Silence, _at: Vector2, _who: Wizard) -> void: pass)
	silence["landed"] = func(_ring: Variant, who: Wizard) -> bool: return who.silenced()
	var octopus := _round("Octopus", 78.0,
		func(at: Vector2, _who: Wizard) -> Node:
			var arms := Octopus.new()
			arms.caster = _striker(at - WizardShow.center_offset())
			return _still(arms),
		func(arms: Octopus, _at: Vector2, _who: Wizard) -> void: arms._lash_bodies())
	octopus["danger"] = true
	var rock := _round("Stonefall's landing", 18.0,
		func(at: Vector2, _who: Wizard) -> Node:
			var boulder := Boulder.new()
			boulder.freeze = true
			return _placed(boulder, at),
		func(boulder: Boulder, _at: Vector2, _who: Wizard) -> void:
			boulder._speed = 500.0
			boulder._on_contact(_lab))
	return [clap, blast, scorch, push, headwind, silence, octopus, rock, _splash_row()]


## The frames of the lava ball's burst that spread, standing on the point struck.
func _splash_pixels(frames: Array) -> PackedVector2Array:
	var sheet := PixelFx.frames("blast_small", 20.0)
	var pictures: Array = frames.map(func(k: int) -> Texture2D:
		return sheet.get_frame_texture("default", k))
	return _pixels(pictures, Vector2(-32.0, -64.0))


func _splash_row() -> Dictionary:
	return {"name": "Lava ball's splash", "pixels": _splash_pixels([0, 1, 2, 3, 4]),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var lava := LavaBall.new()
			lava.burns_ground = false
			return _placed(lava, at),
		"strike": func(lava: LavaBall, at: Vector2, _who: Wizard) -> void:
			lava._land(at, at)
			var splash := _splash()
			for tick in 20:
				if not splash.is_queued_for_deletion():
					splash._physics_process(1.0 / 60.0)
			splash.free()}


func _splash() -> LavaSplash:
	var found: Array = _lab.get_children().filter(func(node: Node) -> bool:
		return node is LavaSplash and not node.is_queued_for_deletion())
	return found.back()


## The burst burns as it spreads, each body once; and the body the ball itself struck burns,
## wherever on it that was.
func test_the_lava_burst_burns_as_it_spreads() -> void:
	var at := _spot + Vector2(0.0, -400.0)
	# feet where only the wider frames come, over the burst's top
	var who := _wizard(Vector2.ZERO)
	var top := 0.0
	for pixel in _splash_pixels([4]):
		top = minf(top, pixel.y)
	who.global_position = at + Vector2(0.0, top + 2.0)
	var had := who.stamina
	LavaSplash.burst(_lab, at, 6)
	var splash := _splash()
	splash.set_physics_process(false)
	assert_eq(who.stamina, had, "the first frame does not reach it")
	var burns := 0
	var last := had
	for tick in 14:
		splash._physics_process(1.0 / 60.0)
		if who.stamina < last:
			burns += 1
			last = who.stamina
			who.grace = 0
	assert_eq(burns, 1, "once, as it comes")
	splash.free()
	# the ball met its head, under which nothing of the burst is drawn
	who.global_position = at + Vector2(0.0, TALL)
	who.grace = 0
	had = who.stamina
	LavaSplash.burst(_lab, at, 6, who)
	assert_lt(who.stamina, had, "struck by the ball itself")
	_splash().free()
	who.free()
	await wait_physics_frames(1)


## Two that burst at once burn once: a splash starts no safety of its own, as the ball's blow
## never did.
func test_two_lava_bursts_share_one_safety() -> void:
	var at := _spot + Vector2(0.0, -400.0)
	var who := _wizard(Vector2.ZERO)
	who.global_position = at
	LavaSplash.burst(_lab, at, 6)
	var had := who.stamina
	assert_lt(had, float(Wizard.MAX_STAMINA))
	LavaSplash.burst(_lab, at, 6)
	assert_eq(who.stamina, had)
	for node: Node in _lab.get_children():
		if node is LavaSplash:
			node.free()
	who.free()
	await wait_physics_frames(1)


## A blow of the body: the pixels of the frame that strikes, laid at the striker's feet, which are
## the row's middle.
func _fist_row(name: String, facing: float, pixels: PackedVector2Array,
	strike: Callable) -> Dictionary:
	return {"name": name, "pixels": pixels,
		"make": func(at: Vector2, _who: Wizard) -> Wizard:
			var striker := _wizard(Vector2.ZERO)  # (the row frees it: it is the effect)
			striker.global_position = at
			striker.facing = facing
			return striker,
		"strike": func(striker: Wizard, _at: Vector2, _who: Wizard) -> void: strike.call(striker)}


## The arm of the punch frame of the default look.
func _arm_pixels(facing: float) -> PackedVector2Array:
	var config := PartsLook.decode(PartsLook.DEFAULT_LOOK)
	var pictures: Array[Texture2D] = []
	for slot: Dictionary in PartFrames.manifest()["slots"]:
		if slot["name"] in ["near_sleeve", "near_cuff", "near_hand"]:
			var sheet: SpriteFrames = load(PartFrames.layer_path(slot, config))
			pictures.append(sheet.get_frame_texture("punch", 1))
	return _pixels(pictures, Vector2(-127.0, -137.0), facing)


func _bear_pixels(frame: int, facing: float) -> PackedVector2Array:
	var sheet := CharFrames.build("res://art/chars/bear", Wizard.ANIMATIONS)
	return _pixels([sheet.get_frame_texture("release", frame)], Vector2(-75.0, -112.0), facing,
		true)


func _golem_pixels(animation: String, frame: int, facing: float) -> PackedVector2Array:
	var sheet := CharFrames.build(GolemForm.FRAMES, GolemForm.ANIMATIONS)
	var picture := sheet.get_frame_texture(animation, frame)
	# (stood on the feet by its middle, whatever size it is drawn)
	return _pixels([picture], Vector2(-picture.get_width() * 0.5, -picture.get_height()), facing,
		true)


func _claws_row(frame: int, facing: float) -> Dictionary:
	return _fist_row("Claws, frame %d, facing %d" % [frame, int(facing)], facing,
		_bear_pixels(frame, facing), func(by: Wizard) -> void:
			by.bear._claw_in = -float(frame - WildShape.CLAW_FIRST) / 12.0 - 0.001
			by.bear._land())


func _swing_rows() -> Array[Dictionary]:
	var punch := func(by: Wizard) -> void: by.punch._land()
	var rows: Array[Dictionary] = []
	for facing: float in [1.0, -1.0]:
		rows.append(_fist_row("Punch facing %d" % int(facing), facing, _arm_pixels(facing), punch))
		for frame: int in [4, 5, 6]:
			rows.append(_claws_row(frame, facing))
		rows.append(_fist_row("Golem's fist facing %d" % int(facing), facing,
			_golem_pixels("release", 3, facing), func(by: Wizard) -> void: by.golem._land_slam()))
		rows.append(_fist_row("Golem's smash facing %d" % int(facing), facing,
			_golem_pixels("smash", 5, facing), func(by: Wizard) -> void: by.golem._land_smash()))
	return rows


## The claws strike as the paw comes to a body, and each body once a swipe.
func test_claws_cut_as_they_come_and_once() -> void:
	# head level with the bear's knees, 55 px ahead: under the slash as it starts, met as it ends
	var by := _wizard(Vector2.ZERO)
	by.facing = 1.0
	by.bear.begin()
	var who := _wizard(Vector2(55.0, 44.0))
	var box := Rect2(who.global_position - by.global_position + Vector2(-12.0, -74.0),
		Vector2(24.0, 74.0))
	var inside := func(pixels: PackedVector2Array) -> int:
		return Array(pixels).filter(func(p: Vector2) -> bool: return box.grow(-2.0).has_point(p)).size()
	assert_eq(inside.call(_bear_pixels(4, 1.0)), 0, "the first frame does not come to it")
	assert_gt(inside.call(_bear_pixels(5, 1.0)), 0, "the second does")
	var had := who.stamina
	by.bear.claw()
	var struck_at: Array[int] = []
	var last := had
	for tick in 45:
		by.bear.tick(1.0 / 60.0)
		if who.stamina < last:
			struck_at.append(tick)
			who.grace = 0  # (nothing but the claws' own count keeps a second cut off)
			last = who.stamina
	assert_eq(struck_at.size(), 1, "once")
	if struck_at.size() == 1:
		assert_between(struck_at[0], 24, 30, "in the sixth frame, not as the fifth begins")
	by.bear.end()
	who.free()
	by.free()


## A fist, claws and a golem's fist end at the first stone between.
func test_stone_stops_a_blow_of_the_body() -> void:
	for blow: String in ["punch", "claws", "golem's fist"]:
		for walled: bool in [true, false]:
			var by := _wizard(Vector2.ZERO)
			by.facing = 1.0
			var far := 40.0 if blow == "punch" else 60.0
			var who := _wizard(Vector2(far, 0.0))
			var wall: StoneWall = _wall(Vector2(far * 0.5 - 2.0, 10.0)) if walled else null
			await wait_physics_frames(60)  # (the wall rises)
			var had := who.stamina
			match blow:
				"punch": by.punch._land()
				"claws": by.bear._land()
				"golem's fist": by.golem._land_slam()
			assert_eq(who.stamina < had, not walled, "%s, %s" % [blow, "stone between" if walled
				else "nothing between"])
			if walled:
				wall.free()
			who.free()
			by.free()
	await wait_physics_frames(1)


## Where a wizard stands whose feet or side is `gap` clear of the Geyser's full column as it is
## drawn: 190 up, 46 across at the foot and 30% of that at the top. Over its top, and beside it well
## over the mound at its foot.
func _column_places(gap: float) -> Dictionary:
	var out := {"feet": Vector2(0.0, -190.0 - gap)}
	for side: float in [1.0, -1.0]:
		var far := 0.0  # how far from the middle a body must be to only touch it
		for k in 741:
			var up := 80.0 + k * 0.1  # a height at which the body and the column are both
			var into := up - 80.0
			var round := HALF_WIDE - into if into < HALF_WIDE else 0.0
			round = maxf(round, into - (TALL - HALF_WIDE))
			var body := sqrt(maxf(HALF_WIDE * HALF_WIDE - round * round, 0.0))
			far = maxf(far, 23.0 * lerpf(1.0, 0.3, pow(up / 190.0, 2.0)) + body)
		out["%s side" % ("right" if side > 0.0 else "left")] = Vector2(side * (far + gap), -80.0)
	return out


## Ahead of the wave's foot, and over its crest: nobody is behind to ask of (the rider is). The
## front rolls from the crest, 14 ahead, to its foot, 36 ahead, so how near a body can stand is
## worked out along that curve against the round foot of the body. (The wave lies on the ground as
## it is read, 4 px into it.)
func _wave_places(gap: float, way: float) -> Dictionary:
	var top := 24.0 * (1.0 + 0.06 * sin(6.0))  # (how high it stands a second into the ride)
	var far := 0.0
	for k in 101:
		var t := k / 100.0
		var at := 14.0 + 22.0 * sin(t * PI * 0.5)
		var high := top * cos(t * PI * 0.5) + 1.5 * sin(t * PI) - 4.0
		var low := clampf(HALF_WIDE - high, 0.0, HALF_WIDE)
		far = maxf(far, at + sqrt(HALF_WIDE * HALF_WIDE - low * low))
	return {"right side" if way > 0.0 else "left side": Vector2(way * (far + gap), 0.0),
		"feet": Vector2(way * 14.0, -(top - 4.0) - gap)}


## What stands on a foot: the middle of a row is the middle of the foot.
func _column_rows() -> Array[Dictionary]:
	var updraft := {"name": "Updraft", "reach": Rect2(-35.0, -520.0, 70.0, 520.0),
		"make": func(at: Vector2, _who: Wizard) -> Node: return _placed(Updraft.new(), at),
		"strike": func(air: Updraft, _at: Vector2, who: Wizard) -> void: air.touch(who),
		"landed": func(_air: Variant, who: Wizard) -> bool: return who.velocity.y < 0.0}
	var geyser := {"name": "Geyser's column", "danger": true,
		"places": _column_places,
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var jet := _placed(Geyser.new(), at) as Geyser
			jet._burst = true
			jet._age = jet.warning + Geyser.RISE + 0.01
			return jet,
		"strike": func(jet: Geyser, _at: Vector2, _who: Wizard) -> void: jet._carry_riders()}
	var mound := AtlasTexture.new()  # the mound under a column 46 across: the widest of the three
	mound.atlas = WaterPixels.MOUND
	mound.region = Rect2(72.0, 0.0, 72.0, 14.0)
	var welling := {"name": "Geyser's burst", "pushes": true,
		"pixels": _pixels([mound], Vector2(-36.0, -13.0)),
		"make": func(at: Vector2, _who: Wizard) -> Node: return _placed(Geyser.new(), at),
		"strike": func(jet: Geyser, _at: Vector2, _who: Wizard) -> void: jet._erupt()}
	# the wave full and at its flattest ripple: its front ends 36 ahead of the rider (a crest at 14,
	# rolling over 22 more) on flat ground, and stands about 24 high
	var surf := {"name": "Tide Surf", "pushes": true, "places": _wave_places.bind(1.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var wave := TideSurf.new()
			wave.caster = _striker(at)
			return _still(wave),
		"strike": func(wave: TideSurf, _at: Vector2, _who: Wizard) -> void:
			wave._age = 1.0
			wave._physics_process(0.0)}
	var surge := {"name": "Lava surge", "danger": true, "reach": Rect2(0.0, -90.0, 160.0, 100.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var lake := LavaSurge.new()
			lake.seconds = LavaSurge.BUBBLING + 1.0
			return _placed(lake, at),
		"strike": func(lake: LavaSurge, _at: Vector2, _who: Wizard) -> void:
			lake._physics_body(0.0),
		"landed": func(_lake: Variant, who: Wizard) -> bool: return who.burning_time > 0.0}
	var snow := {"name": "Blizzard's snow", "danger": true,
		"reach": Rect2(0.0, -50.0, 100.0, 150.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var cloud := Blizzard.new()
			cloud.polygon = PackedVector2Array([Vector2.ZERO, Vector2(100.0, 0.0),
				Vector2(100.0, 30.0), Vector2(0.0, 30.0)])
			_spell(cloud, "Blizzard", at)
			cloud._floors.fill(100.0)
			return cloud,
		"strike": func(cloud: Blizzard, _at: Vector2, who: Wizard) -> void: cloud.touch(who),
		"landed": func(_cloud: Variant, who: Wizard) -> bool: return who.slow_time > 0.0}
	var surf_left := surf.duplicate()
	surf_left["name"] = "Tide Surf to the left"
	surf_left["places"] = _wave_places.bind(-1.0)
	surf_left["make"] = func(at: Vector2, _who: Wizard) -> Node:
		var wave := TideSurf.new()
		wave.caster = _striker(at)
		wave.direction = -1.0
		return _still(wave)
	return [updraft, geyser, welling, surf, surf_left, surge, snow]


func _slam_row(in_air: bool, reach: Rect2) -> Dictionary:
	return {"name": "Slam in the air" if in_air else "Slam on the ground", "danger": true,
		"reach": reach,
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var slam := Slam.new()
			slam.in_air = in_air
			return _placed(slam, at),
		"strike": func(slam: Slam, _at: Vector2, _who: Wizard) -> void:
			slam._toss()
			slam._thrown = false,  # (it is danger while it gathers, and that is asked here)
		"landed": func(slam: Slam, who: Wizard) -> bool:
			return slam._taken.any(func(held: Dictionary) -> bool: return held["body"] == who)}


func _prison_row() -> Dictionary:
	return {"name": "Ice Prison", "reach": _box(30.0, 30.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var prison := IcePrison.new()
			prison.rect = Rect2(at - Vector2(30.0, 30.0), Vector2(60.0, 60.0))
			return prison,
		"strike": func(prison: IcePrison, _at: Vector2, _who: Wizard) -> void: _still(prison),
		"landed": func(_prison: Variant, who: Wizard) -> bool: return who.is_frozen()}


func test_round_areas() -> void:
	await _asked(_round_rows())


func test_swings() -> void:
	await _asked(_swing_rows())


func test_columns_and_boxes() -> void:
	var rows := _column_rows()
	rows.append_array([_slam_row(false, Rect2(-40.0, -40.0, 80.0, 40.0)),
		_slam_row(true, _box(40.0, 40.0)), _prison_row()])
	await _asked(rows)


## A tick played over asks the wind about where it and the wizard were then, and gets what the live
## tick got: a Headwind that has moved on since, and an Updraft.
func test_a_replay_through_a_headwind_and_an_updraft_gives_what_was_given() -> void:
	var at := _spot + Vector2(0.0, -400.0)
	var wind := _placed(Headwind.new(), at) as Headwind
	var air := _placed(Updraft.new(), at) as Updraft
	var who := _wizard(Vector2.ZERO)
	# (a head 2 px into the wind's circle, and feet 2 px short of clear of the column)
	for under: float in [170.0 + TALL - INTO, 170.0 + TALL + INTO]:
		who.global_position = at + Vector2(0.0, under)
		var was := wind.rewind_state()
		who.slow_time = 0.0
		wind.touch(who)
		var live := who.slow_time
		wind.global_position += Vector2(900.0, 0.0)
		who.replaying = true
		who.slow_time = 0.0
		wind.rewind_to(was)
		wind.touch(who)
		assert_eq(who.slow_time, live, "head %d px under its middle" % (under - TALL))
		assert_eq(live > 0.0, under < 170.0 + TALL)
		who.replaying = false
	for under: float in [INTO * -1.0, INTO]:
		who.global_position = at + Vector2(0.0, under + TALL)
		who.velocity = Vector2.ZERO
		air.touch(who)
		var live := who.velocity.y
		who.replaying = true
		who.velocity = Vector2.ZERO
		air.touch(who)
		assert_eq(who.velocity.y, live)
		assert_eq(live < 0.0, under < 0.0)
		who.replaying = false
	who.free()
	wind.free()
	air.free()


## A ring that a supposed wizard's head pokes into mutes the cast planned there.
func test_the_planner_hears_a_ring_that_its_head_would_be_in() -> void:
	var ring := _spot + Vector2(0.0, -400.0)
	assert_true(PlanWays.muted(ring + Vector2(0.0, 200.0 + TALL - INTO), [ring]))
	assert_false(PlanWays.muted(ring + Vector2(0.0, 200.0 + TALL + INTO), [ring]))


## The Geyser's figure for the AI is the widest of what is drawn: the mound at its foot.
func test_the_geysers_half_is_its_pictures() -> void:
	var mound := WaterPixels.column(46.0, 0.0, 0.3)
	assert_almost_eq(float(SpellData.spells["Geyser"].strikes["half"]),
		maxf(-mound.bounds.position.x, mound.bounds.end.x), 1.0)
