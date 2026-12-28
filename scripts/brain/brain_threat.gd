class_name ThreatModel
extends RefCounted

## What is likely to come at the wizard: the harm a second (in its own points) it should expect
## standing at a place, from every rival it knows of and every
## creature it sees. For a rival it is their casting rate times, over the spells they may hold
## (`BrainBelief.spells_of`), the chance each can reach that place,
## the chance it finds a body there, and what it would do to this body, a throw priced at the place
## itself (`ThrowPrice`). Places that harm of themselves are `hazard_at`.
## Also here: what a point of each rival's strength is worth to the wizard, from its standing among
## them, U = h / (h + sum of theirs).

# strokes that do not show where what they send will end
const OUT_OF_HAND_STROKES := ["shot", "lob", "roll", "spray", "ray", "front", "dash"]
const SHIELDED := ["shot", "lob"]                                       # what a shield turns away
# what a wall between them stops
const STRAIGHT := ["shot", "lob", "roll", "spray", "ray", "front", "dash"]
# what cannot be aimed at a body that is not seen
const NEEDS_SIGHT := ["shot", "spray", "ray", "front", "dash"]

# pixels of distance it does not tell apart in what a rival could do (a resolution: a computing
# budget)
const GRAIN := 32.0


var brain: WizardBrain
var wizard: Wizard
# the harm a second its own best attacks can do, as last worked out (`HandOptions`)
var my_rate := 0.0
var leads := BrainLeads.new()  # where each wizard's spells start, this tick

# rival instance id -> the spells they may cast, with what each would do to this body
var _tables := {}
var _all := 0.0      # the sum of the strengths of the rivals it knows of
var _bands := {}     # the recorded distances of fights, read once
var _overhead := {}  # tile -> what is over it (see _over)
# the `strikes` of each spell of theirs that falls from overhead: its place here is its bit in _over
var _falling: Array[Dictionary] = []
var _digging := false  # one of them may hold what digs: only then is it asked what is rock
# [id, from, to] (24 px squares) -> whether the way between is clear, kept for one look
var _lines := {}
# what has been worked out of a rival at a distance and cover, kept for one look (see rate_from)
var _harms := {}
var _looked := -1    # the physics frame of the last look
var _of: Array = []  # what the last look depended on (see _state)
var _form := ""      # the body it had at the last look (see FormBody)

func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Everything the tables are made from: its own shield, states, veil, health, whether it has any
## stamina (without, it walks half as fast), whether it is moving
## and what its own attacks do, and for each rival who they are, how far off, what holds them, their
## health and stamina as believed, and what they are believed to hold, at what level, and to have
## cast. Figures that change smoothly are told apart to `GRAIN` (points, or pixels). What stands
## between and overhead is not here: it is looked at afresh at every look.
func _state() -> Array:
	var me: Dictionary = brain.picture.me
	var out: Array = [FormBody.of(wizard), WizardStatus.has_shield(wizard),
		int(wizard.max_stamina / GRAIN),
		(me.get("vel", Vector2.ZERO) as Vector2).length() < BrainPriors.MOVING, me.get("veil", 0),
		my_rate, float(me.get("stamina", 0.0)) > 0.0]
	for key: String in me:
		if typeof(me[key]) == TYPE_BOOL and me[key]:
			out.append(key)
	var left: Dictionary = me.get("left", {})
	for key: String in left:
		if float(left[key]) > 0.0:
			out.append(key)
	for foe: Dictionary in brain.picture.foes:
		var theirs: Dictionary = brain.belief.record(foe["w"])
		out.append_array([(foe["w"] as Wizard).get_instance_id(), foe["held_for"] > 0.0,
			bool(foe["silenced"]), int(float(foe["strength"]) / GRAIN), int(float(foe["stamina"]) / GRAIN),
			int(float(foe["dist"]) / GRAIN), theirs["total"], theirs["casts"].duplicate(),
			theirs["holds"].duplicate(), theirs["copies"].duplicate(), theirs["familiar"]])
	return out


