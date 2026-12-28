class_name Spell
extends Resource

## One fast spell, as data: which school and gesture cast it, what it costs, what the spellbook says
## about it, and the
## script that makes its effect. Each lives in its own file in res://data/spells/, so a spell is
## added or tuned in the
## editor's inspector and SpellData finds it by scanning that folder.

## What about the stroke makes a spell cost more: its size is measured and compared with size_unit,
## then clamped.
enum Size { NONE, RADIUS, REACH, LINE_WIDTH, LINE_SPAN, LENGTH, STEP_LENGTH, AREA, PIECES }

## The targeting kinds that leave along the stroke: `directional` along it from its start to its
## end, `pointed` toward the far end of it (at any angle, as
## an arrow points), and `raised` from where it began, on the ground (a wall).
const DIRECTIONAL := ["directional", "pointed", "raised"]

## Every level's step is multiplied by this, so each level feels bigger (owner, 2026-12-18: levels
## are rare, so each should matter more). One number here, not an edit to each spell's data, so the
## game's numbers and the AI's facts (`levels_strikes` and the rest) move together.
const LEVEL_STEP_SCALE := 2.0

## Each level above the first takes this share off a spell's stamina cost (doubled from 2% with
## LEVEL_STEP_SCALE). Read by cost_at, cost_line and the level tooltip, so they agree.
const COST_OFF_PER_LEVEL := 0.04

## A number as it is written in a spell's figures.
const NUMBER := "[0-9]+(\\.[0-9]+)?"

## The words after each growth key's number on a seal's tooltip (draft: the owner confirms them, see
## docs/handoff/32b_levels_build.md step 7). A key that starts with "%" is a fraction, shown as a
## percent.
const LEVEL_WORDS := {
	"seconds": " s",
	"slow_seconds": " s slow",
	"harm": " dmg",
	"damage": " dmg",
	"size": "% size",
	"light": " light",
	"reach": " reach",
	"health": " health",
	"stamina": " max stamina",
	"spread": "% spread",
	"count": " more",
	"blows": " blows",
	"arms": " arms",
	"insects": " insects",
	"bonus": " bonus",
	"throw.speed": " throw speed",
	"throw.creatures": " creatures thrown",
	"throw.aside": " thrown aside",
	"state.for": " s",
	"for": " s",
	"floor.for": " s",
	"body.for": " s",
	"yank": " yank",
	"knock": " knock",
	"pull": " pull",
	"push": " push",
	"shot_pace": "% faster",
	"share": " share",
	"pit.deep_most": " deep",
	"pit.deep_least": " deep",
	"mired": " mired",
	"lift.speed": " lift speed",
	"lift.pull": " lift pull",
	"length": " length",
	"height": "% height",
	"drive.speed": " drive speed",
	"daze": " daze",
	"crush": " crush",
	"chill_to_freeze": " s to freeze",
	"burn": " burn",
	"bite": " bite",
}

## Singular words for countable LEVEL_WORDS entries when a level adds exactly 1.
const LEVEL_WORDS_ONE := {
	"blows": " blow",
	"arms": " arm",
	"insects": " insect",
}

@export var spell_name := ""
@export_enum("Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood") var school := "Fire"
## What flying forbids for this spell: "ground" ("No ground"), "air" ("No need"), or "".
@export var sky_limit := ""
## Special runtime precondition checked before casting (e.g. "ceiling", "ground_under",
## "no_lodestone"), or "".
@export var requires := ""
@export var gesture := ""
## how the stroke aims it: the three first leave along it
@export_enum("directional", "pointed", "raised", "positional", "shape", "cone",
	"angled") var targeting := "positional"
