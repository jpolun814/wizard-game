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

@export var spell_name := ""
@export_enum("Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood") var school := "Fire"
@export var gesture := ""
## how the stroke aims it: the three first leave along it
@export_enum("directional", "pointed", "raised", "positional", "shape", "cone",
	"angled") var targeting := "positional"
@export var cost := 10.0
@export_multiline var effect := ""  ## what it does, for the spellbook
## the states it puts on someone (names as in StatusBubbles), for the spellbook
@export var applies: Array[String] = []
@export var removes: Array[String] = []  ## the states it takes off someone
@export var damage := ""            ## a short figure for the spellbook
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
## figure here is kept nowhere else. (So far: how a spell moves a body.)
@export var parts: Array[Dictionary] = []
## fire, water, ice, wind, lightning, cloud, plant, rock, shot, light, oil: how the world's laws
## treat it, and what it can undo (Perils)
@export var made_of: Array[String] = []
## what in a wizard's way it strikes down: brambles, gas, ice, wall, piranhas, creature, giant
@export var clears: Array[String] = []
@export var strike_reach := 0          ## tiles: how far off it strikes such a thing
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
## states {state of BodyStates: seconds}; freezes_after: seconds in it before the cold takes hold
## throw, way, pull the speed it throws a body, "away" "toward" "up" "aside"; the pull it keeps up
## shares_cost, waits, steps part of each cost it makes them pay; seconds it lies in wait; it
## strikes a footfall, so a still body is not struck
##   kept_up   it goes on only while the caster casts nothing else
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


## The mouse buttons that cast it: its school's.
var buttons: int:
	get: return SpellData.SCHOOL_BUTTONS[school]


var _effects := {}  # term -> the effect, with its part's own where and when (see effect_of)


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


## What the spellbook says it costs: "30 stamina", or "30 max stamina" for a spell paid in maximum
## stamina; a range when the size drawn sets the price.
func cost_line() -> String:
	var what := "max stamina" if pays_max() else "stamina"
	var span := cost_span()
	if roundi(span.x) == roundi(span.y):
		return "%d %s" % [roundi(span.x), what]
	return "%d to %d %s" % [roundi(span.x), roundi(span.y), what]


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
func damage_line() -> String:
	return damage


## True for a spell that heals.
func heals() -> bool:
	return heal != ""


## What a spell that heals mends, written where the damage of the others is.
func heal_line() -> String:
	return heal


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
