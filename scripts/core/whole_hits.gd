class_name WholeHits
extends RefCounted

## Whole points of damage for an effect that hits again and again, where each hit is worth a
## fraction (a tick of 3.3 at level 2). The fraction a target is owed is kept per target, so over
## the hits the whole damage comes out at the full share: 3.3 a tick gives 3, 3, 3, then 4. One
## helper for every repeated-hit effect (CLAUDE.md, "one helper, not copies"). The effect keeps
## its own `owed` dictionary for as long as it lasts, so the fraction outlives each single hit.


## What this hit deals to `target`: `amount` plus what it was owed, whole points only. The rest
## is kept in `owed` for the next hit.
static func take(owed: Dictionary, target: Object, amount: float) -> int:
	var key := target.get_instance_id()
	var total: float = owed.get(key, 0.0) + amount
	var whole := floori(total)
	owed[key] = total - float(whole)
	return whole