## Works out, once for each decision, what each rival could do to this body as it is now.
func refresh() -> void:
	var now := Engine.get_physics_frames()
	var cooldown := roundi(AttackModel.reaction_median() * Engine.physics_ticks_per_second)
	if (not _tables.is_empty() and now >= _looked and now - _looked < cooldown
			and FormBody.of(wizard) == _form):
		# (what they could do is judged afresh no quicker than a thing can be answered)
		return
	# what was seen of the ground, the smoke and the rock overhead was for the last look, and so was
	# every answer made with it
	_harms = {}
	_lines = {}
	_overhead = {}
	brain.throws.forget()
	var of := _state()
	if of == _of and now >= _looked and not _tables.is_empty():
		_looked = now
		return
	_looked = now
	_of = of
	_form = FormBody.of(wizard)
	_falling = []
	_digging = false
	_tables = {}
	_all = 0.0
	var me: Dictionary = brain.picture.me
	var theirs := BrainPriors.num("harm_rate")
	var mine := maxf(my_rate, 0.0)
	for foe: Dictionary in brain.picture.foes:
		_all += float(foe["strength"])
		if in_reach(float(foe["dist"])) <= 0.0:
			continue
		var other: Wizard = foe["w"]
		var spells: Dictionary = brain.belief.spells_of(other)
		var stamina: float = foe["stamina"]
		var table := []
		for name: String in spells:
			var spell: Spell = SpellData.spells[name]
			var level := brain.belief.spell_level(other, name)
			if not spell.pays_max() and spell.cost_at({}, level) > stamina:
				continue
			var harm := AttackModel.harm_to(spell, me, float(foe["dist"]), level)
			var states := AttackModel.states_worth(spell, me, mine * worth_of(foe), theirs, level)
			var shock := AttackModel.shock_to(spell, me, level)
			var does := ThrowPrice.does_of(spell, level)
			var thrown := ThrowPrice.matters(does, spell.made_of, me)
			if harm + states + shock <= 0.0 and not thrown:
				continue
			var falls := 0
			if does["by"] == "sky":
				falls = 1 << _falling.size()
				_falling.append(does)
			_digging = _digging or AttackModel.digs(spell)
			table.append(_row(spell, does, {"falls": falls, "p": float(spells[name]),
				"points": harm + states, "shock": shock, "thrown": thrown}))
		_tables[other.get_instance_id()] = table


## A row of a rival's table: what was worked out of the spell for this body (`known`), and what the
## sums read of it at every place, the same for as long as the row is.
func _row(spell: Spell, does: Dictionary, known: Dictionary) -> Dictionary:
	var by: String = does["by"]
	var reach: float = does.get("reach",
		does.get("half", 0.0) if by in ["front", "around"] else INF)
	var draw := BrainStrokes.usual_stroke(spell.spell_name, AttackModel.reaction_median())
	known.merge({"spell": spell, "does": does, "by": by, "leaves": spell.leaves,
		"digs": AttackModel.digs(spell), "flung": {},
		# (the farthest from where it starts that it takes in any of a body)
		"limit": reach + _my_half(),
		"sighted": by in NEEDS_SIGHT or by == "around" or does.get("sight", false),
		"shielded": by in SHIELDED,
		"unflown": AttackModel.unflown(does, draw), "speed": AttackModel.flight_speed(does),
		"far": ThrowPrice.carry_of(does) if ThrowPrice.throws_into(does) else 0.0,
		"aside": ThrowPrice.aside_far(does), "fire": "fire" in spell.made_of})
	return known


## Half the width these sums give its own body, as it is now: a bear and a golem are wider.
func _my_half() -> float:
	return AttackModel.HALF_BODY + FormBody.wider(FormBody.of(wizard))


## The points a blow that lands takes, on the average of what the rivals it knows of may cast at it.
## With none known, what recorded play takes from a cast
## that hits.
func mean_blow() -> float:
	var total := 0.0
	var weight := 0.0
	for id: int in _tables:
		var thrown := []
		for row: Dictionary in _tables[id]:
			total += float(row["p"]) * float(row["points"])
			weight += float(row["p"])
			if row.get("thrown", false):
				thrown.append([row, float(row["p"])])
		var foe := brain.picture.foe_from(id)
		if not foe.is_empty():
			total += _thrown_sum(_gather(thrown), foe, foe["feet"], wizard.global_position)
	return (total / weight if weight > 0.0 else BrainPriors.num("harm_per_cast")
			/ float(BrainPriors.data()["hit"]["all"]["aim"]))


