class_name SpellSpawner
extends RefCounted

## Turns a spell that has been drawn and paid for into the thing it makes in the world. Every
## wizard's spells come through `spawn`, whoever plays them: the
## arena keeps the wizards, the ritual and the screen, and this keeps what each spell conjures and
## where it lands.
##
## A spell has a recipe if its making is more than "a new effect of the kind its resource names":
## the recipes are in four tables, by what the spell does
## (at the caster, at someone, in a place, from a shape). The rest are simple effects (see
## SpellEffect), made the same way for each.


# the spells whose shape says where they go (also asked where a V or a peak can stand)
var shapes: ShapeSpells
var _arena: Arena
# the four tables of recipes, kept so that what they hand out stays alive
var _tables: Array[RefCounted] = []
var _recipes := {}  # spell name -> what makes it: a Callable that is given the cast


func _init(arena: Arena) -> void:
	_arena = arena
	shapes = ShapeSpells.new(arena)
	_tables = [CasterSpells.new(arena), AimedSpells.new(arena), PlacedSpells.new(arena), shapes]
	for table in _tables:
		_recipes.merge(table.recipes())


func spawn(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	caster_node: Wizard) -> void:
	var cast := SpellCast.new(_arena, spell, targeting, origin, aim, info, caster_node)
	# a level is the copies the caster holds (a likeness, an AI tool or the lab casts with no ledger:
	# level 1)
	if caster_node != null and is_instance_valid(caster_node) and caster_node.ledger != null:
		cast.level = maxi(1, caster_node.ledger.level(spell))
	cast.level = Caster.level_for(cast.level, info)  # a charged cast is one level higher (and cheaper)
	_record(cast)
	if caster_node is ShadowSelf:
		(caster_node as ShadowSelf).show_spell(spell, float(info.get("facing", 0.0)))
	_trace_from_staff(cast)
	var measured := info.duplicate(true)  # (as the recipe gets it, for one who comes in later)
	measured.erase("leeched")
	measured.erase("ahead")
	var made := make(cast)
	caster_node.made[spell] = made
	_arena.standing.keep(cast, measured, made)


## Runs the recipe of a cast and gives what it made: nothing is paid, written down or let go of. So
## is a cast made again on a machine that came in after it (StandingCasts).
func make(cast: SpellCast) -> Array:
	var made: Array = []
	var note := func(node: Node) -> void: made.append(node)
	_arena.child_entered_tree.connect(note)
	if _recipes.has(cast.spell):
		_recipes[cast.spell].call(cast)
	else:
		_simple_effect(cast)
	_arena.child_entered_tree.disconnect(note)
	for node: Node in cast.kept:
		if not made.has(node):
			made.append(node)
	return made


## What is written down about a cast, and what a cast does to others before its own work: nothing it
## makes is needed for these.
func _record(c: SpellCast) -> void:
	var caster := c.caster
	caster.casts_made += 1
	# (a cast made ahead of the dedicated server is written down when the server answers: CastSpawn)
	if not c.info.has("ahead"):
		note(c.spell, c.info, caster)
	if c.spell != "Sneak":
		WizardStatus.break_sneak(caster)
	if c.spell != "Vacuum":
		# a caster who casts something else lets go of whoever they were smothering
		Vacuum.release(_arena.get_tree(), caster)
	# whoever casts another spell lets go of the doll they hold (a new doll takes the old one's place)
	VoodooDoll.release(_arena.get_tree(), caster)
	if c.info.has("leeched"):
		# the other end of a tether pays its part
		var part: Dictionary = c.info["leeched"]
		Leech.charge(_arena.get_node_or_null(NodePath(String(part["by"]))) as Wizard, part["pays"])


## Writes a cast down: in the caster's book, and for the person at this machine in the match's
## figures and the Library. Once for each cast, and only for one that is really made.
func note(spell: String, info: Dictionary, caster: Wizard) -> void:
	if caster.ledger != null and not caster is ShadowSelf:  # (a copy is not its caster's own cast)
		caster.ledger.mark_cast(spell)
	if caster == _arena.player and _arena.is_in_group(&"world"):
		# only matches count, not the waiting room
		var accuracy := float(info.get("accuracy", 0.0))
		Library.record_cast(spell, accuracy, _arena.state.current_biome())
		_arena.state.stats.cast(spell, accuracy)


## A spell that appears somewhere else (a stone that rises, a storm that gathers) is sent there from
## the gem of the staff, in a streak of its school's color.
func _trace_from_staff(c: SpellCast) -> void:
	if c.targeting != "positional" and c.targeting != "shape" and c.targeting != "raised":
		return
	var to := c.center() if c.targeting == "shape" and not c.line().is_empty() else c.origin
	var school: String = SpellData.spells[c.spell].school if SpellData.spells.has(c.spell) else ""
	StaffTracer.launch(_arena, WizardShow.launch_tip(c.caster), to,
		SpellData.SCHOOL_COLORS.get(school, Color(0.8, 0.8, 1.0)), c.caster)


## A spell with no recipe is the effect its resource names. A directional spell leaves the caster
## along the stroke (Stone Wall rises from where the stroke
## began, on the ground); a positional one appears where drawn.
func _simple_effect(c: SpellCast) -> void:
	if c.targeting == "shape":
		return  # a shape spell with no recipe makes nothing
	var origin := c.origin
	if c.is_directional() and c.targeting != "raised":
		origin = _muzzle(c)
	var effect := _new_effect(c.spell)
	effect.caster = c.caster
	effect.level = c.level
	if effect is PushZone:
		effect.zone_radius = c.info.get("radius", 0.0)
	elif effect is Gust:
		# (started out from the body, it blows back to it: see _muzzle)
		if not SpellCast.open_to(c.caster, _ahead_of_gem(c)):
			effect.back = origin.distance_to(c.caster.center())
	elif effect is StoneWall:
		effect.name = c.named("StoneWall")
		effect.wall_length = c.info.get("length", 0.0)
		effect.wall_texture = _arena.earth_texture()
	if effect is Projectile and c.caster is Wizard:
		# it comes out of the gem of the staff (see Projectile._emerge)
		effect.emerge_from = c.gem()
	c.add(effect)
	effect.setup(c.spell, origin, c.aim)


## Where what leaves along the stroke starts: a little ahead of the gem, as the staff is thrust out.
## With someone, or a wall, in between it would start beyond them (see SpellCast.from_hand): a shot
## starts at the middle of the body then, as it passes its caster by until it is clear of them, and
## a wind, which would catch them, at the body's edge.
func _muzzle(c: SpellCast) -> Vector2:
	var gem := _ahead_of_gem(c)
	if SpellCast.open_to(c.caster, gem):
		return gem
	if SpellData.spells[c.spell].made_of.has("shot"):
		return c.caster.center()
	return c.caster.center() + Vector2.from_angle(c.aim) * 26.0


func _ahead_of_gem(c: SpellCast) -> Vector2:
	return c.gem() + Vector2.from_angle(c.aim) * 8.0


## A new effect of the kind a spell needs: the script its resource names.
func _new_effect(spell: String) -> SpellEffect:
	var path: String = SpellData.spells[spell].effect_path
	if path == "":
		push_error("No spell effect for %s" % spell)
		return SpellEffect.new()
	return load(path).new()
