extends GutTest

## #419: what a thing changes after it is cast is told to whoever comes in late (its `standing()`),
## or is named here with why a newcomer can do without it. A new field on a spell is easily
## forgotten there, so the scripts are read for every field they write once the cast is made.
## A name that no longer needs to be here fails too, so the list cannot go stale.
##
## What this reading cannot see: a field written from another script, what a script changes of the
## nodes under it, and the fields of Mob, Wizard and PagePickup, which have ways of their own of
## being shared (Mob.RAISED and the puppets, the synchronizer, the page's own standing()).

# what runs as a thing is made, or made again for a newcomer: nothing written there has "changed"
const MAKING := ["_init", "_ready", "_begin", "setup", "show_standing"]
const BASES_WITH_THEIR_OWN_WAY := ["Mob", "Wizard", "PagePickup"]

const STRUCK := "who it has struck or met lately: may start afresh"
const LOOK := "a clock or a picture of looks only: may start afresh"
const STEP := "a step's own working, made anew on the next one"
const GROUND := "read off the ground, which is the same for the newcomer"
const PARTS := "nodes and shapes the newcomer builds for itself"
const DRIVER := "kept only by the machine that drives it, which plans anew if it came back"
const FOLLOWS := "follows on the next tick from a field that is told"

const NOT_TOLD := {
	"bat_swarm": {"_bitten": STRUCK},
	"berry_bush": {"_gone": FOLLOWS, "_fire": PARTS, "_laid": PARTS, "_shape": PARTS},
	"blizzard": {"_frozen_here": STRUCK, "_chill": STRUCK, "_pile_timer": STEP,
		"_pile_shapes": PARTS, "_shape_heights": PARTS},
	"boulder": {"_pace": STEP, "_pull": STEP, "_recent": STEP, "_flying": FOLLOWS,
		"_last_bump": STRUCK},
	"dancing_lights": {"_next": LOOK},
	"decoy": {"_flash": LOOK, "_hint": PARTS, "_hint_done": "a hint to its own caster, shown once",
		"_told_at": DRIVER, "_told_walk": DRIVER, "_tell_in": DRIVER,
		"_dead": "a dead one is freed at once and no longer stands"},
	"eagle": {"rider": "named in the cast itself, which the recipe runs again"},
	"earthquake": {"_knocked": "its own machine's record for the replay"},
	"eclipse": {"_lights": STEP, "_lights_frame": STEP, "_veil": PARTS},
	"fight_or_flight": {"_mark": PARTS},
	"firewall": {"_flames": PARTS, "_embers": PARTS, "_shape": PARTS},
	"flaming_sphere": {"_turn": LOOK, "_puff": LOOK, "_burnt": STRUCK, "_struck": STRUCK,
		"_drag": STEP},
	"flora_spell": {"_gone": FOLLOWS, "_fire": PARTS, "_laid": PARTS, "_shape": PARTS},
	"flytrap": {"_sunk": LOOK, "_victim": "told through held()", "_gone": FOLLOWS,
		"_fire": PARTS, "_laid": PARTS, "_shape": PARTS},
	"frost_bridge": {"level": "the cast's level, set by the recipe"},
	"geyser": {"_steam": LOOK, "_riders": STRUCK, "_scalded": STRUCK},
	"hailstorm": {"_tick": STEP, "_floors": GROUND, "_ground": GROUND},
	"hazard": {"_shape": PARTS},
	"headwind": {"_puff": LOOK, "_layering": LOOK, "_ring": LOOK},
	"hound": {"page": "told through held() while carried", "_share": STEP, "_leg": DRIVER,
		"_path": DRIVER, "_wait": DRIVER, "_fails": DRIVER, "_nav": DRIVER, "_next": DRIVER,
		"_leapt": DRIVER, "_goal": DRIVER, "_portals": DRIVER, "_danger": DRIVER, "_met": DRIVER,
		"_passed": DRIVER, "_dropping": DRIVER},
	"ice_prison": {"_encased": "built anew from `held`, which is told"},
	"icicle": {"_struck": STRUCK},
	"insect_plague": {"_tick": STEP, "_target": STEP, "_stung": STEP},
	"invincible_snail": {"_shove": "a push that dies away in a moment"},
	"lily_pads": {"_statics": PARTS, "_gone": FOLLOWS, "_fire": PARTS, "_laid": PARTS,
		"_shape": PARTS},
	"moonbeam": {"_look": LOOK, "_floors": GROUND},
	"mudslide": {"_surface": GROUND, "_left": GROUND, "_right": GROUND, "_tick": STEP,
		"_peril_box": GROUND},
	"octopus": {"_anchor": "where its caster was last seen standing: taken anew",
		"_arms": PARTS, "_foot": GROUND, "_ready_at": STRUCK},
	"oil_slick": {"_surface": GROUND, "_left": GROUND, "_right": GROUND,
		"_lit": "it is freed in the tick it is lit"},
	"shadow_self": {"_posing": LOOK,
		"_waiting": "casts to copy, held only where they are decided and sent to all from there"},
	"spore_puff": {"_trail": LOOK, "_reported_bad_puff": "a fault said once", "_way": FOLLOWS},
	"stone_wall": {"_slab": PARTS, "_growing": PARTS, "_stages": PARTS},
	"supernova": {"_glow": LOOK},
	"tide_surf": {"_water": STEP, "_water_of": STEP,
		"_shoved": STRUCK, "_floor": GROUND, "_foam_front": LOOK, "_foam_grow": LOOK,
		"_foam_surface": LOOK, "_foam_top": LOOK, "_foam_layer": PARTS, "_sound": PARTS,
		"modulate": "it sinks away once spilled, and a newcomer's is taken away at once",
		"caster": "let go of only by a wave that has given way, which is over"},
	"tornado": {"_dying": FOLLOWS, "_flung": STRUCK, "_shots": STEP,
		"_outside": STEP},
	"voodoo_doll": {"_jolt": LOOK},
}

