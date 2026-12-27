class_name MoveWorld
extends RefCounted

## What the wizard can read of the world from where it stands, for its moves: the ground it has
## seen, where it may stand, and which stroke casts what. Each takes the MoveDo it is for (`go`) and
## reads its wizard and brain. The chants made so far are kept on the match, not here.

## The ground for a way between two tiles: the world's, and when something solid it can see stands
## there that the world's ground has not got, the piece round about
## with that filled in.
static func ground_seen(go: MoveDo, from: Vector2i, to: Vector2i) -> MoveMap:
	var ground := go.wizard.nav.ground()
	var box := Rect2i(from, Vector2i.ONE).expand(to).grow_individual(MoveDo.AROUND.x, MoveDo.AROUND.y,
		MoveDo.AROUND.x,
		MoveDo.AROUND.y)
	var view := go.wizard.eyes.rect()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(MoveMap.TILE, MoveMap.TILE) * 0.7
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1
	var space := go.wizard.get_world_2d().direct_space_state
	var more: Array[Vector2i] = []
	# rock it has not seen is not counted on: a place to stand or a wall is only what it has looked
	# at (docs/handoff/28_server_bot_audit.md, R101)
	var unseen := {}
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			var middle := (Vector2(x, y) + Vector2(0.5, 0.5)) * MoveMap.TILE
			if not MoveQueries.knows(go.brain, middle):
				if ground.solid(Vector2i(x, y)) and Vector2i(x, y) != from and Vector2i(x, y) != to:
					unseen[Vector2i(x, y)] = true
				continue
			var tile := Vector2i(x, y)
			if not view.has_point(middle):
				# (off its screen, the ground is as it was when it last looked)
				var was: Variant = go.brain.explore.rock.get(tile)
				if was == null:
					# (a tile of a seen square that no screen it noted ever showed is not seen)
					if ground.solid(tile) and tile != from and tile != to:
						unseen[tile] = true
				elif bool(was) != ground.solid(tile):
					if bool(was):
						more.append(tile)
					else:
						unseen[tile] = true
				continue
			if ground.solid(tile):
				continue
			query.transform = Transform2D(0.0, middle)
			# (the ground's own rock is smooth and spills past its tiles at a face: it is not something
			# standing there)
			if (space.intersect_shape(query,
					4).any(func(hit: Dictionary) -> bool:
					return not (hit["collider"] as Node).is_in_group(&"ground_bodies"))):
				more.append(Vector2i(x, y))
	return ground if more.is_empty() and unseen.is_empty() else ground.with_more(box, more, unseen)

## The stroke of a cast drawn by its gesture, from the middle of the wizard and its feet.
static func gesture_stroke(go: MoveDo, spell: Spell, cast: Dictionary, middle: Vector2,
		feet: Vector2) -> PackedVector2Array:
	match spell.gesture:
		"flick":
			var most: float = Motion.of_level(spell.spell_name, "carry", cast["level"]).get("most", 0.0)
			var far: float = cast["far"]
			var line := BrainStrokes.line(middle,
				middle + (cast["way"] as Vector2) * (far * MoveDo.FULL_STROKE if far >= most - 1.0 else far))
			return go.brain.hand.fitted(line) if spell.targeting == "directional" else line
		"circle_push":
			return go.brain.hand.push_stroke(middle, cast["way"])
		# as tall as it likes to draw one, and no taller than there is screen over its feet to draw on (a
		# view that sits low leaves less)
		"vine":
			var picture := GestureTemplates.preview_points("vine")
			var room: float = feet.y - go.wizard.eyes.rect().position.y - MoveDo.SCREEN_EDGE
			# (the picture is put down by its middle, 75 of its own units over the feet)
			var scale := minf(MoveDo.VINE_SCALE,
					room / (75.0 + GestureTemplates.bounds(picture).size.y * 0.5))
			return BrainStrokes.offset(picture, Vector2(middle.x + 50.0 * scale, feet.y - 75.0 * scale),
				scale)
		"feather":
			return go.brain.hand.tend_stroke(spell.spell_name, Vector2.ZERO)
	return BrainStrokes.offset(BrainShapes.drawn(spell), middle, 1.0)

