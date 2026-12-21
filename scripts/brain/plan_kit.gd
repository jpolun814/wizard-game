class_name PlanKit
extends RefCounted

## Pure-data snapshot of what a MovePlan reads during worker-thread search: which tiles the wizard
## has seen, its stamina value curve, and how its strokes are read. Optional Callables are kept as
## fallbacks for isolated tests that pass them directly instead of snapshotted data.

var knows := Callable()
var knows_view := Rect2()
var knows_seen := {}
var has_knows_snap := false

var stamina_price := Callable()
var stam_v := PackedFloat32Array()
var stam_cur := 0.0
var stam_inf := false
var has_stam_snap := false

var reads := Callable()
var read_bindings := {}
var read_tol := 0.0
var _reader: StrokeReader
var _read_cache := {}


func _init(kit: Dictionary) -> void:
	knows = kit.get("knows", Callable())
	if kit.has("knows_view"):
		knows_view = kit["knows_view"]
		knows_seen = kit.get("knows_seen", {})
		has_knows_snap = true
	stamina_price = kit.get("stamina_price", Callable())
	if kit.has("stam_v"):
		stam_v = kit["stam_v"]
		stam_cur = float(kit.get("stam_cur", 0.0))
		stam_inf = bool(kit.get("stam_inf", false))
		has_stam_snap = true
	reads = kit.get("reads", Callable())
	if kit.has("read_bindings"):
		read_bindings = kit["read_bindings"]
		read_tol = float(kit.get("read_tol", 0.0))


func knows_tile(tile: Vector2i) -> bool:
	if has_knows_snap:
		var ft := MoveMap.feet(tile)
		var sq := Vector2i((ft / (Vector2(BrainExplore.SQUARE) * float(MoveMap.TILE))).floor())
		return knows_view.has_point(ft) or knows_seen.has(sq)
	if knows.is_valid():
		return knows.call(tile)
	return true


func stamina_seconds(stam_cost: float, per_harm: float) -> float:
	if has_stam_snap:
		return StaminaValue.price_from(stam_v, stam_cur, stam_inf, stam_cost) * per_harm
	return PlanWays.stamina_seconds(stam_cost, stamina_price, per_harm)


## Whether the game would read a spell's shape turned to point a way as that spell (asked once for
## each two degrees).
func read_pointed(spell: Spell, angle: float) -> bool:
	if not reads.is_valid() and read_bindings.is_empty():
		return true
	var key := [spell.spell_name, "turned", roundi(rad_to_deg(angle) * 0.5)]
	if not _read_cache.has(key):
		var shape: PackedVector2Array = GestureTemplates.preview_points(spell.gesture)
		var turn := angle - (shape[shape.size() - 1] - shape[0]).angle()
		var drawn := PackedVector2Array()
		for point in shape:
			drawn.append((point - shape[0]).rotated(turn))
		var dense := BrainStrokes.densify(drawn)
		if reads.is_valid():
			_read_cache[key] = reads.call(spell.spell_name, spell.buttons, dense)
		else:
			if _reader == null:
				_reader = StrokeReader.new()
			_read_cache[key] = Caster.reads(_reader, read_bindings.get(spell.buttons, {}), dense,
				spell.spell_name, read_tol)
	return _read_cache[key]


## Whether the game would read a straight stroke bent through `middle` to `end` as the spell (asked
## once for each pair of angles, to two degrees).
func read_dragged(spell: Spell, middle: Vector2, end: Vector2) -> bool:
	if not reads.is_valid() and read_bindings.is_empty():
		return true
	return DragReads.reads(spell.spell_name, DragReads.shape(middle, end))