const WRITES := (r"(?<![\w.])(?:self\.)?%s(?:\[[^\]]*\]|\.[xy]|\.position\.[xy])*\s*" +
	r"(?:=(?!=)|\+=|-=|\*=|/=|\|=)")
const CHANGES := (r"(?<![\w.])%s(?:\[[^\]]*\])?\.(?:append|append_array|erase|clear|push_back|" +
	r"push_front|insert|resize|fill|remove_at|pop_back|pop_front|pop_at|set|sort|assign|merge)\(")
# a throw of a thing's own dice moves them on; where they have got to is told as `_<field>_state`
const THROWS := r"(?<![\w.])%s\.rand\w*\("


func test_what_changes_is_told_or_named() -> void:
	var scripts := _scripts("res://scripts")
	var by_class := {}
	for path: String in scripts:
		var named := _first(scripts[path], r"(?m)^class_name (\w+)")
		if named != "":
			by_class[named] = path
	var problems: Array[String] = []
	var seen: Array[String] = []
	for path: String in scripts:
		if _first(scripts[path], r"(?m)^func (standing)\(\) -> PackedStringArray") == "":
			continue
		var file := path.get_file().get_basename()
		seen.append(file)
		var chain: Array[String] = [scripts[path]]
		while true:
			var base := _first(chain.back(), r"(?m)^extends (\w+)")
			if not by_class.has(base) or BASES_WITH_THEIR_OWN_WAY.has(base):
				break
			chain.append(scripts[by_class[base]])
		var untold := _untold(chain)
		var named: Dictionary = NOT_TOLD.get(file, {})
		for field: String in untold:
			if not named.has(field):
				problems.append("%s: %s changes (in %s) and is neither told nor named" % [file,
					field, untold[field]])
		for field: String in named:
			if not untold.has(field):
				problems.append("%s: %s is named, but it is told, gone or unchanged" % [file, field])
	for file: String in NOT_TOLD:
		if not seen.has(file):
			problems.append("%s is named, but nothing of it stands" % file)
	assert_gt(seen.size(), 40, "the scripts were not read")
	assert_eq(problems, [] as Array[String], "\n".join(problems))


## The fields of a script (and of the spell scripts it is made from) that it writes once made, and
## does not tell: field -> the function that writes it.
static func _untold(chain: Array[String]) -> Dictionary:
	var fields: Array[String] = []
	var told: Array[String] = []
	for text: String in chain:
		for found in RegEx.create_from_string(
			r"(?m)^(?:@\w+(?:\([^)]*\))?\s+)*var (\w+)").search_all(text):
			fields.append(found.get_string(1))
		var list: String = _functions(text).get("standing", "")
		for found in RegEx.create_from_string(r'"(\w+)"').search_all(list):
			told.append(found.get_string(1))
	var untold := {}
	for text: String in chain:
		var functions := _functions(text)
		for function: String in functions:
			if MAKING.has(function):
				continue
			var body: String = functions[function]
			for field: String in fields:
				if (not told.has(field) and (RegEx.create_from_string(WRITES % field).search(body)
						or RegEx.create_from_string(CHANGES % field).search(body))):
					untold[field] = function
			for field: String in fields:
				if (not told.has("_%s_state" % field)
						and RegEx.create_from_string(THROWS % field).search(body)):
					untold[field] = function
			# (a tween carries on where no field says how far it has got: tween a told field)
			for found in RegEx.create_from_string(
					r'tween_property\(\s*self,\s*"(\w+)').search_all(body):
				if not told.has(found.get_string(1)):
					untold[found.get_string(1)] = function
	return untold


## Each function of a script, comments left out.
static func _functions(text: String) -> Dictionary:
	var functions := {}
	var current := ""
	var header := RegEx.create_from_string(r"^(?:static )?func (\w+)")
	for line: String in text.split("\n"):
		var found := header.search(line)
		if found != null:
			current = found.get_string(1)
		elif line != "" and not line[0] in [" ", "\t", "#", "\r"]:
			current = ""
		if current != "":
			functions[current] = String(functions.get(current, "")) + line.get_slice("#", 0) + "\n"
	return functions


static func _first(text: String, pattern: String) -> String:
	var found := RegEx.create_from_string(pattern).search(text)
	return found.get_string(1) if found != null else ""


## Every script under a folder: path -> text.
static func _scripts(folder: String) -> Dictionary:
	var scripts := {}
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			scripts[folder.path_join(file)] = FileAccess.get_file_as_string(folder.path_join(file))
	for inner: String in DirAccess.get_directories_at(folder):
		scripts.merge(_scripts(folder.path_join(inner)))
	return scripts