## where what it sends starts, when that is not the middle of the caster's body (the one answer is
## `SpellCast.start_of`): "gem" the staff's gem; "thrust" a little ahead of the gem, as the staff is
## thrust out; "low" conjured just under and ahead of the gem; "mouth" the caster's mouth
@export_enum("body", "gem", "thrust", "low", "mouth") var leaves := "body"
@export var cost := 10.0
@export_multiline var effect := ""  ## what it does, for the spellbook
## the states it puts on someone (names as in StatusBubbles), for the spellbook
@export var applies: Array[String] = []
@export var removes: Array[String] = []  ## the states it takes off someone
@export var damage := ""            ## a short figure for the spellbook
## Which figure in `damage` the levels grow, where it is not the plain case (the first number, grown
## by the "damage" or "harm" step): "number", which one (0 is the first); "key", the step in
## `levels`; "every", the seconds between the ticks a step is for, when the figure is per second.
## Where the step counts pieces (Insect Plague's insects) "every" is 1 over the damage a second one
## more piece was measured to add: 1.33 is 1 / 0.75, so each insect puts 0.75 on the page's figure.
## "tick", what one tick deals at level 1, when the figure written is that per second, rounded.
@export var damage_figure: Dictionary = {}
## what a spell that heals mends, as the spellbook writes it where damage goes, with a plus sign
## ("+55 max stamina", "+3 max stamina/sec")
@export var heal := ""
## What the AI wizards judge heals and defenses by (see SpellFacts), and the volleys, all in the
## game's own units. Zero is "does not apply".
## seconds the harm keeps on coming, for a spell that burns, bleeds or lingers: the "per sec" figure
## runs this long
@export var span := 0.0
## seconds a defense stands, for a spell that protects for a time (black glass, a wind, a shadow to
## throw blows at)
@export var lasts := 0.0
## the share of the harm that comes at the wizard which it takes away while it stands (a half for
## black glass), or from each blow it turns away
@export var absorbs := 0.0
## how many blows it turns away, for a spell that stands until they have come (a Crimson Veil)
@export var blows := 0
@export var pellets := 1     ## how many pieces one cast sends (a volley of thorns)
@export var spread := 0.0    ## the angle those pieces fan across, in radians
## What it does, in the terms of docs/handoff/24_spell_terms.md: each part says where it acts, when
## (`after`, `for`, `every`, `again`, in seconds), and what it `does`, a list of effects
## each with its `do` (the term) and its numbers. The game runs on these and the AI reads them; a
## figure here is kept nowhere else. (So far: how a spell moves a body.) An effect may say the most
## its levels may grow a figure to, as `most_grown = {its field: the most}` (see `_capped`).
@export var parts: Array[Dictionary] = []
## fire, water, ice, wind, lightning, cloud, plant, rock, shot, light, oil: how the world's laws
## treat it, and what it can undo (Perils)
@export var made_of: Array[String] = []
@export var strike_reach := 0          ## tiles: how far off it strikes a thing
## how it keeps a watcher's shots off ("screen", "shield" or "lure"): drawn over the watcher, round
## the caster, or beside them to be shot at instead
@export var covers := ""
@export var cover_lasts := 0.0         ## seconds that cover lasts
## true for a spell only the one who cast it may see (a Hex's star): the dedicated server sends it
## to the caster alone (see Interest.audience)
@export var secret := false
## What it does to a body it is used against, as the figures in its own script have it (nothing for
## a spell that is not used against one). The AI wizards work its worth out of this
## (`AttackModel`); what follows from the laws (heat sets alight, the wet take lightning hard, force
## breaks ice) is never written here.
## by how it reaches one: "shot" "lob" "roll" "spray" "ray" "front" (out of the caster); "target"
## (drawn over them); "spot" "sky" "roof" "ground" "world" (where it is drawn);
## "around" (the caster); "creature" (goes by itself); "body" (the caster becomes it); "dash" (the
## caster goes through them); "bait"
## speed, reach, half pixels a second it travels; how far it carries; how far from its middle it
## strikes; fall how many pixels a second it drops, squared, as it flies (a lob)
## after, lasts, every seconds before it strikes; seconds it goes on; seconds between one blow of it
## and the next
## harm what one blow takes; its kind is its school's (`Damage.kind_of`), lightning for what is made
## of it
## shock what a pool it comes down in gives to everyone else standing in that water (never to the
## one the blow itself strikes: one cast is one blow)
## states {state of BodyStates: seconds}; freezes_after: seconds in it before the cold takes hold
## throw, way, pull the speed it throws a body, "away" "toward" "up" "aside"; the pull it keeps up
## pull_reach pixels from its middle at which that pull has faded to nothing (`Motion.drawn_in`)
## shares_cost, waits, steps part of each cost it makes them pay; seconds it lies in wait; it
## strikes a footfall, so a still body is not struck
## begins, from_rock for one from the "sky": how far over the one it is drawn at it begins to fall
## (nothing solid between them); and, for one that comes down out of the rock overhead, how far over
## that it looks for the rock, with no platform under it
##   passes    what it falls through on the way: "leaves" (a great tree's), "platforms"
##   kept_up   it goes on only while the caster casts nothing else
##   drowns    its harm is drowning (`Lungs`): none until the air a body holds is gone, and no law
##             of blows touches it
## follows, level, sight, hits_caster it goes with the one struck; its stroke can only be drawn near
## level; it needs them seen; the caster is struck too
@export var strikes := {}

