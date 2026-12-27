class_name BrainLeads
extends RefCounted

## Where a wizard's spells start, from the middle of their body (`BrainAim.lead_of`), as worked out
## this tick. The threat model asks it for every place it weighs, and it hangs only on who, which
## side they cast to and whether the spell leaves the mouth or the end of what they hold. Every
## brain thinks before anything moves in a tick (`Minds`), so within one the answer stands; it is
## dropped when the tick changes.

var _tick := -1
var _kept := {}  # [who, side, from the mouth] -> the lead


func lead(leaves: String, who: Wizard, way: float) -> Vector2:
	if leaves == "body":
		return Vector2.ZERO
	var tick := Engine.get_physics_frames()
	if tick != _tick:
		_tick = tick
		_kept.clear()
	var key := [who.get_instance_id(), way, leaves == "mouth"]
	if not _kept.has(key):
		_kept[key] = BrainAim.lead_of(leaves, who, way)
	return _kept[key]