## The stroke of a spell that is to reach a point: along a line to it, out of the mouth toward it,
## or drawn over it, as the spell is aimed.
static func stroke_at(go: MoveDo, spell: Spell, point: Vector2) -> PackedVector2Array:
	return BrainAim.ending_beside(go.brain, spell, point, _shape_at(go, spell, point))


static func _shape_at(go: MoveDo, spell: Spell, point: Vector2) -> PackedVector2Array:
	var middle := go.wizard.center()
	var way := BrainAim.way(go.brain, spell, point).normalized()
	match spell.targeting:
		"cone":
			return go.brain.hand.breath_stroke(spell, point)
		"angled":
			return go.brain.hand.push_stroke(point, Vector2(signf(way.x), 0.0))
		"pointed":
			return BrainStrokes.pointed(spell, middle, way.angle())
		"directional":
			if spell.gesture == "flick":
				return BrainStrokes.line(middle, middle + way * BrainShapes.FLICK)
			var shape := GestureTemplates.preview_points(spell.gesture)
			# (only the side matters, seen from the body: a mark may be nearer than where it starts)
			if point.x < middle.x:
				for k in shape.size():
					shape[k].x = -shape[k].x
			return BrainStrokes.offset(shape, middle, BrainShapes.drawn_size(spell))
	return BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture),
		point + Vector2(0.0, -70.0), BrainShapes.drawn_size(spell))

## The place to stand on a side of a tile (-1 or 1), within so many columns, that would take least:
## what is walked through to it, and what lies there for as long
## as one stays (until a cast is next due). NONE when none takes less than staying does.
static func safe_beside(go: MoveDo, tile: Vector2i, side: int, columns: int) -> Vector2i:
	var ground := go.wizard.nav.ground()
	var row := tile.y
	var stay := 1.0 / BrainPriors.num("cast_rate")
	var walked := 0.0
	var time := 0.0  # seconds into the walk
	var best := WorldNav.NONE
	var least: float = go.brain.threat.hazard_at(MoveMap.feet(tile)) * stay
	for k in range(1, columns + 1):
		for dy in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6, -7, 7]:
			var there := Vector2i(tile.x + side * k, row + dy)
			if ground.can_stand(there) and MoveQueries.knows(go.brain, MoveMap.feet(there)):
				var harm: float = go.brain.threat.hazard_at(MoveMap.feet(there))
				if walked + harm * stay < least:
					least = walked + harm * stay
					best = there
				var paces := go.brain.picture.paces()
				var long := paces.seconds(MoveMap.TILE, time)
				time += long
				walked += harm * long
				row = there.y
				break
	return best

## The place to stand nearest one it has not seen that it has: as far as it knows of, on the
## straight line there.
static func toward(go: MoveDo, to: Vector2i, from: Vector2i) -> Vector2i:
	if MoveQueries.knows(go.brain, MoveMap.feet(to)):
		return to
	var ground := go.wizard.nav.ground()
	var steps := maxi(absi(to.x - from.x), absi(to.y - from.y))
	for k in range(steps, 0, -1):
		var at := Vector2i(Vector2(from).lerp(Vector2(to), float(k) / steps).round())
		for dy in [0, 1, -1, 2, -2, 3, -3, 5, -5, 7, -7]:
			var there := at + Vector2i(0, dy)
			if (ground.can_stand(there) and MoveQueries.knows(go.brain, MoveMap.feet(there))
					and not MoveQueries.harms(go.brain, there)):
				return there
	return to

## The tile it stands on, as the map has it.
static func standing_on(go: MoveDo) -> Vector2i:
	if not go.wizard.is_on_floor():
		return WorldNav.NONE
	var ground := go.wizard.nav.ground()
	var tile := Vector2i(floori(go.wizard.global_position.x / MoveMap.TILE),
		floori((go.wizard.global_position.y - 4.0) / MoveMap.TILE))
	for off: Vector2i in [Vector2i.ZERO, Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0),
		Vector2i(1, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0,
		2)]:
		if ground.can_stand(tile + off):
			return tile + off
	return WorldNav.NONE

## Where on a tile it stands to begin: the middle, but a little in from a drop, whose edge is
## rounded off and would slide it over.
static func spot(go: MoveDo, tile: Vector2i) -> float:
	var ground := go.wizard.nav.ground()
	var x := MoveMap.feet(tile).x
	for dir: int in [-1, 1]:
		if not ground.walks_on(tile,
			dir) and not ground.solid(tile + Vector2i(dir, 0)) and ground.walks_on(tile, -dir):
			x -= dir * MoveDo.EDGE
	return x

