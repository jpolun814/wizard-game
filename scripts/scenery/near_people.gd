class_name NearPeople
extends RefCounted

## Where something that falls now and then all over a world is made: only near the people, as nobody
## sees it anywhere else. The world is parted into stretches of one width, and what falls in each is
## thrown from the seed, the time and the stretch: so every machine that makes a stretch has the
## same things fall in the same places, whichever of the people it is made for. (It must not go by
## this machine's own wizard: the dedicated server's is no person, and what fell near a person on
## their own screen was not where the server had it fall and strike.)


## The stretches with someone in them whom a person plays, each once.
static func stretches(tree: SceneTree, width: float) -> Array[int]:
	var out: Array[int] = []
	for wizard: Wizard in tree.get_nodes_in_group("wizards"):
		var stretch := floori(wizard.global_position.x / width)
		if wizard.human and not wizard.out_of_sight and not out.has(stretch):
			out.append(stretch)
	return out