## What being thrown by a blow of this rival's, or by its own that catches it, costs this body where
## it stands (`ThrowPrice`), thrown from `from` (feet); `ours` is the harm a second that can reach
## it in the air.
func thrown_self(does: Dictionary, made_of: Array, foe: Dictionary, from: Vector2,
	ours: float) -> float:
	var at := wizard.global_position
	return brain.throws.worth(does, made_of, brain.picture.me, at, from,
		_own_stakes(foe, foe["feet"], at, ours))


## What it stands to lose by being thrown from `feet`: what it could do the rival, who is at `them`,
## less often the farther off it is left, as fights are.
func _own_stakes(foe: Dictionary, them: Vector2, feet: Vector2, ours: float) -> ThrowPrice.Stakes:
	var mine := maxf(my_rate, 0.0) * worth_of(foe)
	var back := func(there: Vector2) -> float: return mine * in_reach(there.distance_to(them))
	return ThrowPrice.Stakes.new(ours, back.call(feet), back)


## Rows that throw, each with its weight, as `_thrown_sum` reads them: with the farthest any of
## them carries a body away and aside, and the weight of those that are flames.
static func _gather(pairs: Array) -> Dictionary:
	var far := 0.0
	var aside := 0.0
	var fire := 0.0
	for pair: Array in pairs:
		var row: Dictionary = pair[0]
		far = maxf(far, row["far"])
		aside = maxf(aside, row["aside"])
		if row["fire"]:
			fire += float(pair[1])
	return {"pairs": pairs, "far": far, "aside": aside, "fire": fire, "moved": {}, "into": {}}


## The sum over a rival's rows of what their throws cost this body at `feet`, cast from `from`, each
## by its weight. Read thousands of times a look, so it is `ThrowPrice`'s price in its parts: what
## hangs only on how far apart the two stand is kept in the row for each such distance (to `GRAIN`,
## for as long as the table is), and the ground is looked at once a place.
func _thrown_sum(thrown: Dictionary, foe: Dictionary, from: Vector2, feet: Vector2) -> float:
	var pairs: Array = thrown["pairs"]
	if pairs.is_empty():
		return 0.0
	var me: Dictionary = brain.picture.me
	var apart := int(from.distance_to(feet) / GRAIN)
	# what the rows come to wherever the body stands: with the rows the same, it hangs only on how far
	# apart and on whether it is chanting, so it is summed once for each and kept with them
	var sums: Dictionary = thrown["moved"]
	var at_distance := Vector2i(apart, int(me["chanting"]))
	if not sums.has(at_distance):
		sums[at_distance] = _moved_sum(pairs, foe, from, apart)
	var total: float = sums[at_distance]
	total += _into_lava(thrown, from, feet)
	# (the same for every flame; the stakes are made only where there is something for it to take)
	if float(thrown["fire"]) > 0.0 and brain.throws.catches(me, feet):
		total += float(thrown["fire"]) * brain.throws.burned(["fire"], me, feet,
			_own_stakes(foe, from, feet, BrainPriors.num("harm_rate")))
	return total


## The part of `_thrown_sum` that no place decides: what each row's throw comes to by itself,
## `apart` steps of `GRAIN` from where it is cast.
func _moved_sum(pairs: Array, foe: Dictionary, from: Vector2, apart: int) -> float:
	var me: Dictionary = brain.picture.me
	var total := 0.0
	var stakes: ThrowPrice.Stakes = null
	for pair: Array in pairs:
		var row: Dictionary = pair[0]
		var kept: Dictionary = row["flung"]
		# only the walk back, and what words lost there would have done, hang on how far apart
		var far_off := (apart if row["does"].get("way", "") in ["away", "toward"] or me["chanting"]
			else -1)
		if not kept.has(far_off):
			var there := from + Vector2((apart + 0.5) * GRAIN, 0.0)  # (level with them, so far off)
			if stakes == null:
				stakes = _own_stakes(foe, from, there, BrainPriors.num("harm_rate"))
			kept[far_off] = brain.throws.moved(row["does"], me, there, from, 0.0, stakes)
		total += float(pair[1]) * float(kept[far_off])
	return total


