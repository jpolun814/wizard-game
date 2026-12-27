class_name Perils
extends RefCounted

## What lies in the way, as it bears on whoever goes through it. A thing that harms or hinders says
## so itself: `peril_at(point)` gives the harm a second and the share of its pace a walker
## keeps there (and `still`: the harm a second to one that stands quiet in it, where that is
## another; `shared`: things of that name lying over one another harm as one; `jump`: false where it
## cannot jump; `after`: what it loses for having got into it at all, the first blow or the flame
## that has caught; `kind`: what sort of harm; `by_middle`: it takes a body by its middle alone,
## however wide, as the method of that name says of one that is only a danger), or nothing;
## `peril_box()` where it lies, and
## `undone_by()` the stuffs that put an end to it, of those a spell is made of (`Spell.made_of`).
## Nothing here, and nothing in the
## AI that reads it, pairs one spell with one thing: fire undoes what burns, whatever makes the
## fire.

## The world's laws of what undoes what kind of thing (the laws themselves are worked in FloraSpell,
## Elements, GasBank, Piranhas: this says them).
const PLANT := ["fire", "lightning"]    # lightning sets plants alight too
const LIVES_IN_WATER := ["lightning"]
const GAS := ["wind", "fire"]
# how close together places are asked about: a cell of liquid, the smallest thing that harms
const STEP := LiquidGrid.CELL


## Every one there is.
static func all(tree: SceneTree) -> Array[Node]:
	var out: Array[Node] = []
	for group: StringName in [&"danger", &"shoals", &"perils", &"ponds"]:
		for node in tree.get_nodes_in_group(group):
			if (is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("peril_at")
					and not out.has(node)):
				out.append(node)
	return out


## Somewhere in a box that a danger harms or hinders, or INF where it does so nowhere in it.
## The middle is asked about first, then the rest by columns, those nearest the middle first
## and each from its top down: what lies in a hollow (a pool run into a pit) may have only
## rock in the middle of its box, and a strike at the place found still lands as near its
## middle, and its top, as it can.
static func somewhere_in(danger: Object, box: Rect2) -> Vector2:
	if not danger.peril_at(box.get_center()).is_empty():
		return box.get_center()
	var columns := ceili(box.size.x / STEP)
	var middle := columns / 2
	for k in columns:
		var column := posmod(middle + ((k + 1) / 2) * (1 if k % 2 == 0 else -1), columns)
		var x := minf(box.position.x + (column + 0.5) * STEP, box.end.x)
		for row in range(ceili(box.size.y / STEP) - 1, -1, -1):
			var at := Vector2(x, box.end.y - 1.0 - row * STEP)
			if not danger.peril_at(at).is_empty():
				return at
	return Vector2.INF
