class_name FallPlaces
extends RefCounted

## Where in a world what comes down from above falls: the rocks of a cave-in, the embers of an ash
## storm. The world is laid out in stretches about as wide as what a wizard has round them, and each
## stretch has falls of its own, whose places the seed and the world's age pick: so every machine
## has the same ones, wherever its own wizard stands, and everybody has their share.
## A stretch that no wizard is near is left alone, since nobody could see or feel it.

const SEEN := 700.0  # past the edge of the view, and room for a likeness that lags a little


## The stretches a wizard is near, as {the stretch's number: where it starts and ends, in pixels}.
## `columns` is how wide the world is, and `across` how wide a stretch should be.
static func near_wizards(tree: SceneTree, columns: int, across: float) -> Dictionary:
	var tile := float(ArenaGen.TILE)
	var from := SurfaceGen.MARGIN * tile
	var whole := (columns - SurfaceGen.MARGIN * 2) * tile
	var count := maxi(roundi(whole / across), 1)
	var width := whole / count
	var out := {}
	for wizard: Wizard in SpellTargets.standing(tree):
		var x := wizard.global_position.x - from
		for k in range(maxi(floori((x - SEEN) / width), 0),
				mini(floori((x + SEEN) / width), count - 1) + 1):
			out[k] = Vector2(from + k * width, from + (k + 1) * width)
	return out
