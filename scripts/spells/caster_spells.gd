class_name CasterSpells
extends RefCounted

## The spells that work on the caster or pour out of them: a shield, a fall made slow, a step along
## the stroke, a breath of fire, a blade, a change of shape.
## Each is a small recipe that is given the cast (see SpellCast) and lists itself in `recipes`.

const BARRIER_SECONDS := 6.0
const STEP_DAMAGE := 8


var _arena: Arena


func _init(arena: Arena) -> void:
	_arena = arena


func recipes() -> Dictionary:
	return {
		"Featherfall": _featherfall, "Rocket Jump": _rocket_jump, "Flaming Sphere": _flaming_sphere,
			"Barrier": _barrier, "Shadow Step": _shadow_step,
		"Fire Breath": _fire_breath, "Spore Puff": _spore_puff, "Water Jet": _water_jet, "Flare": _flare,
			"Dancing Lights": _dancing_lights, "Jolt": _jolt, "Bathe": _bathe, "Headwind": _headwind,
			"Eldritch Blast": _eldritch_blast, "Scythe": _scythe, "Tide Surf": _tide_surf,
		"Sneak": _sneak, "Obsidian Armor": _obsidian_armor, "Wild Shape": _wild_shape, "Golem": _golem,
			"Adrenaline": _adrenaline, "Thorn Whip": _thorn_whip, "Crimson Veil": _crimson_veil,
		"Hunter's Mark": _hunters_mark, "Cauterize": _cauterize, "Breathe": _breathe,
			"Mud Mask": _mud_mask, "Octopus": _octopus,
	}


## The arms rise round the caster; a new one takes the place of the old.
func _octopus(c: SpellCast) -> void:
	if c.caster == null:
		return
	for old: Node in _arena.get_tree().get_nodes_in_group("held_up"):
		if old is Octopus and old.caster == c.caster:
			old.end()
	var arms := Octopus.new()
	arms.caster = c.caster
	c.add(arms)


## The wounds are seared shut.
func _cauterize(c: SpellCast) -> void:
	SelfMending.cauterize(c.caster, SpellData.spells["Cauterize"].heal_at(c.level))


## The wizard breathes deeply and mends.
func _breathe(c: SpellCast) -> void:
	SelfMending.breathe(c.caster, SpellData.spells["Breathe"].heal_at(c.level))


## The wizard is covered in healing mud.
func _mud_mask(c: SpellCast) -> void:
	SelfMending.mud_mask(c.caster, SpellData.spells["Mud Mask"].heal_at(c.level))


func _featherfall(c: SpellCast) -> void:
	Featherfall.cast(c.caster, c.level)


func _rocket_jump(c: SpellCast) -> void:
	RocketJump.cast(c.caster, c.level)


func _flaming_sphere(c: SpellCast) -> void:
	var ball := FlamingSphere.new()
	ball.caster = c.caster
	ball.direction = c.side()
	# conjured at the gem, and it drops to the ground and rolls; with a wall or someone in between, in
	# the caster's own body (see SpellCast.start_of), or origin if hidden likeness (#308)
	ball.global_position = c.origin if WizardNet.hidden_likeness(c.caster) else c.start()
	c.add(ball)


## Barrier wraps the caster rather than appearing somewhere in the world.
func _barrier(c: SpellCast) -> void:
	WizardStatus.raise_shield(c.caster, c.grown("seconds", BARRIER_SECONDS))


## The fire pours out of the caster, toward the cone's open end.
func _fire_breath(c: SpellCast) -> void:
	var breath := FireBreath.new()
	breath.dice = _arena.state.dice.branch()
	breath.caster = c.caster
	breath.turned_at_cast = c.turned_at_cast()
	breath.aim = c.aim
	breath.spread = c.info.get("spread", 0.8)
	breath.reach = c.info.get("reach", 160.0)
	c.add(breath)


## The spores pour out of the caster, toward the cone's open end, like Fire Breath.
func _spore_puff(c: SpellCast) -> void:
	var spores := SporePuff.new()
	spores.dice = _arena.state.dice.branch()
	spores.caster = c.caster
	spores.turned_at_cast = c.turned_at_cast()
	spores.aim = c.aim
	spores.spread = c.info.get("spread", 0.8)
	spores.reach = c.info.get("reach", 160.0)
	c.add(spores)


