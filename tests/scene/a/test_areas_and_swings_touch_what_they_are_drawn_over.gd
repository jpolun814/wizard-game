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
	var ball := {"name": "Lava ball's splash", "reach": Rect2(-30.0, -42.0, 60.0, 60.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var lava := LavaBall.new()
			lava.burns_ground = false
			return _placed(lava, at),
		"strike": func(lava: LavaBall, at: Vector2, _who: Wizard) -> void: lava._land(at, at)}
	return [clap, blast, scorch, push, headwind, silence, octopus, rock, ball]


## A half circle in front of the caster, whose middle is the picture's middle.
func _scythe_row(facing: float) -> Dictionary:
	return {"name": "Scythe facing %d" % int(facing), "danger": true,
		"reach": Rect2(minf(0.0, facing * 170.0), -170.0, 170.0, 340.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var swing := Scythe.new()
			swing.caster = _striker(at - WizardShow.center_offset())
			swing.caster.facing = facing
			return swing,
		"strike": func(swing: Scythe, _at: Vector2, _who: Wizard) -> void: _still(swing)}


## A fist: from the striker's middle forward by its reach. `half` is half its height.
func _fist_row(name: String, facing: float, reach: float, half: float,
	strike: Callable) -> Dictionary:
	return {"name": name, "reach": Rect2(minf(0.0, facing * reach), -half, reach, half * 2.0),
		"make": func(at: Vector2, _who: Wizard) -> Wizard:
			var striker := _wizard(Vector2.ZERO)  # (the row frees it: it is the effect)
			striker.global_position = at + Vector2(0.0, TALL * 0.5)
			striker.facing = facing
			return striker,
		"strike": func(striker: Wizard, _at: Vector2, _who: Wizard) -> void: strike.call(striker)}


func _swing_rows() -> Array[Dictionary]:
	var punch := func(by: Wizard) -> void: by.punch._land()
	return [
		_scythe_row(1.0), _scythe_row(-1.0),
		# half a fist's height: how far apart in height two wizards are struck at, less half a wizard
		_fist_row("Punch", 1.0, 46.0, 13.0, punch),
		_fist_row("Punch to the left", -1.0, 46.0, 13.0, punch),
		_fist_row("Claws", 1.0, 80.0, 23.0, func(by: Wizard) -> void: by.bear._land()),
		_fist_row("Golem's fist", 1.0, 90.0, 43.0, func(by: Wizard) -> void: by.golem._land_slam()),
		_fist_row("Golem's smash", -1.0, 130.0, 43.0,
			func(by: Wizard) -> void: by.golem._land_smash()),
	]


## A fist, claws and a golem's fist end at the first stone between.
func test_stone_stops_a_blow_of_the_body() -> void:
	for blow: String in ["punch", "claws", "golem's fist"]:
		for walled: bool in [true, false]:
			var by := _wizard(Vector2.ZERO)
			by.facing = 1.0
			var far := 50.0 if blow == "punch" else 80.0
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


## What stands on a foot: the middle of a row is the middle of the foot.
func _column_rows() -> Array[Dictionary]:
	var updraft := {"name": "Updraft", "reach": Rect2(-35.0, -520.0, 70.0, 520.0),
		"make": func(at: Vector2, _who: Wizard) -> Node: return _placed(Updraft.new(), at),
		"strike": func(air: Updraft, _at: Vector2, who: Wizard) -> void: air.touch(who),
		"landed": func(_air: Variant, who: Wizard) -> bool: return who.velocity.y < 0.0}
	var geyser := {"name": "Geyser's column", "danger": true,
		"reach": Rect2(-23.0, -190.0, 46.0, 190.0),
		"make": func(at: Vector2, _who: Wizard) -> Node:
			var jet := _placed(Geyser.new(), at) as Geyser
			jet._burst = true
			jet._age = jet.warning + Geyser.RISE + 0.01
			return jet,
		"strike": func(jet: Geyser, _at: Vector2, _who: Wizard) -> void: jet._carry_riders()}
	var welling := {"name": "Geyser's burst", "pushes": true,
		"reach": Rect2(-23.0, -14.0, 46.0, 14.0),
		"make": func(at: Vector2, _who: Wizard) -> Node: return _placed(Geyser.new(), at),
		"strike": func(jet: Geyser, _at: Vector2, _who: Wizard) -> void: jet._erupt()}
	return [updraft, geyser, welling]


func test_round_areas() -> void:
	await _asked(_round_rows())


func test_swings() -> void:
	await _asked(_swing_rows())


func test_columns_and_boxes() -> void:
	await _asked(_column_rows())
