class_name LavaBurn
extends RefCounted

## What lava does to a body in it, a pool's or the flame a lake swells up in: it burns as the body
## goes in, and again each half second it stays.


## Burns the body if lava's bite is due (`HarmClock`). It is a burn, with no moment of safety after
## it, so no blow just taken keeps it off.
static func burn(body: Node) -> void:
	if HarmClock.due(body, &"lava", Pond.TICK):
		SpellTargets.hurt(body, Pond.LAVA_DAMAGE, "Fire", false, true, null, false)
