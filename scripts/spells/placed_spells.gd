class_name PlacedSpells
extends RefCounted

## The spells that appear where the stroke was drawn, or on the ground under it: a star, a hole, a
## wall of flame, a boulder, a skeleton. Each is a small recipe that
## is given the cast (see SpellCast) and lists itself in `recipes`.

const RAISED_HEALTH := 50  # what a skeleton raised from the dead has, always

var _arena: Arena


func _init(arena: Arena) -> void:
	_arena = arena


func recipes() -> Dictionary:
	return {
		"Earthquake": _earthquake, "Mirage": _mirage, "Raise Dead": _raise_dead,
			"Black Hole": _black_hole, "Firewall": _firewall, "Supernova": _supernova,
		"Flytrap": _flytrap, "Eclipse": _eclipse, "Decoy": _decoy, "Glowcap": _glowcap,
			"Moonbeam": _moonbeam, "Sinkhole": _sinkhole, "Silence": _silence,
		"Updraft": _updraft, "Stonefall": _stonefall, "Healing Spring": _healing_spring,
		"Berry Bush": _berry_bush, "Eagle": _eagle, "Bloodhound": _bloodhound,
		"Voodoo Doll": _voodoo_doll, "Fireworks": _fireworks, "Lodestone": _lodestone,
		"Bat Swarm": _bat_swarm, "Slam": _slam, "Shadow Cast": _shadow_cast,
	}


## The wind gathers on the ground under where the ^ was drawn, or round whoever is in the air there.
func _slam(c: SpellCast) -> void:
	var slam := Slam.new()
	slam.caster = c.caster
	var chosen := c.info if c.info.has("spot") else Slam.choose(c.caster, c.origin)
	slam.position = chosen["spot"]
	slam.in_air = chosen["in_air"]
	c.add(slam)


## A shadow's own copy of this does nothing: it stands there already.
func _shadow_cast(c: SpellCast) -> void:
	if c.caster != null and not c.caster is ShadowSelf:
		c.kept.append(ShadowSelf.stand(_arena, c.caster, c.origin, c.level))


## The doll is of the one named with the cast (see `Casting.by`), so every machine makes it of the
## same.
func _voodoo_doll(c: SpellCast) -> void:
	var of := VoodooDoll.named(_arena, String(c.info.get("of", "")),
		c.info.get("of_at", Vector2.INF))
	if of == null or not SpellTargets.affects(of):
		return
	var doll := VoodooDoll.new()
	doll.caster = c.caster
	doll.target = of
	c.add(doll)


## The rocket goes from the staff to the star that was drawn.
func _fireworks(c: SpellCast) -> void:
	var rocket := FireworkRocket.new()
	rocket.spell = c.spell
	rocket.caster = c.caster
	rocket.level = c.level
	rocket.target = c.origin
	rocket.level_spread = Spell.grown_for("Fireworks", "size", 1.0, c.level)
	rocket.dice = _arena.state.dice.branch()
	_arena.add_child(rocket)
	rocket.setup(c.spell, c.from_hand(), 0.0)


func _lodestone(c: SpellCast) -> void:
	var stone := Lodestone.new()
	stone.caster = c.caster
	stone.level = c.level
	_arena.add_child(stone)
	stone.setup(c.spell, c.from_hand(), c.aim)


func _bat_swarm(c: SpellCast) -> void:
	var swarm := BatSwarm.new()
	swarm.caster = c.caster
	swarm.aim = c.aim
	swarm.level = c.level
	swarm.position = c.from_hand()
	_arena.add_child(swarm)


func _earthquake(c: SpellCast) -> void:
	var quake := Earthquake.new()
	quake.caster = c.caster
	c.add(quake)


func _mirage(c: SpellCast) -> void:
	Mirage.conjure(_arena, _arena.landing(c.origin), c.grown("seconds", Mirage.LIFE))


func _black_hole(c: SpellCast) -> void:
	var hole := BlackHole.new()
	hole.position = c.origin
	c.add(hole)