## The Spell that stands for a chant. Each is made once and kept on the match's state (see
## MatchState.chants); it is built only from constant chant data, so keeping it is harmless.
static func said(wizard: Wizard, id: String) -> Spell:
	var arena := Arena.of(wizard)
	if arena == null:
		return _chant_spell(id)  # (no match: nothing is kept)
	MatchHost.hold_state(arena)
	var kept: Dictionary = arena.state.chants
	if not kept.has(id):
		kept[id] = _chant_spell(id)
	return kept[id]


static func _chant_spell(id: String) -> Spell:
	var spell := Spell.new()
	spell.spell_name = MoveDo.CHANT + id
	spell.cost = 0.0
	spell.parts.assign(RitualInput.RITUALS[id]["parts"])
	return spell

## The strength a cast of a way takes, at the level the way was planned with.
static func dear(cast: Dictionary) -> float:
	var spell: Spell = cast["spell"]
	return spell.cost_at({"radius": spell.size_unit, "length": cast["far"],
		"line": PackedVector2Array([Vector2.ZERO, Vector2(spell.size_unit, 0.0)])}, cast["level"])

## How long from deciding on a stroke until its spell goes off: the drawing, and the two physics
## steps the game takes over it (one to take it in hand, one to
## let it off). The planner reckons with it; falling, those steps are the difference between making
## a ledge and not.
static func until_it_goes_off(go: MoveDo, spell: Spell) -> float:
	return MoveQueries.draw_time(go.brain, spell) + 2.0 / Engine.physics_ticks_per_second

## A leg that begins with a leap, and not with a spell.
static func leaps(leg: PlanLeg) -> bool:
	return not leg.holds.is_empty() and leg.holds[0].get("leap", false)


static func kit(go: MoveDo) -> Dictionary:
	var spells := MoveQueries.spells_held(go.brain)
	# each spell's level in the book it casts from (a chant is not levelled: 1)
	var levels := {}
	for spell: Spell in spells:
		levels[spell.spell_name] = maxi(1, go.wizard.ledger.level(spell.spell_name))
	var silence_pts: Array[Vector2] = []
	for ring: Sighting in go.brain.notice.known(&"silences"):
		silence_pts.append(ring.global_position)
	var paces := go.brain.picture.paces()
	var out := {"failed": go.failed.duplicate(), "silence_pts": silence_pts,
		"pace": paces.at(), "paces": paces,
		"middle": WizardShow.center_offset(), "fallen": go.brain.travel.fallen.duplicate(),
		"spells": spells, "levels": levels,
		"stamina": go.wizard.stamina, "most": go.wizard.max_stamina,
		"draw": func(spell: Spell) -> float: return MoveWorld.until_it_goes_off(go, spell),
		"keep": 0.0}
	out["perils"] = (go.brain.notice.perils_known().filter(func(node: Object) -> bool:
			return not (node.has_method("peril_kind") and WizardStatus.proof_against(go.wizard,
				node.peril_kind()))))
	# points a second of its way is worth
	out["second"] = maxf(go.brain.goals.rate, go.brain.goals.explore_rate())
	out["stam_v"] = go.brain.stamina_value.snapshot_v()
	out["stam_cur"] = go.wizard.stamina
	out["stam_inf"] = go.wizard.infinite_time > 0.0
	# the share of all it has that getting there is worth
	out["worth"] = (1.0 if go.desperate
			else clampf(go.brain.goals.rate * (BrainPriors.num("fight_seconds")
			+ go.brain.goals.progress.lost_now()) / maxf(go.wizard.max_stamina, 1.0), 0.0, 1.0))
	out["knows_view"] = go.wizard.eyes.rect()
	out["knows_seen"] = go.brain.explore.seen.duplicate()
	return out


## How much of the leg's time was spent before the flight began (the stroke and the settling), for a
## leg that began with a cast.
static func lead(leg: PlanLeg) -> float:
	if leaps(leg) or leg.casts.is_empty():
		return 0.0
	return float(leg.holds[0].get("lead", 0.0)) if not leg.holds.is_empty() else 0.0
