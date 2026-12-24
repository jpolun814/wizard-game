class_name PlanKit
extends RefCounted

## Pure-data snapshot of what a MovePlan reads during worker-thread search: which tiles the wizard
## has seen and its stamina value curve. Optional Callables are kept as fallbacks
## for isolated tests that pass them directly instead of snapshotted data.

var knows := Callable()
var knows_view := Rect2()
var knows_seen := {}
var has_knows_snap := false

var stamina_price := Callable()
var stam_v := PackedFloat32Array()
var stam_cur := 0.0
var stam_inf := false
var has_stam_snap := false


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
