class_name SuiteBody
extends Node2D
## A body that is no wizard and no creature: only what the world's laws ask of any body (see scripts/spells/substances.gd). The laws work on what a thing IS
## (is it wet, is it burning, is it oiled) and never on who or what it is or which spell made the water or the flame, so a test of a law uses this stand-in
## and not a spell. Add it to the tree (`add_child(auto_free(SuiteBody.new()))`) before a law touches it: putting a flame out draws smoke next to it.

var wet_time := 0.0
var burning_time := 0.0
var oiled_time := 0.0
var dead := false


func is_wet() -> bool:
	return wet_time > 0.0


func is_burning() -> bool:
	return burning_time > 0.0


func is_oiled() -> bool:
	return oiled_time > 0.0


func center() -> Vector2:
	return global_position