## The part of `_thrown_sum` that the ground at `feet` decides. What lava lies to either side is
## looked for first, once, for the farthest of the rows: with none, no row need be asked. With the
## rows the same, their odds hang only on which way the throw goes and on how far the lava lies to
## each side, so the sum is kept with the rows by those.
func _into_lava(thrown: Dictionary, from: Vector2, feet: Vector2) -> float:
	var away := signf(feet.x - from.x)
	var lies := [INF, INF]  # how far to lava on the left and on the right
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var far := maxf(thrown["aside"], thrown["far"] if side == away else 0.0)
		if far > 0.0:
			lies[k] = brain.throws.reach(feet, side, far)
	if lies[0] == INF and lies[1] == INF:
		return 0.0
	var kept: Dictionary = thrown["into"]
	var key := Vector3(away, lies[0], lies[1])
	if not kept.has(key):
		var total := 0.0
		for pair: Array in thrown["pairs"]:
			total += float(pair[1]) * brain.throws.lava_odds(pair[0]["does"], feet, from)
		kept[key] = total
	return float(kept[key]) * brain.throws.lava_worth(brain.picture.me, 1.0)


## What a point of this rival's strength is worth against a point of its own: my strength over the
## sum of theirs (the derivative of U).
func worth_of(foe: Dictionary) -> float:
	var total := _all if _all > 0.0 else float(foe["strength"])
	return wizard.max_stamina / maxf(total, 1.0)


## The usual worth of a point of a rival's strength, with whoever it knows of, or with one whole
## rival when it knows of none.
func worth_now() -> float:
	return wizard.max_stamina / maxf(_all if _all > 0.0 else Wizard.MAX_STAMINA, 1.0)


## Harm a second expected at a place (feet) from one rival, who stands at `from` (feet; where they
## are thought to be, when not given). `pace` is how fast it
## could get out of the way there. `blocked` names the ways of reaching it that something would keep
## off (see `STRAIGHT`, `NEEDS_SIGHT`).
func rate_from(foe: Dictionary, feet: Vector2, from := Vector2.INF, pace := -1.0,
	blocked: Array = []) -> float:
	var other: Wizard = foe["w"]
	if foe["held_for"] > 0.0 or foe["silenced"]:
		return 0.0
	# a stand-in of this wizard in their hand finds it at any distance, past any cover
	var through := BrainHeld.punch_rate() if BrainHeld.puncher_of(wizard) == other else 0.0
	var table: Array = _tables.get(other.get_instance_id(), [])
	if table.is_empty():
		return through
	# (the middle of their body as far as it has seen it, and of its own as it is)
	var theirs := Vector2(0.0, -FormBody.height(FormBody.shown(foe)) * 0.5)
	var at: Vector2 = (foe["feet"] if from == Vector2.INF else from) + theirs
	var point := feet + WizardShow.center_offset(wizard)
	var dist := at.distance_to(point)
	var share := in_reach(dist)  # a rival farther off than a screen does not often cast at it
	if share <= 0.0:
		# (nor at all, past the farthest that recorded fights have: nothing else need be worked out)
		return through
	var clear_way := _clear(other.get_instance_id(), at, point)
	var over := _over(point)
	var in_water := PondQueries.water_near(wizard.get_tree(), point) != null
	# (a reach is measured from where the spell starts, the hand or the mouth: two places as far
	# from the body are not as far from those)
	var way := signf(point.x - at.x)
	var hand := at + leads.lead("gem", other, way)
	var mouth := at + leads.lead("mouth", other, way)
	var from_hand := hand.distance_to(point)
	var from_mouth := mouth.distance_to(point)
	var key: Variant = (
		"%d|%d|%d|%d|%d|%d|%d" % [other.get_instance_id(), int(dist / GRAIN),
			(1 if clear_way else 0) | (2 if over[1] else 0) | (4 if over[2] else 0) | (8 if in_water else 0),
			int(over[0]), int(pace), int(from_hand / GRAIN), int(from_mouth / GRAIN)]
		if blocked.is_empty()
		else [other.get_instance_id(), int(dist / GRAIN), clear_way, over[0], over[1], over[2],
			in_water, pace, blocked, int(from_hand / GRAIN), int(from_mouth / GRAIN)]
	)
	if _harms.has(key):
		return _with_throws(_harms[key], foe, at - theirs, feet) + through
	var target: Dictionary = brain.picture.me
	if pace >= 0.0:
		target = target.duplicate()
		target["vel"] = Vector2(pace, 0.0)
		# (one that stands there can still step out of a blow's way at the pace it has)
		if pace > 0.0:
			target["pace"] = pace
	var points := 0.0
	var throws := []  # [row, its chance]: priced at each place
	# (of this body, and so the same for every row)
	var shield := WizardStatus.has_shield(wizard)
	var doing := AttackModel.doing(target)
	var step := AttackModel.pace_about(target)
	for row: Dictionary in table:
		var by: String = row["by"]
		if blocked.has(by) or shield and row["shielded"]:
			continue
		if not clear_way and row["sighted"]:
			continue
		if by == "sky" and not int(over[0]) & int(row["falls"]) or by == "roof" and not over[1]:
			continue
		if row["digs"] and not over[2]:
			continue
		var leaves: String = row["leaves"]
		var start := (dist if leaves == "body"
			else from_mouth if leaves == "mouth" else from_hand)
		if minf(dist, start) > row["limit"]:
			continue
		var warned := AttackModel.warned_from(row["unflown"], row["speed"], dist)
		var lands := AttackModel.landing_on(row["does"], warned, target, doing, step)
		points += float(row["p"]) * lands * float(row["points"])
		var shock: float = float(row.get("shock", 0.0))
		if in_water and shock > 0.0:
			points += float(row["p"]) * (1.0 - lands) * shock
		if row.get("thrown", false) and lands > 0.0:
			throws.append([row, float(row["p"]) * lands])
	var scale: float = brain.belief.cast_rate(other) * brain.belief.aimed_share(other) * share
	var kept := [points * scale, _gather(throws), scale]
	_harms[key] = kept
	return _with_throws(kept, foe, at - theirs, feet) + through