## The water pours out of the caster, toward the cone's open end.
func _water_jet(c: SpellCast) -> void:
	var jet := WaterJet.new()
	jet.dice = _arena.state.dice.branch()
	jet.caster = c.caster
	jet.turned_at_cast = c.turned_at_cast()
	jet.aim = c.aim
	jet.spread = c.info.get("spread", 0.5)
	jet.reach = c.info.get("reach", 190.0)
	c.add(jet)


## The flare hovers by the caster and follows them wherever it was drawn.
func _flare(c: SpellCast) -> void:
	var flare := Flare.new()
	flare.name = c.named("Flare")
	flare.caster = c.caster
	c.add(flare)


## The lights dance round the caster and keep to them.
func _dancing_lights(c: SpellCast) -> void:
	var lights := DancingLights.new()
	lights.dice = _arena.state.dice.branch()
	lights.caster = c.caster
	c.add(lights)


## The bolt leaves the staff the way the stroke ran.
func _jolt(c: SpellCast) -> void:
	var bolt := Jolt.new()
	bolt.caster = c.caster
	bolt.aim = c.aim
	bolt.position = c.start()
	c.add(bolt)


## The lash leaves the staff the way the stroke ran.
func _thorn_whip(c: SpellCast) -> void:
	var whip := ThornWhip.new()
	whip.caster = c.caster
	c.add(whip)
	whip.setup(c.spell, c.start(), c.aim)


## The shower falls on the caster.
func _bathe(c: SpellCast) -> void:
	var shower := Bathe.new()
	shower.caster = c.caster
	c.add(shower)


## The wind blows out from the caster and goes with them.
func _headwind(c: SpellCast) -> void:
	var wind := Headwind.new()
	wind.caster = c.caster
	c.add(wind)


func _eldritch_blast(c: SpellCast) -> void:
	var blast := EldritchBlast.new()
	blast.caster = c.caster
	blast.aim = c.aim
	blast.position = c.start()
	c.add(blast)


func _scythe(c: SpellCast) -> void:
	var swing := Scythe.new()
	swing.caster = c.caster
	# The crescent was drawn to one side of the wizard: they swing that way (as a breath of fire turns
	# them), not the way they last walked.
	swing.facing = SpellCast.turns_to(SpellData.spells[c.spell], c.origin, c.aim, c.caster)
	c.caster.pose.stand_turned(swing.facing)
	swing.hand = c.start()  # the handle is taken up at the staff's gem (see SpellCast.start_of)
	c.add(swing)


func _tide_surf(c: SpellCast) -> void:
	if c.caster == null:  # (made again after its rider left the game: there is no one to carry)
		return
	var surf := TideSurf.new()
	surf.caster = c.caster
	surf.ground = _arena.terrain()
	surf.direction = c.side()
	surf.carried = c.told("carried", surf.carried)
	c.add(surf)


func _sneak(c: SpellCast) -> void:
	WizardStatus.fade_from_sight(c.caster, 20.0)
	if WizardNet.hidden_likeness(c.caster):
		return
	# (the same sound as before, now the spell's own)
	Sfx.cue("Sneak", "fade", c.caster.center(), -6.0)
	Fx.burst(_arena, c.caster.center(), SpellData.SCHOOL_COLORS["Shadow"], 14, 90.0, 0.5, true)


func _obsidian_armor(c: SpellCast) -> void:
	WizardStatus.raise_obsidian(c.caster,
		Motion.number_level("Obsidian Armor", "state", "for", c.level))
	if WizardNet.hidden_likeness(c.caster):
		return
	Fx.burst(_arena, c.caster.center(), Color(0.45, 0.4, 0.6), 16, 120.0, 0.5, true)
	Sfx.cue("Obsidian Armor", "glass", c.caster.center())


func _wild_shape(c: SpellCast) -> void:
	c.caster.bear.begin(c.grown("stamina", WildShape.STAMINA))


func _golem(c: SpellCast) -> void:
	c.caster.golem.begin(c.level)


func _adrenaline(c: SpellCast) -> void:
	WizardStatus.grant_adrenaline(c.caster, c.grown("seconds", 10.0))
	if WizardNet.hidden_likeness(c.caster):
		return
	Fx.burst(_arena, c.caster.center(), SpellData.SCHOOL_COLORS["Blood"], 14, 150.0, 0.5, true)
	Sfx.cue("Adrenaline", "heartbeat", c.caster.center())