## Where an AI wizard draws its shape (`BrainHand.stroke_for`). Nothing for a spell whose stroke
## follows from its targeting alone (a flick, a cone, a push).
## at "foe" (over the rival), "feet" (on the ground at their feet), "over" (above where they are
## going, at their height), "between" (`part` of the way to them, on the ground),
##             "self" (on the caster), "ground" (on the ground by the caster)
## off pixels from there; with `flip` its x is toward the rival; with `mirror` the shape itself is
## turned that way too
##   size      how big, against the shape as it is shown
## lead where they will be: [times the usual drawing time, plus seconds]; for a stroke pointed at
## them, seconds
##   end       the spell forms where the stroke ends, so its end is put on the spot
##   tall      the shape is drawn this deep (so that it is not read as a flatter one)
@export var drawn := {}

## What it does for the one who casts it, when it is cast for their own sake (`SelfModel` works its
## worth out of this and of `heal`, `lasts`, `absorbs`, `blows`, `covers`):
## light (seconds it burns), reach (pixels a light that stays put shows), follows (the light goes
## with them), at_them (it stands at the rival); everywhere (it covers the whole world); self (cast
## for oneself, and its
## other fields say what it does); washes; haste, hides, finds, slows_near (seconds); claws (harm a
## swipe); wall;
## hit_ends (a blow ends its healing); stays (a thing left in the world); draw (seconds its stroke
## wants); deals (the share its own blows land, 1.5 is half as much again); takes (the share of
## each blow that gets through, 0.6 is six in ten). Nothing here says how often it is cast
@export var helps := {}

## the sounds this spell makes, by event (cast, hit...): each a file of its own, owned by this spell
## alone (see Sfx.cue)
@export var sounds := {}
## the glow of a spell that is not its school's color; transparent means the school's
@export var color := Color(0, 0, 0, 0)
@export var size_from := Size.NONE
@export var size_unit := 1.0
@export var size_min := 1.0
@export var size_max := 1.0
## the SpellEffect script that makes it, for spells placed as one effect; a path, so reading a spell
## never compiles it
@export_file("*.gd") var effect_path := ""
## What one level adds to each thing it grows, under the key its effect code reads it by ("harm",
## "seconds", and the parts keys "throw.speed", "for", "state.for"). A number is a flat amount a
## level; a String ending in "%" is that share of the base a level (see `grown`). Nothing here
## changes the base, which stays in the script or in `parts`.
@export var levels := {}
## The same steps for what the AI reads (`strikes_at`, `helps_at`, `heal_at`), under the names of
## the `strikes`, `helps` and `heal` keys; a state is "states.<name>". The AI's facts and the
## game's numbers must move together, so these are kept beside the game's own steps and checked
## against them.
@export var levels_strikes := {}
@export var levels_helps := {}
@export var levels_heal := {}


## The mouse buttons that cast it: its school's.
var buttons: int:
	get: return SpellData.SCHOOL_BUTTONS[school]


var _effects := {}  # term -> the effect, with its part's own where and when (see effect_of)
var _strikes_at := {}  # level -> `strikes` as it is at that level (see strikes_at)
var _helps_at := {}    # level -> the same of `helps`


## The first effect of this kind that it has, together with where and when its part acts, or
## nothing.
func effect_of(term: String) -> Dictionary:
	if not _effects.has(term):
		_effects[term] = among(parts, term)
	return _effects[term]


## The first effect of this kind among these parts, together with where its part `needs` to be (when
## that is said), and where and when the part acts, or nothing.
static func among(parts: Array, term: String, needs := "") -> Dictionary:
	for part: Dictionary in parts:
		if needs != "" and part.get("needs", "") != needs:
			continue
		for one: Dictionary in part["does"]:
			if one["do"] == term:
				var found := part.duplicate()
				found.erase("does")
				found.merge(one, true)
				return found
	return {}


