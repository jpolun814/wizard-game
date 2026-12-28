class_name FrostBridge
extends Node

## Frost Bridge: a wavy line drawn across water freezes the surface under it into ice you can walk
## on, and drawn on the ground it freezes the ground into
## a sheet of ice. All ice is slippery (a wizard on it cannot stop or turn quickly), fire melts it,
## and it thaws by itself after a while (see Pond and IceSheet).

const STEP := 16.0          # how finely the ground under the line is read
const LEVEL := 6.0          # how much the ground may rise or fall along a sheet, in pixels
const UNDER := 60.0         # how far under the ground a line may be drawn and still freeze it
# the water's and the ground's terms, read at the cast's level in _ready (a level grows their time)
var water: Dictionary = {}
var ground: Dictionary = {}
var shortest := 0.0  # the least ground worth freezing
var level := 1  # the spell's level when cast (SpellCast.add sets it)

# the drawn line, in world points; set before the effect enters the tree
var line := PackedVector2Array()
# how long ago it was cast: only a bridge over water stays to count it, so that one who comes in
# late can be told how long the pond has left (the ice is the pond's own). Set before it enters the
# tree when it is made again for them
var age := 0.0


func _ready() -> void:
	var parts: Array = SpellData.spells["Frost Bridge"].parts_at(level)
	water = Spell.among(parts, "floor")
	ground = Spell.among(parts, "slick", "ground")
	shortest = float(ground["least"])
	var box := GestureTemplates.bounds(line)
	var frozen := 0
	var over_water := 0
	for pond in get_tree().get_nodes_in_group("ponds"):
		# The line must be drawn near the pond's surface: on it, or a little above or below.
		var span: Dictionary = PondQueries.ice_span(pond, box.position.x, box.end.x)
		if span.is_empty():
			continue
		var surface_y: float = span["level"]
		if box.end.y < surface_y - float(water["reach"]) or box.position.y > surface_y + pond.depth:
			continue
		if pond.freeze_span(box.position.x, box.end.x, float(water["for"]) - age):
			frozen += 1
			over_water += 1
	if frozen == 0:
		frozen = 1 if _freeze_ground(box) else 0
	if frozen == 0:
		FloatText.spawn(get_parent(), box.get_center() + Vector2(0, -20), "Nothing to freeze",
			Color("#9fd8ff"), 0.9)
	if over_water == 0:
		queue_free()


func _physics_process(delta: float) -> void:
	age += delta
	if age >= float(water["for"]):
		queue_free()


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["age"])


## Whether the line was drawn near enough to ground at this height to freeze it.
func _drawn_near(box: Rect2, height: float) -> bool:
	return box.end.y >= height - float(ground["reach"]) and box.position.y <= height + UNDER


## Freezes the level ground under the line into a sheet of ice: the longest stretch under it that
## stays level. False where the line was not drawn near ground, or no stretch is long enough.
func _freeze_ground(box: Rect2) -> bool:
	var world := get_viewport().world_2d
	# Every point is read for itself, from the highest the ground may stand and still be near the
	# line: what stands under one part of it, or hangs well over it, says nothing about the rest.
	var from := box.position.y - UNDER - LEVEL - 1.0
	var start := 0.0
	var best_y := 0.0
	var reach := 0.0
	var run_start := 0.0
	var run_level := INF  # (no stretch yet)
	var x := box.position.x
	while x <= box.end.x:
		var found := SpellTargets.ground_below(world, Vector2(x, from), 1200.0)
		# (under a wall there is no ground to freeze: the sheet stops at it)
		var here := INF if OpenGround.built_over(world, found) else found.y
		if absf(here - run_level) > LEVEL:
			# a step: a new stretch begins, if the line was drawn near the ground here
			run_level = here if _drawn_near(box, here) else INF
			run_start = x
		if run_level != INF and x - run_start > reach - start:
			start = run_start
			best_y = run_level
			reach = x
		x += STEP
	if reach - start < shortest:
		return false
	var sheet := IceSheet.new()
	sheet.width = reach - start
	sheet.thaws = true
	sheet.melt_seconds = float(ground["for"])
	sheet.position = Vector2(start, best_y)
	get_parent().add_child(sheet)
	Sfx.cue("Frost Bridge", "ice", Vector2((start + reach) * 0.5, best_y))
	Shatter.spawn(get_parent(), Vector2((start + reach) * 0.5, best_y), Color("#cdeeff"))
	return true