func _crimson_veil(c: SpellCast) -> void:
	if not c.caster.is_likeness():
		# (the machine that takes the blows keeps the count, and tells the others: see WizardNet.share)
		c.caster.veil = c.grown_int("blows", Wizard.VEIL_BLOWS)
	if WizardNet.hidden_likeness(c.caster):
		return
	Fx.burst(_arena, c.caster.center(), SpellData.SCHOOL_COLORS["Blood"], 16, 120.0, 0.5, true)
	Sfx.cue("Crimson Veil", "blood", c.caster.center(), -4.0)


func _hunters_mark(c: SpellCast) -> void:
	if c.caster.brain != null:
		# a brain has no arrow to follow: the scent shows it a wizard who has faded from sight. (Asked
		# before whose screen it is: on the dedicated server a brain plays the arena's own player)
		c.caster.brain.catch_scent(c.grown("seconds", HuntersMark.SECONDS))
		return
	if c.caster != _arena.player:
		if Net.dedicated and c.caster.peer != 0:
			# a person's mark under the dedicated server: their own machine draws the arrow, and the
			# server must go on telling it of the one it points to (see Interest.hunt)
			Net.interest.hunt(c.caster.peer, c.grown("seconds", HuntersMark.SECONDS))
		return
	if HuntersMark.nearest_other(_arena.get_tree(), _arena.player.center(), _arena.player) == null:
		return
	for old in _arena.get_tree().get_nodes_in_group("hunts"):
		old.queue_free()
	var hunt := HuntersMark.new()
	hunt.caster = _arena.player
	c.add(hunt)
	Sfx.cue("Hunter's Mark", "heartbeat", _arena.player.center(), -4.0)


## Shadow Step: the caster slips along the stroke, stopping short of walls, so it starts from the
## caster, not the stroke. Whoever is in the way takes damage,
## the caster aside.
func _shadow_step(c: SpellCast) -> void:
	var caster := c.caster
	var dir := Vector2.from_angle(c.aim)
	var start: Vector2 = caster.global_position
	# the longest step: the carry's most, grown with the level (see Spell.levels "reach")
	var most := c.grown("reach", float(Motion.of("Shadow Step", "carry")["most"]))
	var end := start + dir * minf(float(c.info.get("length", 0.0)), most)
	var query := PhysicsRayQueryParameters2D.create(start + Vector2(0, -20), end + Vector2(0, -20))
	query.collision_mask = 1
	var hit := _arena.get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit["position"] + Vector2(0, 20) - dir * 16.0
	end.x = clampf(end.x, _arena.gen.left_edge() + 14.0, _arena.gen.right_edge() - 14.0)
	end = _out_of_rock(start, end)
	var blow := RefCounted.new()  # (one step is one source of harm: see Wizard.take_damage)
	for body in _swept_by(caster, end - start):
		SpellTargets.hurt(body, STEP_DAMAGE, "Shadow", false, false, caster, true, blow)
	var color: Color = SpellData.SCHOOL_COLORS["Shadow"]
	WizardMotion.free_from_ground(caster)  # a blink moves you out of the ground too
	caster.global_position = end
	caster.reset_physics_interpolation()
	caster.velocity = Vector2.ZERO
	Fx.step_swirl(_arena, start, end, color, 60.0, 24.0, 12, 120.0)
	Sfx.cue("Shadow Step", "dark_whoosh", end, -2.0)  # a low whoosh like the other Shadow spells


## Every body but the caster that the caster's own hitbox passes over on the way along `motion`:
## it is the body that goes, so all of it strikes.
func _swept_by(caster: Wizard, motion: Vector2) -> Array:
	var struck := []
	var own := Touching.of(caster)
	for body in SpellTargets.all(_arena.get_tree()):
		if body != caster and own.passes(motion, body):
			struck.append(body)
	return struck


## The last spot on the way from start to end where a body fits: feet, middle and head all clear of
## the ground. A step never ends inside rock, so it never
## leaves anyone stuck.
func _out_of_rock(start: Vector2, end: Vector2) -> Vector2:
	var steps := maxi(1, int(start.distance_to(end) / 8.0))
	for i in range(steps, -1, -1):
		var at := start.lerp(end, float(i) / steps)
		var free := true
		for lift in [-4.0, -36.0, -70.0]:
			var probe := PhysicsPointQueryParameters2D.new()
			probe.position = at + Vector2(0.0, lift)
			probe.collision_mask = 1
			if not _arena.get_world_2d().direct_space_state.intersect_point(probe, 1).is_empty():
				free = false
				break
		if free:
			return at
	return start