## A wall of flame along the first line of the stroke (the ground), a column every little way, each
## standing on the ground beneath it.
func _firewall(c: SpellCast) -> void:
	var line := c.line()
	if line.size() < 3:
		return
	var x_from := line[0].x
	var x_to := line[1].x
	var columns := maxi(1, ceili(absf(x_to - x_from) / Firewall.SPACING))
	var wall := RefCounted.new()  # (the columns of one wall hit as one source)
	var wall_owed := {}  # the fractions of a hit the wall still owes each body: shared by its columns
	var wall_burned := {}
	for i in columns:
		var column := Firewall.new()
		column.cast_source = wall
		column.owed = wall_owed
		column.burned = wall_burned
		c.add(column)
		# looking for the ground from a little over the line, so that a stroke drawn in the ground still
		# stands the wall on it
		column.setup(c.spell,
			Vector2(lerpf(x_from, x_to, (i + 0.5) / columns), (line[0].y + line[1].y) * 0.5), 0.0)


func _supernova(c: SpellCast) -> void:
	var sun := Supernova.new()
	sun.position = c.origin
	c.add(sun)


func _flytrap(c: SpellCast) -> void:
	var trap := Flytrap.new()
	trap.position = c.origin
	trap.name = c.named("Flytrap")
	c.add(trap)


func _eclipse(c: SpellCast) -> void:
	var eclipse := Eclipse.new()
	eclipse.position = c.origin
	c.add(eclipse)


func _decoy(c: SpellCast) -> void:
	var decoy := Decoy.new()
	decoy.state = _arena.state
	decoy.position = _arena.landing(c.origin)
	decoy.name = c.named("Decoy")
	decoy.mine = c.caster == _arena.player
	if c.caster is Wizard:
		decoy.caster = c.caster
		decoy.look = c.caster.look
		# (the keys that walk it are on the record of its caster's tick, which is there)
		decoy.set_multiplayer_authority(c.caster.get_multiplayer_authority())
	# (its caster may have left, and it wears theirs still and has their familiar with it)
	decoy.look = c.told("look", decoy.look)
	var familiar: String = decoy.caster.ledger.familiar if decoy.caster != null else ""
	decoy.familiar = c.told("familiar", familiar)
	c.add(decoy)


func _glowcap(c: SpellCast) -> void:
	var cap := Glowcap.new()
	cap.name = c.named("Glowcap")
	cap.caster = c.caster
	cap.position = _arena.landing(c.origin)
	c.add(cap)


## It sprouts on the ground under where the circle was drawn.
func _berry_bush(c: SpellCast) -> void:
	var bush := BerryBush.new()
	bush.caster = c.caster
	bush.name = c.named("BerryBush")
	bush.position = _arena.landing(c.origin)
	c.add(bush)


## The eagle comes in over where the U began and takes whoever the cast named (see `Eagle.pick`):
## with no one in the U it does not come, and the stamina is spent all the same.
func _eagle(c: SpellCast) -> void:
	var line := c.line()
	var name: String = c.info.get("rider", Eagle.pick(_arena.get_tree(), line))
	var rider := _arena.get_node_or_null(NodePath(name)) as Wizard if name != "" else null
	if rider == null:
		if c.caster == _arena.player:
			FloatText.spawn(_arena, c.caster.center() + Vector2(0, -60), "Misfire", Color.GRAY, 0.9)
			Sfx.cue("casting", "misfire", c.caster.center(), -6.0)
		return
	var eagle: Eagle = load(Eagle.SCENE).instantiate()
	eagle.name = "Eagle_%s_%d" % [c.caster_name, c.number]
	eagle.caster = c.caster
	eagle.rider = rider
	var dx := line[line.size() - 1].x - line[0].x
	# (one made again after its caster left is told its side: see Eagle.standing)
	eagle.side = signf(dx) if dx != 0.0 or c.caster == null else c.caster.facing
	eagle.position = line[0] + Vector2(0.0, -80.0)
	eagle.puppet = rider.is_likeness()
	eagle.set_multiplayer_authority(rider.get_multiplayer_authority())
	c.add(eagle)


