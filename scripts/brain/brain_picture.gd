class_name BrainPicture
extends RefCounted

## The one shared picture every score reads (a blackboard): itself, each rival it knows of, the
## creatures it sees, and what is on its way to it. A person takes a
## moment to take a new thing in, so a shot, a stroke or a falling stone is in the picture only once
## that moment has passed (`BrainBelief` and `BrainSight`
## hold what is remembered). Nothing outside this file applies that delay.

var brain: WizardBrain
var wizard: Wizard

var me := {}                 # its own body, as `body_of` gives one
var foes: Array[Dictionary] = []   # rivals it knows of
var mobs: Array[Dictionary] = []   # creatures it sees that would strike it
# shots that will find it: {"node", "eta", "dir", "speed", "harm"}
var shots: Array[Dictionary] = []
# strokes it sees being drawn that will reach it: {"spell", "rect", "left", "foe", "id"}
var strokes: Array[Dictionary] = []
var stones: Array[Dictionary] = []   # stones coming down on it: {"x", "eta", "harm"}
var dark := false

var _last := {}              # rival id -> what was last seen on them, and when
var _seen_at := {}           # thing id -> clock when first on its screen
# stroke key -> {"points": PackedVector2Array, "mask": int, "spell": String once it was read}
var _glimpses := {}


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Whether a thing with this id has been before its eyes long enough to have been taken in.
func taken_in(id: int) -> bool:
	if not _seen_at.has(id):
		if _seen_at.size() > 256:
			_seen_at.clear()
		_seen_at[id] = brain.clock
	return brain.clock - float(_seen_at[id]) >= brain.reaction_time()


func refresh() -> void:
	me = body_of(wizard, wizard.global_position, true)
	dark = in_dark()
	_look_at_foes()
	_look_at_mobs()
	_look_at_what_comes()


## A body as a score reads it: where it is and what is on it. For a rival only what shows, and only
## while it is seen: out of sight, it is what was last seen
## of them, with the seconds since taken off whatever was running out.
func body_of(other: Wizard, feet: Vector2, seen: bool) -> Dictionary:
	var own := other == wizard
	var id := other.get_instance_id()
	var shows: Dictionary
	if seen:
		shows = _showing(other)
		if not own:
			_last[id] = {"shows": shows, "at": brain.clock}
	else:
		shows = _remembered(id)
	var body := shows.duplicate()
	body.merge({
		"w": other, "feet": feet, "center": feet + WizardShow.center_offset(), "seen": seen,
		"vel": brain.sight.seen_velocity(other) if seen else Vector2.ZERO,
		"grounded": WizardNet.stands(other) if seen else true,
		"drawing": seen and other.pen.active(),
		"chanting": seen and not own and brain.belief.chanting(other),
		# knows: only its own bar; a rival's is believed
		"strength": other.max_stamina if own else brain.belief.strength(other),
			"stamina": other.stamina if own else brain.belief.stamina(other),
	})
	body["pace"] = walk_of(body)
	return body


## A shadow it takes for a rival, as a score reads it: a figure in plain view, standing, with
## nothing on it and nothing in its hands, whatever the hidden wizard is doing or has on them.
func _shadow_of(other: Wizard, feet: Vector2) -> Dictionary:
	var body := _nothing_shows()
	body.merge({
		"w": other, "feet": feet, "center": feet + WizardShow.center_offset(), "seen": true,
		"vel": Vector2.ZERO, "grounded": true, "drawing": false, "chanting": false,
		"strength": brain.belief.strength(other), "stamina": brain.belief.stamina(other),
	})
	body["pace"] = walk_of(body)
	return body


