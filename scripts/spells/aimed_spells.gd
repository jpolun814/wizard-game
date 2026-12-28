class_name AimedSpells
extends RefCounted

## The spells cast at someone: a tether, a wound, a faint, a curse, the air drawn out of their
## lungs. Each finds who is under the stroke, and where there is no one
## the cast says so and makes nothing. Each is a small recipe that is given the cast (see SpellCast)
## and lists itself in `recipes`.

var _arena: Arena


func _init(arena: Arena) -> void:
	_arena = arena


func recipes() -> Dictionary:
	return {"Leech": _leech, "Hemorrhage": _hemorrhage, "Faint": _faint,
		"Fight or Flight": _fight_or_flight, "Vacuum": _vacuum, "Hex": _hex,
		"Immortal Snail": _invincible_snail}


## Whoever a blood spell is aimed at: the one nearest the stroke.
static func blood_target(tree: SceneTree, origin: Vector2) -> Node2D:
	return SpellTargets.nearest_to(SpellTargets.all(tree), origin, Hex.REACH)


func _say_no_one(c: SpellCast, color: Color) -> void:
	FloatText.spawn(_arena, c.origin + Vector2(0, -20), "Aim at someone", color, 0.9)


## Whom a spell takes hold of: who is under the stroke, or, when it is made again for one who came
## in late, the one it was said to hold (who need not be under the stroke any longer).
func _aimed(c: SpellCast, under: Callable) -> Node2D:
	if not c.late:
		return under.call()
	return StandingCasts.held(_arena, c.info)


func _leech(c: SpellCast) -> void:
	if c.caster == null:
		return
	var drained := _aimed(c,
		func() -> Node2D: return Leech.pick(_arena.get_tree(), c.caster, c.aim)) as Wizard
	if drained != null:
		var tether := Leech.new()
		tether.caster = c.caster
		tether.target = drained
		c.add(tether)


func _hemorrhage(c: SpellCast) -> void:
	var cut := _aimed(c, func() -> Node2D: return Hemorrhage.nearest_under(_arena.get_tree(), c.origin,
		c.info.get("extent", Vector2.ZERO)))
	if cut == null:
		_say_no_one(c, Color("#e0707f"))
		return
	var wound := Hemorrhage.new()
	wound.name = c.named("Hemorrhage")
	wound.target = cut
	wound.set_multiplayer_authority(cut.get_multiplayer_authority())  # (who says when it closes)
	wound.position = SpellTargets.center_of(cut)
	c.add(wound)


func _invincible_snail(c: SpellCast) -> void:
	var hunted := _aimed(c, func() -> Node2D: return InvincibleSnail.nearest_under(_arena.get_tree(),
		c.origin, c.info.get("radius", 0.0), c.caster)) as Wizard
	if hunted == null:
		_say_no_one(c, Color("#a8c4b0"))
		return
	# (one made again after its caster left is put where it has got to: see StandingCasts;
	# an out-of-sight likeness uses the server's authoritative origin: #308)
	var from := WizardNet.cast_origin(c.caster, c.origin) if c.caster != null else c.origin
	var side := signf(SpellTargets.center_of(hunted).x - from.x)
	InvincibleSnail.conjure(_arena,
		_arena.landing(from + Vector2(36.0 * (side if side != 0.0 else 1.0), -8.0)),
		hunted, c.caster, c.named("Snail"))


func _faint(c: SpellCast) -> void:
	var down := blood_target(_arena.get_tree(), c.origin)
	if down != null:
		down.faint(c.grown("seconds", Wizard.FAINT_TIME))
		Sfx.cue("Faint", "land", SpellTargets.center_of(down))
		Fx.burst(_arena, SpellTargets.center_of(down), Color(0.55, 0.1, 0.2), 14, 100.0, 0.6, true)


func _fight_or_flight(c: SpellCast) -> void:
	var stirred := _aimed(c,
		func() -> Node2D: return FightOrFlight.nearest_under(_arena.get_tree(), c.origin))
	if stirred == null:
		_say_no_one(c, Color("#ff9a9a"))
		return
	var stir := FightOrFlight.new()
	stir.dice = _arena.state.dice.branch()
	stir.target = stirred
	stir.caster = c.caster
	c.add(stir)


func _vacuum(c: SpellCast) -> void:
	if c.late and c.caster == null:
		return  # (its caster has left since the word of it was sent: it ended with them)
	var smothered := _aimed(c,
		func() -> Node2D: return Vacuum.nearest_under(_arena.get_tree(), c.origin)) as Wizard
	if smothered == null:
		_say_no_one(c, Color("#a8d8ff"))
		return
	var vacuum := Vacuum.new()
	vacuum.name = c.named("Vacuum")
	vacuum.target = smothered
	if c.caster != null:
		vacuum.caster = c.caster
		# (who says when its caster's hurt ends it)
		vacuum.set_multiplayer_authority(c.caster.get_multiplayer_authority())
	c.add(vacuum)


func _hex(c: SpellCast) -> void:
	var cursed := _aimed(c, func() -> Node2D: return Hex.nearest_under(_arena.get_tree(), c.origin))
	if cursed == null:
		_say_no_one(c, Color("#c8a8ff"))
		return
	var hex := Hex.new()
	hex.name = c.named("Hex")
	hex.target = cursed
	hex.set_multiplayer_authority(cursed.get_multiplayer_authority())  # (who says when it lifts)
	hex.caster = c.caster
	c.add(hex)