## A kept answer with what its throws come to at this place.
func _with_throws(kept: Array, foe: Dictionary, from: Vector2, feet: Vector2) -> float:
	return float(kept[0]) + _thrown_sum(kept[1], foe, from, feet) * float(kept[2])


## The share of recorded fighting that happens at this distance or farther: how likely a rival this
## far off is to be fighting it at all.
func in_reach(dist: float) -> float:
	if _bands.is_empty():
		_bands = BrainPriors.distances()
	var share := 0.0
	for middle: float in _bands:
		var low := middle - 64.0
		if dist <= low:
			share += float(_bands[middle])
		elif dist < low + 128.0:
			share += float(_bands[middle]) * (low + 128.0 - dist) / 128.0
	return share


## Which of what falls from overhead (a bit for each of `_falling`) comes down on a place, whether
## there is rock over it to hang from, and whether it stands on the rock: asked once a place between
## refreshes.
func _over(point: Vector2) -> Array:
	var key := Vector2i(point / 24.0)
	if not _overhead.has(key):
		var above: Dictionary = brain.ground.overhead(point)
		var falls := 0
		for k in _falling.size():
			if BrainGround.falls_on(_falling[k], above):
				falls |= 1 << k
		_overhead[key] = [falls, brain.ground.ceiling_over(point),
			not _digging or brain.ground.on_rock(point - WizardShow.center_offset(wizard))]
	return _overhead[key]


## (Nothing tells it that a rival has Darkvision, so it does not reckon with their seeing by it.)
func _clear(id: int, from: Vector2, to: Vector2) -> bool:
	var key := [id, Vector2i(from / 24.0), Vector2i(to / 24.0)]
	if not _lines.has(key):
		_lines[key] = brain.danger.clear_line(from,
			to) and not Sight.blocked(wizard.get_tree(), from, to, null)
	return _lines[key]


## Harm a second expected at a place from all of them and the creatures there.
func rate_at(feet: Vector2, pace := -1.0, blocked: Array = []) -> float:
	var total := 0.0
	for foe: Dictionary in brain.picture.foes:
		total += rate_from(foe, feet, Vector2.INF, pace, blocked)
	for mob: Dictionary in brain.picture.mobs:
		total += mob_rate(mob, feet)
	return total


