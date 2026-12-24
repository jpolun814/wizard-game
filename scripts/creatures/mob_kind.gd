class_name MobKind
extends Resource

## One kind of enemy, as data: how tough, fast and hard-hitting it is, its school and weakness, its
## art and what it shoots. Each
## lives in its own file in res://data/mobs/ and Mob.kinds finds them by scanning that folder.

@export var id := ""                 ## the name the game summons it by
@export var sort_order := 0          ## where it comes in the summon menu
@export var display_name := ""
@export_multiline var desc := ""     ## what the debug panel and Insight say about it
@export_enum("melee", "ranged", "wizard") var role := "melee"
## false for one only a spell makes, which the debug panel does not summon
@export var summonable := true
@export var art := "skeleton"        ## the folder of frames in art/chars or art/mobs
@export var scale := 1.0
@export var hp := 30
@export var school := ""
@export var weak := ""    ## the school it takes extra damage from, if any
@export var resist := ""  ## and the one it takes none from, if any
@export var damage := 0
@export var speed := 1.0
@export var effect := ""             ## the special behavior: burning, explode, smash, dummy...
## what a ranged or flying one fires: interval, damage and the flags it needs
@export var shot := {}


## Every kind there is a file for, by its id, in their order.
static func load_all() -> Dictionary:
	var found: Array[MobKind] = []
	for file in ResourceLoader.list_directory("res://data/mobs"):
		file = file.trim_suffix(".remap")  # an exported game lists remapped resources under this name
		if file.ends_with(".tres") or file.ends_with(".res"):
			found.append(load("res://data/mobs/" + file))
	found.sort_custom(func(x: MobKind, y: MobKind) -> bool: return x.sort_order < y.sort_order)
	var out := {}
	for kind in found:
		out[kind.id] = kind
	return out
