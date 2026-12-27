class_name Sight
extends RefCounted

## Whether one thing can be made out from another: the one measure of what is covered, asked by the
## screen's rules (the smoke veil), the brains' eyes, the creatures, the spells that need to see
## their mark, and the dedicated server. A blow of the body needs no sight. (Whether stone stands
## between is another question, and whoever needs it asks the ground itself.)


## True when what is at one point cannot be made out from another: more smoke lies between than
## sight goes through, or too little of it shows through everything drawn over it (a cloud, kelp,
## the dark of an eclipse). `looker` is who is looking (null when it is not known): their own
## Darkvision widens what is close to them, as it does on a person's screen (see Eclipse), and
## nobody else's does. `z` is the drawing order of what is looked at (a wizard's unless said): a
## picture covers only what is drawn under it.
static func blocked(tree: SceneTree, from: Vector2, to: Vector2, looker: Node, z := 0) -> bool:
	return hides(tree, from, to, looker,
		shown_through(tree.get_nodes_in_group("covers"), to, z))


## How much of what is at a point shows through the pictures drawn over it: a fact about the point,
## not about who looks. Once less than anyone can make out is left, no more of them are asked.
static func shown_through(covers: Array, point: Vector2, z: int) -> float:
	var through := 1.0
	for cover: Node2D in covers:
		if cover.z_index > z:
			through *= cover.lets_through(point)
			if through < Eyes.SEEN_UNLIT:
				break
	return through


## What depends on who looks: `blocked` for a point of which the pictures are already known to let
## `through` show.
static func hides(tree: SceneTree, from: Vector2, to: Vector2, looker: Node,
	through: float) -> bool:
	if smoke_between(tree.get_nodes_in_group("smoke_plumes"), from, to) > SmokePlume.DEPTH:
		return true
	for eclipse: Eclipse in tree.get_nodes_in_group("eclipses"):
		through *= eclipse.lets_through(to, from, Eclipse.sees(tree, looker))
	return through < Eyes.SEEN_UNLIT


## How much smoke lies on the line from one point to another, of all the plumes and banks together
## (the group "smoke_plumes"): what a person's screen is hazed by too (SmokeVeil).
static func smoke_between(plumes: Array, from: Vector2, to: Vector2) -> float:
	var smoke := 0.0
	for plume: Node2D in plumes:
		smoke += plume.smoke_along(from, to)
	return smoke


## True when `shows` says so of any point of a body. It is asked, as `shows(point, through)`, with
## what the pictures over the body let through at that point: of the middle first, then of the head,
## the feet and the two sides, and only when none of those shows of the rest (see BodyShares). It
## stops at the first point that shows.
static func any_of_body(body: Node2D, shows: Callable) -> bool:
	var points := BodyShares.of(body)
	var ask := func(at: Array) -> bool: return shows.call(at[0], at[1])
	return points.ends.any(ask) or points.any_other(body, ask)


## True when none of a body can be made out (any_of_body).
static func body_hidden(tree: SceneTree, from: Vector2, body: Node2D, looker: Node) -> bool:
	return not any_of_body(body, func(point: Vector2, through: float) -> bool:
		return not hides(tree, from, point, looker, through))