func mob_rate(mob: Dictionary, feet: Vector2) -> float:
	var gap: float = (mob["feet"] as Vector2).distance_to(feet)
	if mob["ranged"]:
		return float(mob["harm"]) / maxf(float(mob["every"]),
			Mob.CONTACT_COOLDOWN) * (float(BrainPriors.data()["hit"]["all"]["aim"]) if gap < Mob.SPIT_RANGE
			else 0.0)
	# seconds till it is on a body that stays here
	var reach := float(mob["reach"]) + FormBody.half_of(brain.picture.me, Wizard.SHAPE_RADIUS)
	var arrives := maxf(gap - reach, 0.0) / maxf(Mob.SPEED * float(mob["speed"]), 1.0)
	# (a fight is as likely to end in any second as another, as the stamina's price has it)
	return float(mob["harm"]) / Mob.CONTACT_COOLDOWN * exp(-arrives / BrainPriors.num("fight_seconds"))


## The points that walking a way would be expected to cost, for what harms underfoot on it.
func walk_harm(path: Array[Vector2i]) -> float:
	var harm := 0.0
	var inside := 0.0
	var paces := brain.picture.paces()
	var walked := 0.0  # seconds into the way
	for k in path.size():
		var feet := MoveMap.feet(path[k])
		var entry := entry_at(feet)
		if k > 0:  # (the first is where it stands: what it is already in has been taken)
			harm += maxf(entry - inside, 0.0)
		inside = entry
		var long := paces.seconds(WizardRoute.TILE, walked)
		walked += long
		harm += hazard_at(feet, false) * long
	return harm


## What is lost for having got into what is at a place at all.
func entry_at(feet: Vector2) -> float:
	var worked: Dictionary = brain.notice.worked()
	# (2: what getting in takes; 0 and 1 are hazard_at's; 24 px grain matches BrainNotice)
	var key := Vector3i(floori(feet.x / 24.0), floori(feet.y / 24.0), 2)
	if worked.has(key):
		return worked[key]
	var most := 0.0
	for does: Dictionary in brain.notice.perils_on_me(feet + Vector2(0.0, -10.0)):
		if not WizardStatus.proof_against(wizard, does.get("kind", "")):
			most = maxf(most, float(does.get("after", 0.0)))
	worked[key] = most
	return most


## Harm a second to a body at a place from what is there: spells at work (its own too), lava,
## thorns, spikes, piranhas, gas.
func hazard_at(feet: Vector2, spread_entry := true) -> float:
	var worked: Dictionary = brain.notice.worked()
	var key := Vector3i(floori(feet.x / 24.0), floori(feet.y / 24.0), 1 if spread_entry else 0)
	if worked.has(key):
		return worked[key]
	var harm := 0.0
	var point := feet + Vector2(0.0, -SupposedWizard.ASKED_HIGH)
	for does: Dictionary in brain.notice.perils_on_me(point):
		if WizardStatus.proof_against(wizard, does.get("kind", "")):
			continue
		harm = maxf(harm,
			float(does.get("harm",
			0.0)) + (float(does.get("after",
			0.0)) / BrainPriors.num("fight_seconds") if spread_entry else 0.0))
	var summary := brain.danger.danger_summary(point)
	harm = maxf(harm, summary.x)
	if harm <= 0.0 and summary.y > 0.0:
		harm = float(Pond.LAVA_DAMAGE) / Pond.TICK
	elif harm <= 0.0 and summary.z > 0.0:
		# (a thing that goes on harming strikes once in each moment of grace)
		harm = BrainPriors.num("harm_per_cast") / Wizard.HURT_GRACE
	worked[key] = harm
	return harm