## The hound rises where its master stands and runs their errand; like a raised skeleton it is
## driven by the master's machine and only shown on the others.
func _bloodhound(c: SpellCast) -> void:
	if c.caster == null:
		return
	var master := c.caster
	var hound: Hound = load(Hound.SCENE).instantiate()
	hound.name = "Hound_%s_%d" % [master.name, c.number]
	hound.caster = master
	hound.puppet = master.is_likeness()
	hound.set_multiplayer_authority(master.get_multiplayer_authority())
	hound.position = _arena.ground_below(c.info["feet"] + Vector2(0.0, -8.0))
	c.add(hound)


func _moonbeam(c: SpellCast) -> void:
	var beam := Moonbeam.new()
	beam.position = _arena.landing(c.origin)
	c.add(beam)


func _silence(c: SpellCast) -> void:
	var silence := Silence.new()
	silence.global_position = c.origin
	c.add(silence)


## The water wells up out of the ground where the basin was drawn, and stays.
func _healing_spring(c: SpellCast) -> void:
	var spring := HealingSpring.new()
	spring.caster = c.caster
	spring.position = _arena.landing(c.origin)
	c.add(spring)


func _updraft(c: SpellCast) -> void:
	var updraft := Updraft.new()
	updraft.global_position = c.origin
	c.add(updraft)


## The pit opens under the middle of the U, the shape of the line where it was drawn.
func _sinkhole(c: SpellCast) -> void:
	var hole := Sinkhole.new()
	var drawn := c.line()
	if drawn.size() > 1:
		var ridges: MountainRidges = _arena.get_tree().get_first_node_in_group("ridges") as MountainRidges
		var pit := Motion.of_level("Sinkhole", "pit", c.level)
		var fit := Sinkhole.fit(_arena.get_world_2d(), drawn, pit, 17, ridges)
		hole.ridge = fit["ridge"]
		hole.half_width = fit["half_width"]
		hole.depth = fit["depth"]
		hole.profile = fit["profile"]
		hole.global_position = fit["spot"]
	else:
		hole.global_position = SpellTargets.surface_over(_arena.get_world_2d(), c.origin)
	hole.ground = _arena.terrain()
	c.add(hole)


## A boulder falls from where the circle was drawn, its top at the top of the circle, onto the
## ground under it, and stays where it lands, as a loose rock. How hard it hits
## is how fast it falls.
func _stonefall(c: SpellCast) -> void:
	var boulder := Boulder.new()
	boulder.name = c.named("Boulder")
	boulder.earth = _arena.earth_texture()
	boulder.caster = c.caster
	var hangs_at := c.origin
	if c.info.has("rect"):
		hangs_at = Vector2(c.origin.x, c.info["rect"].position.y + Boulder.RADIUS)
	boulder.global_position = _arena.lifted_out_of_rock(hangs_at)
	c.add(boulder)


## A skeleton rises from the ground for a wizard. It is named after the wizard and the cast, which
## are the same on every machine, so the machines can tell each
## other about it; the machine that drives the wizard drives it, and the others only show it.
func _raise_dead(c: SpellCast) -> void:
	if c.caster == null:
		return  # (held up by a will that has left)
	# (a shadow's skeleton serves the one the shadow is of, and outlasts the shadow)
	var master: Wizard = c.caster.master if c.caster is ShadowSelf else c.caster
	var feet := _arena.landing(c.origin)
	var risen: Mob = Arena.MOB_SCENE.instantiate()
	risen.kind = "basic"
	risen.master = master
	risen.roams = true
	risen.rises = not c.late  # raised from its grave: it climbs out of the ground
	risen.puppet = master.is_likeness()
	risen.name = "Raised_%s_%d" % [c.caster.name, c.number]
	risen.position = feet
	risen.set_multiplayer_authority(master.get_multiplayer_authority())
	_arena.add_child(risen)
	var health := roundi(c.grown("health", RAISED_HEALTH))
	risen.max_hp = health
	risen.hp = health
	risen.hit_bonus = roundi(c.grown("harm", 0.0))
	Fx.burst(_arena, feet, SpellData.SCHOOL_COLORS["Blood"], 12, 110.0, 0.5, true)
	Sfx.cue("Raise Dead", "rise", feet, -4.0)