## What is on a body that is there to be seen: "left" is the seconds each state has still to run.
func _showing(other: Wizard) -> Dictionary:
	# a brain knows only the curses its own wizard cast
	var curse := Hex.on_for(wizard.get_tree(), other, wizard)
	var left := {
		"slowed": other.slow_time, "wet": other.wet_time, "oiled": other.oiled_time,
			"dazed": other.daze_time, "mired": other.sink_time,
		"tangled": other.tangle_time, "frozen": WizardBody.frozen_left(other),
			"hexed": curse.left() if curse != null else 0.0, "rooted": other.root_time,
		"unconscious": Wizard.FAINT_TIME if other.fainted else 0.0, "confused": other.rage_time,
			"fleeing": other.fear_time,
		"silenced": INF if other.silenced() else 0.0,
			"bleeding": _bleeding_left(other),
		"hasted": other.haste_time, "burning": other.burning_time,
			"sturdy": other.obsidian_time,
	}
	return _flags({"left": left, "stone": other.golem.on, "bear": other.bear.on,
		"shield": WizardStatus.has_shield(other), "veil": other.veil,
		"submerged": other.lungs.submerged(), "faded": WizardStatus.is_faded(other)})


## How long the wound on a wizard has left to bleed (0 when none is open).
static func _bleeding_left(other: Wizard) -> float:
	var wound := Hemorrhage.on(other.get_tree(), other) if other.is_inside_tree() else null
	return wound.left() if wound != null else 0.0


## The yes-or-no readings that follow from the seconds left.
static func _flags(shows: Dictionary) -> Dictionary:
	var left: Dictionary = shows["left"]
	var on := func(state: String) -> bool: return float(left.get(state, 0.0)) > 0.0
	shows.merge({
		"wet": on.call("wet"), "oiled": on.call("oiled"), "burning": on.call("burning"),
			"burn_left": float(left.get("burning", 0.0)),
		"frozen": on.call("frozen"),
			"held": on.call("frozen") or on.call("rooted") or on.call("unconscious"),
		"held_for": maxf(maxf(float(left.get("frozen", 0.0)), float(left.get("rooted", 0.0))),
			float(left.get("unconscious", 0.0))),
		"hexed": on.call("hexed"), "dazed": on.call("dazed"),
			"silenced": on.call("silenced"),
	}, true)
	return shows


func _remembered(id: int) -> Dictionary:
	if not _last.has(id):
		return _nothing_shows()
	var shows: Dictionary = (_last[id]["shows"] as Dictionary).duplicate(true)
	var since: float = brain.clock - float(_last[id]["at"])
	var left: Dictionary = shows["left"]
	for state: String in left:
		left[state] = maxf(float(left[state]) - since, 0.0)
	return _flags(shows)


## A body with no state on it.
static func _nothing_shows() -> Dictionary:
	return _flags({"left": {}, "stone": false, "bear": false, "shield": false, "veil": 0,
		"submerged": false, "faded": false})


## All there is to be had from the rivals it knows of: the strength they have left, in points (a
## whole rival's with none known).
func to_be_had() -> float:
	var total := 0.0
	for foe: Dictionary in foes:
		total += float(foe["strength"]) * brain.threat.worth_of(foe)
	return total if total > 0.0 else Wizard.MAX_STAMINA * brain.threat.worth_now()


## How its own walking is reckoned over time (see BrainPace): made once for each of its rows, when
## first asked for.
func paces() -> BrainPace:
	if me.is_empty():  # (asked before its first look)
		return BrainPace.of(body_of(wizard, wizard.global_position, true))
	if not me.has("paces"):
		me["paces"] = BrainPace.of(me)
	return me["paces"]


## The row of a rival by their instance id ({} for one it no longer knows of).
func foe_from(id: int) -> Dictionary:
	for foe: Dictionary in foes:
		if is_instance_valid(foe["w"]) and (foe["w"] as Wizard).get_instance_id() == id:
			return foe
	return {}


## The pace a rival was seen to have (the plain one of a rival it knows nothing of).
func pace_of_rival(other: Wizard) -> float:
	for foe: Dictionary in foes:
		if foe["w"] == other:
			return foe["pace"]
	return Wizard.SPEED


## How fast a body can get about just now: not at all while it is held.
static func pace_of(body: Dictionary) -> float:
	return 0.0 if body["held"] else float(body["pace"])


## How fast what shows on a body lets it walk, by the game's own rule: worked out once, when its
## row is made, since a sum asks for it at every row.
static func walk_of(body: Dictionary) -> float:
	return BodyStates.walking(float(body["stamina"]) > 0.0, shows_on.bind(body))