## What it glows.
func glow() -> Color:
	return color if color.a > 0.0 else SpellData.SCHOOL_COLORS[school]


## True when it is paid for in maximum stamina, which only healing brings back.
func pays_max() -> bool:
	return school == "Blood"


## What the spellbook says it costs at `level`: "30 stamina", or "30 max stamina" for a spell paid
## in maximum stamina; a range when the size drawn sets the price. Each level above 1 takes
## COST_OFF_PER_LEVEL off the base cost (see cost_at).
func cost_line(level := 1) -> String:
	var what := "max stamina" if pays_max() else "stamina"
	var cost_range := cost_span() * maxf(0.0, 1.0 - COST_OFF_PER_LEVEL * float(maxi(level, 1) - 1))
	if roundi(cost_range.x) == roundi(cost_range.y):
		return "%d %s" % [roundi(cost_range.x), what]
	return "%d to %d %s" % [roundi(cost_range.x), roundi(cost_range.y), what]


## The least and the most it costs, as the spellbook's cost line says (x the least, y the most).
func cost_span() -> Vector2:
	var low := cost
	var high := cost
	match size_from:
		Size.NONE:
			pass
		Size.PIECES:
			pass  # each piece costs this much
		Size.STEP_LENGTH:
			low = size_min
			high = roundf(cost * SpellData.step_max / size_unit)
		_:
			low = roundf(cost * size_min)
			high = roundf(cost * size_max)
	return Vector2(low, high)


## What the spellbook says it deals ("14 dmg/sec", "30 dmg"), or nothing when it deals no damage.
## The damage line at `level`: the figure in `damage` that grows (see `damage_figure`), grown by its
## step (see `levels`).
func damage_line(level := 1) -> String:
	var key: String = damage_figure.get("key", "damage" if levels.has("damage") else "harm")
	var found := RegEx.create_from_string(NUMBER).search_all(damage)
	var which: int = damage_figure.get("number", 0)
	if level < 2 or which >= found.size() or not levels.has(key):
		return damage
	var written := float(found[which].get_string())
	var every: float = damage_figure.get("every", 1.0)
	var shown: float
	if damage_figure.has("tick"):
		shown = grown(key, damage_figure["tick"], level) / every
	else:
		shown = written + (grown(key, written, level) - written) / every
	var at := found[which]
	return damage.left(at.get_start()) + _shown(shown) + damage.substr(at.get_end())


## True for a spell that heals.
func heals() -> bool:
	return heal != ""


## What a spell that heals mends, written where the damage of the others is.
## What a spell that heals mends at `level`, written as its heal line.
func heal_line(level := 1) -> String:
	if heal_base() == 0.0:
		return heal
	return heal.replace(_first_number(heal), _shown(heal_at(level)))


## The first number in `text` as text, or "" when it has none.
func _first_number(text: String) -> String:
	var found := RegEx.create_from_string(NUMBER).search(text)
	return found.get_string() if found != null else ""


## A figure of an effect grown by its levels, held to the most the effect says it may grow to.
static func _capped(effect: Dictionary, field: String, value: float) -> float:
	return minf(value, float(effect.get("most_grown", {}).get(field, INF)))


## The lines of a page seal's tooltip at `level`: "Level N", then each growth at that level,
## then the stamina the level takes off. Nothing at level 1, where there is no seal. Every key of
## `levels` must be in LEVEL_WORDS.
## in LEVEL_WORDS. No test checks this now.
func level_lines(level: int) -> PackedStringArray:
	var out := PackedStringArray()
	if level < 2:
		return out
	out.append("Level %d" % level)
	for key: String in levels:
		var words: String = LEVEL_WORDS.get(key, " " + key.replace("_", " ").replace(".", " "))
		# the gain is read off grown itself, the same function that grows the number in the game: from a
		# base of 1, a share ("10%" a level) comes out as its fraction, and a plain step as its own number
		var gain := grown(key, 1.0, level) - 1.0
		if key.contains("."):  # an effect's figure, which may stop short of what its step would give
			var effect := effect_of(key.get_slice(".", 0))
			var field := key.get_slice(".", 1)
			if effect.get("most_grown", {}).has(field):
				var base := float(effect[field])
				gain = _capped(effect, field, grown(key, base, level)) - base
				if levels[key] is String:
					gain /= base
		if not (levels[key] is String) and is_equal_approx(absf(gain), 1.0) and LEVEL_WORDS_ONE.has(key):
			words = LEVEL_WORDS_ONE[key]
		if levels[key] is String:
			out.append(_line(gain * 100.0, words, true))
		elif words.begins_with("%"):
			out.append(_line(gain * 100.0, words, false))
		else:
			out.append(_line(gain, words, false))
	if cost > 0.0:
		var what := "max stamina" if pays_max() else "stamina"
		# COST_OFF_PER_LEVEL a level, but never more than all of it (zero from level 26, see cost_at)
		var off := minf(COST_OFF_PER_LEVEL * 100.0 * float(maxi(level, 1) - 1), 100.0)
		out.append("\u2212%s%% %s" % [_trim(off), what])
	return out


