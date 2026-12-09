class_name CheckWait
extends RefCounted
## Waits the network checks share. A wizard in a free-running match may still be sliding or falling, or be killed by one of the
## server's AI wizards, so a check that needs it standing still waits for that first (in game time, bounded) and says plainly when it
## cannot. Neither is a finding about the network.


## Waits until the wizard has moved less than a pixel in half a second (at most ten seconds). Returns "" when it is at rest, or why it
## is not: it died, or it never came to rest.
static func still(tree: SceneTree, wizard: Node) -> String:
	var last: Vector2 = wizard.global_position
	for half_second in 20:
		await tree.create_timer(0.5).timeout
		if wizard.dead:
			return "the wizard was killed during the check, nothing was measured (not a network fault)"
		if wizard.global_position.distance_to(last) < 1.0:
			return ""
		last = wizard.global_position
	return "the wizard never came to rest (speed %.0f px/s, not a network fault)" % wizard.velocity.length()