## What the shots, stones and strokes on their way would do if it stayed as it is: each {"eta",
## "points", "dir", "kind"}.
func coming() -> Array[Dictionary]:
	var worked: Dictionary = brain.notice.worked()  # (the same for every place it weighs in a frame)
	if worked.has("coming"):
		return worked["coming"]
	var out: Array[Dictionary] = []
	worked["coming"] = out
	var shield := WizardStatus.has_shield(wizard)
	# (only with something in a rival's hand that digs, and one stroke or more on its way)
	var dug := (_digging and not brain.picture.strokes.is_empty()
			and brain.ground.on_rock(wizard.global_position))
	for shot: Dictionary in brain.picture.shots:
		if not is_instance_valid(shot["node"]):  # gone since it was noted
			continue
		out.append({"eta": shot["eta"], "points": 0.0 if shield else float(shot["harm"]),
			"dir": shot["dir"], "kind": "shot", "node": shot["node"], "thick": shot["thick"]})
	for stone: Dictionary in brain.picture.stones:
		out.append({"eta": stone["eta"], "points": stone["harm"], "x": stone["x"],
			"half": stone["half"], "kind": "stone"})
	for stroke: Dictionary in brain.picture.strokes:
		if not is_instance_valid(stroke["foe"]["w"]):  # (and whoever drew it, with their stroke)
			continue
		var rect: Rect2 = stroke["rect"]
		var me := wizard.center()
		var name: String = stroke["spell"]
		# the level the rival is believed to hold it at: a higher one may reach wider
		var level := brain.belief.spell_level(stroke["foe"]["w"], name) if name != "" else 1
		var does: Dictionary = SpellData.spells[name].strikes_at(level) if name != "" else {}
		if does.is_empty() and name != "":
			continue
		if name != "" and does["by"] in OUT_OF_HAND_STROKES:
			continue
		var digs := name != "" and AttackModel.digs(SpellData.spells[name])
		if digs and not brain.ground.on_rock(wizard.global_position):
			continue
		var half: float = does.get("half", 0.0)
		if name != "" and absf(me.x - rect.get_center().x) > maxf(rect.size.x * 0.5,
			half) + _my_half():
			continue
		var points := 0.0
		var from: Vector2 = stroke["foe"]["feet"]
		# a spell it cannot tell: each thing they may hold that would reach it from there, by how likely
		# they are to hold it
		if name == "":
			var by_whom: Wizard = stroke["foe"]["w"]
			for row: Dictionary in _tables.get(by_whom.get_instance_id(), []):
				var did: Dictionary = row["does"]
				var wide: float = did.get("half", 0.0)
				if (not did["by"] in OUT_OF_HAND_STROKES
					and (not row["digs"] or dug)
					and absf(me.x - rect.get_center().x)
							<= maxf(rect.size.x * 0.5, wide) + _my_half()):
					var more := (thrown_self(did, (row["spell"] as Spell).made_of, stroke["foe"], from,
						BrainPriors.num("harm_rate")) if row.get("thrown", false) else 0.0)
					points += float(row["p"]) * (float(row["points"]) + more)
			if points <= 0.0:
				continue
		else:
			var me_body: Dictionary = brain.picture.me
			points = AttackModel.harm_to(SpellData.spells[name], me_body,
				0.0, level) + AttackModel.states_worth(SpellData.spells[name], me_body, my_rate,
				rate_from(stroke["foe"], wizard.global_position), level)
			points += thrown_self(ThrowPrice.does_of(SpellData.spells[name], level),
				SpellData.spells[name].made_of, stroke["foe"], from, BrainPriors.num("harm_rate"))
		out.append({"eta": float(stroke["left"]) + float(does.get("after", 0.0)), "points": points,
			"x": rect.get_center().x, "half": maxf(rect.size.x * 0.5, half), "kind": "stroke"})
	return out


## How much harm of what is coming a body would still take that moved to a place by this long after
## now (points).
func still_hit(feet: Vector2, within: float, rising := false) -> float:
	var total := 0.0
	var form := FormBody.of(wizard)
	for thing: Dictionary in coming():
		var eta: float = thing["eta"]
		var escaped := false
		match thing["kind"]:
			"shot":
				var dir: Vector2 = thing["dir"]
				var from: Vector2 = thing["node"].global_position
				var middle := feet + WizardShow.center_offset(wizard)
				escaped = (within < eta
						and BrainPicture.clears(from, dir, middle, thing["thick"], form))
				# a leap begun now, as high as it will be when the shot arrives
				if rising and eta < WizardMotion.air_time(wizard):
					var up := -Wizard.JUMP_VELOCITY * eta - 0.5 * wizard.gravity * eta * eta
					escaped = escaped or BrainPicture.clears(from, dir, middle + Vector2.UP * up,
						thing["thick"], form)
			"stone", "stroke":
				escaped = (absf(feet.x - float(thing["x"])) > float(thing["half"]) + _my_half()
						and within < eta)
		if not escaped:
			total += float(thing["points"])
	return total