## One tooltip line: the number with its sign, then its words. A share (percent) is written with its
## "%" here; a word that starts with "%" already carries it.
func _line(number: float, words: String, share: bool) -> String:
	var sign_text := "+" if number >= 0.0 else "\u2212"
	var mark := "%" if share and not words.begins_with("%") else ""
	return "%s%s%s%s" % [sign_text, _trim(absf(number)), mark, words]


## A number with up to two decimal places, no trailing zeros.
func _trim(value: float) -> String:
	var text := "%.2f" % value
	while text.ends_with("0"):
		text = text.left(text.length() - 1)
	return text.trim_suffix(".")


## A grown number as the page shows it: whole, or one decimal place.
func _shown(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


## What it costs when drawn this big. info is what the gesture measured: radius, reach, line,
## length, rect, pieces.
func cost_for(info: Dictionary) -> float:
	var line: PackedVector2Array = info.get("line", PackedVector2Array())
	var measure := 0.0
	match size_from:
		Size.NONE:
			return cost
		Size.RADIUS:
			measure = info.get("radius", 0.0)
		Size.REACH:
			measure = info.get("reach", 0.0)
		Size.LINE_WIDTH:
			measure = SpellData.width_of(line)
		Size.LINE_SPAN:
			var height := absf(line[0].y - line[line.size() - 1].y) if line.size() > 1 else 0.0
			measure = maxf(SpellData.width_of(line), height)
		Size.LENGTH:
			measure = info.get("length", 0.0)
		Size.STEP_LENGTH:  # a step costs by how far it carries, and never less than two
			return maxf(size_min,
				roundf(cost * clampf(info.get("length", 0.0), 0.0, SpellData.step_max) / size_unit))
		Size.AREA:
			var box: Rect2 = info.get("rect", Rect2())
			measure = box.get_area() if box.has_area() else 0.0
		Size.PIECES:
			return cost * int(info.get("pieces", 1))
	if measure <= 0.0:
		return cost
	return roundf(cost * clampf(measure / size_unit, size_min, size_max))


## What one step is for a key, given the base it grows from: a flat step is its own number, and a
## "%" step is that share of the base (so "10%" on a base of 30 is 3, before LEVEL_STEP_SCALE).
func _step(table: Dictionary, key: String, base: float) -> float:
	if not table.has(key):
		return 0.0
	var step: Variant = table[key]
	if step is String:
		return float(String(step).trim_suffix("%")) / 100.0 * base * LEVEL_STEP_SCALE
	return float(step) * LEVEL_STEP_SCALE


## The number at `level`: the base, plus one step for each level above the first. `table` is one of
## `levels`, `levels_strikes`, `levels_helps` or `levels_heal`.
func _grown_by(table: Dictionary, key: String, base: float, level: int) -> float:
	return base + _step(table, key, base) * float(maxi(level, 1) - 1)


## A number a spell grows: `base` at level 1, and each level above it adds its step (see `levels`).
func grown(key: String, base: float, level: int) -> float:
	return _grown_by(levels, key, base, level)


## The same as `grown`, for an effect that has only its spell's name (a node made by a recipe): a
## spell that is not in the data (a storm's bolt) keeps its base.
static func grown_for(spell_name: String, key: String, base: float, level: int) -> float:
	if not SpellData.spells.has(spell_name):
		return base
	return SpellData.spells[spell_name].grown(key, base, level)


## A whole-number count a spell grows (thorns, attacks stopped, bites): rounded to the nearest
## whole number, so only counts use it (see `grown`).
func grown_int(key: String, base: int, level: int) -> int:
	return roundi(grown(key, float(base), level))


## The `strikes` the AI reads, at `level`: a copy with every number a level grows set to its grown
## value. A state's clock is "states.<name>". The AI asks dozens of times a tick and a spell's facts
## at a level do not change, so each level is worked out once and handed to every asker, who may not
## write on it.
func strikes_at(level: int) -> Dictionary:
	if not _strikes_at.has(level):
		_strikes_at[level] = _facts_at(strikes, levels_strikes, level)
	return _strikes_at[level]


## The `helps` the AI reads, at `level` (see `strikes_at`).
func helps_at(level: int) -> Dictionary:
	if not _helps_at.has(level):
		_helps_at[level] = _facts_at(helps, levels_helps, level)
	return _helps_at[level]


## Each number in `facts` that `table` grows, at `level`. A key is either a top-level number, or
## "states.<name>" for a state inside "states".
func _facts_at(facts: Dictionary, table: Dictionary, level: int) -> Dictionary:
	var out: Dictionary = facts.duplicate(true)
	for key: String in table:
		if key.begins_with("states."):
			var state := key.trim_prefix("states.")
			var states: Dictionary = out.get("states", {})
			if states.has(state):
				states[state] = _grown_by(table, key, float(states[state]), level)
		elif out.has(key):
			out[key] = _grown_by(table, key, float(out[key]), level)
	_close(out)
	return out


## Makes a set of facts, and every set and list inside it, one that cannot be written on.
static func _close(facts: Variant) -> void:
	if facts is Dictionary:
		for inner: Variant in (facts as Dictionary).values():
			_close(inner)
		(facts as Dictionary).make_read_only()
	elif facts is Array:
		for inner: Variant in facts:
			_close(inner)
		(facts as Array).make_read_only()


## The first number written in `heal` ("+55 max stamina" gives 55), or 0 for a spell that does
## not heal.
func heal_base() -> float:
	var found := RegEx.create_from_string("[0-9]+(\\.[0-9]+)?").search(heal)
	return float(found.get_string()) if found != null else 0.0


## How much a healing spell mends at `level`: its base number in `heal`, grown by `levels_heal`
## under "gives".
func heal_at(level: int) -> float:
	return _grown_by(levels_heal, "gives", heal_base(), level)


## What it costs at `level` when drawn this big: the cost of the stroke, less COST_OFF_PER_LEVEL of
## it for each level above the first, down to nothing at level 26 (no floor before that). `info` is
## what the gesture measured (see `cost_for`).
func cost_at(info: Dictionary, level: int) -> float:
	return cost_for(info) * maxf(0.0, 1.0 - COST_OFF_PER_LEVEL * float(maxi(level, 1) - 1))


## The parts of this spell at `level`: a deep copy with each number that `levels` grows set to
## its grown value. A key "a.b" grows field b of each effect `a` in a part (or the part's own b
## when that effect has no b); "for" alone grows every part's own duration, and "reach" the most a
## `carry` takes its caster. Other keys are not parts keys and are left to the effect code (see
## `grown`).
func parts_at(level: int) -> Array:
	var out: Array = parts.duplicate(true)
	if level <= 1:
		return out
	for key: String in levels:
		if key == "for":
			for part: Dictionary in out:
				if part.has("for"):
					part["for"] = _grown_by(levels, key, float(part["for"]), level)
		elif key == "reach":
			for part: Dictionary in out:
				for one: Dictionary in part.get("does", []):
					if one.get("do", "") == "carry":
						one["most"] = _grown_by(levels, key, float(one["most"]), level)
		elif key.contains("."):
			var pieces := key.split(".")
			var do_name := pieces[0]
			var field := pieces[1]
			for part: Dictionary in out:
				for one: Dictionary in part.get("does", []):
					if one.get("do", "") != do_name:
						continue
					if one.has(field):
						one[field] = _capped(one, field, _grown_by(levels, key, float(one[field]), level))
					elif part.has(field):
						part[field] = _grown_by(levels, key, float(part[field]), level)
	return out
