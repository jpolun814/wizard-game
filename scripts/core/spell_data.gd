class_name SpellData

## Mouse buttons as bits, so a school can be one button or a combination.
const LEFT := 1
const RIGHT := 2
const MIDDLE := 4

## Color of each school: used to tint the enemies of that school and to glow the spells.
const SCHOOL_COLORS := {
	"Fire": Color("#ff6a2a"),
	"Water": Color("#7fd8ff"),
	"Air": Color("#d8e4ee"),
	"Earth": Color("#b8864a"),
	"Flora": Color("#6fcf6a"),
	"Shadow": Color("#7a5aa0"),
	"Blood": Color("#c4162f"),
}

## What the player reads for each school. The ids above stay as they are, because they also name an
## element (what hurts, what freezes,
## what a mob is made of); only the screen shows these names.
const SCHOOL_NAMES := {
	"Fire": "Pyromancy",
	"Water": "Aquamagy",
	"Air": "Aerokinesis",
	"Earth": "Terramancy",
	"Flora": "Druidry",
	"Shadow": "Umbramancy",
	"Blood": "Necromancy",
}

## The schools, each cast with its own mouse buttons.
const SCHOOL_BUTTONS := {
	"Fire": LEFT,
	"Water": RIGHT,
	"Air": MIDDLE,
	"Earth": LEFT | RIGHT,
	"Flora": LEFT | MIDDLE,
	"Shadow": RIGHT | MIDDLE,
	"Blood": LEFT | RIGHT | MIDDLE,  # the school that is paid for in maximum stamina
}

## How a rival sees an attack come, by how it reaches one: "straight" along a line at them, "above"
## from over their head, "near" only from close by.
const COMES := {"straight": ["shot", "lob", "roll", "ray"], "above": ["sky", "roof"],
	"near": ["front", "around", "spray"]}


## Every fast spell, by name, each a Spell resource read from res://data/spells/. The caster, arena
## and spellbook all read from here.
## Each gesture is a picture of what the spell does.
static var spells: Dictionary = _load_spells()

## The farthest a Shadow Step carries the caster, in pixels.
static var step_max: float = spells["Shadow Step"].effect_of("carry")["most"]


## The name of a school as the player reads it.
static func school_name(school: String) -> String:
	return SCHOOL_NAMES.get(school, school)


static func _load_spells() -> Dictionary:
	var out := {}
	for file in ResourceLoader.list_directory("res://data/spells"):
		file = file.trim_suffix(".remap")  # an exported game lists remapped resources under this name
		if file.ends_with(".tres") or file.ends_with(".res"):
			var spell: Spell = load("res://data/spells/" + file)
			out[spell.spell_name] = spell
	return out


## mouse button -> gesture -> {spell, targeting}, built from spells for quick lookup.
## The buttons of the school whose color a trail has: a person reads the school of a stroke from the
## color it is drawn in.
static func buttons_of_color(color: Color) -> int:
	for spell: Spell in spells.values():
		if SCHOOL_COLORS[spell.school].is_equal_approx(color):
			return spell.buttons
	return 0


static func bindings() -> Dictionary:
	var out := {}
	for spell_name in spells:
		var spell: Spell = spells[spell_name]
		if not out.has(spell.buttons):
			out[spell.buttons] = {}
		out[spell.buttons][spell.gesture] = {"spell": spell_name, "targeting": spell.targeting}
	return out


## The horizontal span of a drawn line, which is how wide a snowfall, cloud, crack or pit is.
static func width_of(points: PackedVector2Array) -> float:
	if points.is_empty():
		return 0.0
	var left := points[0].x
	var right := points[0].x
	for p in points:
		left = minf(left, p.x)
		right = maxf(right, p.x)
	return right - left


## Name of a button combination, for the spellbook.
static func button_name(mask: int) -> String:
	var names: Array[String] = []
	if mask & LEFT:
		names.append("Left")
	if mask & MIDDLE:
		names.append("Middle")
	if mask & RIGHT:
		names.append("Right")
	return " + ".join(names)


## The spells that strike down a kind of thing in a wizard's way, and those that keep a watcher's
## shots off: each spell says so itself (`Spell.clears`, `covers`).
static func that_clear(kind: String) -> Array:
	return spells.keys().filter(func(n: String) -> bool: return spells[n].clears.has(kind))


static func that_cover() -> Array:
	return spells.keys().filter(func(n: String) -> bool: return spells[n].covers != "")


## The spells that do something to a body used against, as their data says (`Spell.strikes`).
static func that_strike() -> Array:
	return spells.keys().filter(func(n: String) -> bool: return not spells[n].strikes.is_empty())


## The spells cast for one's own sake, as their data says (`Spell.helps`).
static func that_help() -> Array:
	return spells.keys().filter(func(n: String) -> bool: return not spells[n].helps.is_empty())


## What answers a shot or a rival too close, found from what the spells do (`Spell.parts`): one that
## turns what flies along its way, one that puts up a shield, one that carries
## the caster off, one that drives the caster up, one that lets the caster fall slowly.
static func that_turn_shots() -> Array:
	return (spells.keys().filter(func(n: String) -> bool:
			return not Spell.among(spells[n].parts.filter(func(p: Dictionary) -> bool: return p.get("shape",
			"") == "along"), "turn").is_empty()))


static func that_shield() -> Array:
	return spells.keys().filter(func(n: String) -> bool: return spells[n].covers == "shield")


static func that_carry() -> Array:
	return (spells.keys().filter(func(n: String) -> bool:
			return not spells[n].effect_of("carry").is_empty()))


static func that_lift_caster() -> Array:
	return spells.keys().filter(func(n: String) -> bool:
		var drive: Dictionary = spells[n].effect_of("drive")
		return drive.get("way", "") == "up" and drive.get("where", "") == "self")


static func that_slow_a_fall() -> Array:
	return spells.keys().filter(func(n: String) -> bool:
		return spells[n].effect_of("state").get("state", "") == "featherlight")


static func that_come(way: String) -> Array:
	return spells.keys().filter(func(n: String) -> bool: return spells[n].strikes.get("by",
		"") in COMES[way])


## The attacks a Barrier turns away: what is thrown.
static func that_are_thrown() -> Array:
	return spells.keys().filter(func(n: String) -> bool: return spells[n].strikes.get("by",
		"") in ["shot", "lob"])
