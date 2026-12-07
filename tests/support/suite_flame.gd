class_name SuiteFlame
extends Node2D
## A flame that is no spell's: only what the world's laws ask of a fire (scripts/spells/elements.gd). It is in the group "fires" and can be put
## out (`quench`), so the water laws act on it as on any flame. `quenched` says it has gone out. Used as the burning side of a law's test,
## so that the law is judged on what the flame IS, not on which spell made it.

var quenched := false
var lane := "fires"  # the group it burns in: "fires" for a flame, "flares" for a flare (the wind puts out a flare only)


func _ready() -> void:
	add_to_group(lane)


func quench() -> void:
	quenched = true
	remove_from_group(lane)