## Whether a body shows a state, or will still have it so many seconds from now.
static func shows_on(state: String, body: Dictionary, after := 0.0) -> bool:
	match state:
		"bear":
			return body["bear"]
		"golem":
			return body["stone"]
	return float((body["left"] as Dictionary).get(state, 0.0)) > after


## Drops those who are no longer in the world: the picture is taken now and then, and one in it may
## have gone since.
func forget_gone() -> void:
	foes = foes.filter(func(foe: Dictionary) -> bool: return is_instance_valid(foe["w"]))


func _look_at_foes() -> void:
	foes = []
	for id: int in brain.sight.known:
		var entry: Dictionary = brain.sight.known[id]
		if not is_instance_valid(entry["wizard"]):
			continue
		var other: Wizard = entry["wizard"]
		var feet: Vector2 = brain.sight.seen_feet(other)
		# `look_about()` already proved line of sight via `eyes_see(other)` when age == 0 and
		# body == true.
		var seen: bool = float(entry["age"]) <= 0.0 and entry.get("body", true)
		var body := (_shadow_of(other, feet) if seen and entry.get("lure", false)
			else body_of(other, feet, seen))
		body["age"] = float(entry["age"])
		body["dist"] = wizard.center().distance_to(body["center"])
		foes.append(body)
	foes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist"] < b["dist"])


func _look_at_mobs() -> void:
	mobs = []
	var view := wizard.eyes.rect().grow(64.0)
	for mob: Mob in wizard.get_tree().get_nodes_in_group("mobs"):
		if (mob.is_dead() or mob.is_fainted() or mob.master == wizard
				or not view.has_point(mob.global_position) or not wizard.eyes.sees_node(mob)):
			continue
		var kind: MobKind = Mob.kinds[mob.kind]
		if kind.damage <= 0 and kind.shot.is_empty():
			continue
		# (it is in plain view, or it would not be here; and no creature has a shield)
		mobs.append({"mob": mob, "feet": mob.global_position, "center": mob.center(),
			"dist": wizard.center().distance_to(mob.center()), "seen": true, "shield": false,
			"grounded": mob.is_on_floor(),
			"harm": float(maxi(kind.damage, int(kind.shot.get("damage", 0)))),
			"speed": kind.speed, "ranged": kind.role == "ranged",
				"every": float(kind.shot.get("interval", 0.0)), "hp": brain.creatures.hp_of(mob)})


## Whether a body with its middle there is out of the way of a shot going `dir` from `from`.
static func clears(from: Vector2, dir: Vector2, middle: Vector2, thick: float) -> bool:
	var body := absf(dir.x) * Wizard.SHAPE_HEIGHT * 0.5 + absf(dir.y) * Wizard.SHAPE_RADIUS
	return absf((middle - from).cross(dir)) >= body + thick


