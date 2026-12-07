class_name ArenaDebug
extends RefCounted

## The F1 panel's and the test suite's shortcuts in an arena: clear the enemies, summon one on the
## far side of the player, and learn every spell. They are not part of a match, so they live
## apart from Arena.


## Takes every creature and every other wizard down at once.
static func clear_enemies(arena: Arena) -> void:
	for mob in arena.get_tree().get_nodes_in_group("mobs"):
		mob.take_damage(9999)
	for wizard: Wizard in arena.get_tree().get_nodes_in_group("wizards"):
		if wizard != arena.player:
			wizard.take_damage(9999)


## Puts a creature of this kind on the ground a little past the edge of the view, on the side the
## player faces.
static func summon_far_side(arena: Arena, kind: String) -> void:
	var player: Wizard = arena.player
	var zoom: float = player.get_node("Camera2D").zoom.x
	var half_view := arena.get_viewport().get_visible_rect().size.x * 0.5 / zoom
	var x := clampf(player.global_position.x + player.facing * half_view * 0.75,
		arena.gen.left_edge() + 24.0, arena.gen.right_edge() - 24.0)
	var ground := SpellTargets.solid_below(arena.get_world_2d(),
		Vector2(x, ArenaGen.GROUND_Y - 4.0 * ArenaGen.TILE))
	ArenaSpawns.add_mob(arena, kind, ground)


## Every spell is known to the player, and every chant.
static func learn_every_page(arena: Arena) -> void:
	arena.player.ledger.learn_all()
	arena.spellbook.refresh()