## What is on its way to it and has been taken in.
func _look_at_what_comes() -> void:
	shots = []
	strokes = []
	stones = []
	var here := wizard.center()
	var view := wizard.eyes.rect().grow(64.0)
	for node in wizard.get_tree().get_nodes_in_group("projectiles"):
		if (node.caster == wizard or not view.has_point(node.global_position)
				or not wizard.eyes.sees_node(node) or not brain.sight.noticed(node)
				or not taken_in(node.get_instance_id())):
			continue
		var velocity: Vector2 = node.velocity()
		if velocity == Vector2.ZERO:
			continue
		var rel: Vector2 = here - node.global_position
		var closing := rel.dot(velocity.normalized())
		# (a level may draw a shot bigger, and it is seen as big as it is)
		var thick: float = node.half_thick()
		if closing <= 0.0 or clears(node.global_position, velocity.normalized(), here, thick):
			continue
		shots.append({"node": node, "eta": closing / velocity.length(), "dir": velocity.normalized(),
			"speed": velocity.length(), "harm": float(SpellTargets.shot_damage(node)),
			"thick": thick})
	for node in wizard.get_tree().get_nodes_in_group("fires"):  # a ball of fire rolling at it
		if node is FlamingSphere and wizard.eyes.sees_node(node) and taken_in(node.get_instance_id()):
			var gap: Vector2 = wizard.global_position - node.global_position
			if (absf(here.y - node.global_position.y) < node.radius + Wizard.SHAPE_HEIGHT * 0.5
					and signf(gap.x) == signf(node.direction)):
				shots.append({"node": node, "eta": absf(gap.x) / node.rolling_speed(),
					"dir": Vector2(node.direction, 0.0), "speed": node.rolling_speed(),
					"harm": float(node.burn), "thick": node.radius})
	for rock in wizard.get_tree().get_nodes_in_group("rocks"):
		if (rock is Boulder and rock.linear_velocity.y >= Boulder.SPEED_PER_DAMAGE
				and wizard.eyes.sees_node(rock) and taken_in(rock.get_instance_id())):
			var above: float = here.y - rock.global_position.y
			if above > 0.0 and absf(rock.global_position.x - here.x) < rock.radius + AttackModel.HALF_BODY:
				stones.append({"x": rock.global_position.x, "eta": above / rock.linear_velocity.y,
					"harm": rock.blow_at(rock.linear_velocity.y), "half": rock.radius})
	for entry: Dictionary in foes:
		var foe: Wizard = entry["w"]
		# a trail is watched from its start; what spell it is shows later
		if not foe.pen.active() or not wizard.eyes.sees_node(foe):
			continue
		var points := foe.pen.so_far()
		if points.size() < Caster.MIN_POINTS or not taken_in(foe.get_instance_id() * 31 + foe.pen.number):
			continue
		var mask := (SpellData.buttons_of_color(foe.cast_color)
			if foe.pen.drawn_share() >= BrainSight.READ_SHARE else 0)
		var stroke_key := foe.get_instance_id() * 31 + foe.pen.number
		var spell_name := _shape_of(foe, stroke_key, mask, points) if mask != 0 else ""
		if (spell_name != ""
				and not _known_to_it(foe, spell_name)):
			spell_name = ""  # a spell it does not know is not known by its shape: only where the stroke lies
		strokes.append({"spell": spell_name, "rect": GestureTemplates.bounds(points),
			"left": stroke_left(spell_name, stroke_key),
			"foe": entry, "id": foe.pen.number})


## The spell a rival's stroke looks to be, from its points as they were when it was last looked at
## closely: once for every four points it grows by. They are read only if it knows a spell of these
## buttons, since a shape names no other to it (see `_known_to_it`), and reading is the dear part.
func _shape_of(foe: Wizard, key: int, mask: int, points: PackedVector2Array) -> String:
	var seen: Dictionary = _glimpses.get(key, {})
	if seen.is_empty() or points.size() - seen["points"].size() >= 4:
		seen = {"points": points.duplicate(), "mask": mask}
		if _glimpses.size() > 64:
			_glimpses.clear()
		_glimpses[key] = seen
	if not seen.has("spell"):
		var on_them := wizard.caster.spells_on(seen["mask"])
		if not on_them.any(func(spell: String) -> bool: return _known_to_it(foe, spell)):
			return ""
		seen["spell"] = wizard.caster.glimpse(seen["mask"], seen["points"]).get("spell", "")
	return seen["spell"]


## Whether it knows this spell of this rival's: from its own book, or from having seen it cast.
func _known_to_it(foe: Wizard, spell: String) -> bool:
	return wizard.ledger.knows_spell(spell) or brain.belief.seen_casting(foe, spell)


## How much of a rival's stroke it takes to be left: what a stroke of that spell usually takes, less
## the time it has watched this one (it cannot read the pen's own clock).
func stroke_left(spell_name: String, key: int) -> float:
	var usual := BrainStrokes.usual_stroke(spell_name, BrainStrokes.untimed_stroke("median"))
	return maxf(usual - (brain.clock - float(_seen_at.get(key, brain.clock))), 0.0)


## Whether it is dark where it stands: the light on its own screen, which is all a person has.
func in_dark() -> bool:
	return wizard.eyes.light_level() < 0.5
