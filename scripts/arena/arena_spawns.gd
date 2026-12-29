class_name ArenaSpawns
extends RefCounted

# the wizard's scene: made here, so that Arena can name it without this file reading Arena while it
# compiles
const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

## Makes the wizards and creatures that stand in an arena: a person who plays on another machine,
## a wizard that a brain plays, and the mobs that the worlds, the labs and the tutorials put down.
## They are made here and not in Arena, which keeps the scene's own doing. Each takes the arena it
## stands in, which it adds them to.


## A person who plays on another machine, standing at a point (see Net).
static func add_person(arena: Arena, peer_id: int, feet: Vector2, seat := -1) -> Wizard:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	var seat_index := seat if seat >= 0 else Net.seat_of(peer_id)
	wizard.name = (WizardNet.name_for_seat(seat_index) if seat_index >= 0
		else WizardNet.name_for(peer_id))
	wizard.peer = peer_id
	wizard.human = peer_id > 0
	wizard.look = (Net.looks.look_of(peer_id) if peer_id > 0
		else Net.looks.look_of_seat(maxi(seat_index, 0)))
	wizard.position = feet
	# (in the open sky nobody stands: the server's copy of a person must fly as theirs does, or it
	# falls to the rock under the world, and their machine, told so, falls with it)
	wizard.flying = arena.flies()
	wizard.fly_box = arena.fly_box()
	arena.add_child(wizard)
	WizardNet.share(wizard)
	return wizard


## A wizard that a brain plays, in a look made of parts, standing at a point on the ground. One with
## a name of its own is a seat of a match, which a network game shows on every machine (see World).
static func add_wizard(arena: Arena, look: String, feet: Vector2, seat_name := "") -> Wizard:
	var wizard: Wizard = WIZARD_SCENE.instantiate()
	wizard.look = look
	wizard.human = false
	wizard.position = feet
	if seat_name != "":
		wizard.name = seat_name
	wizard.brain = arena.new_brain(wizard)  # (after its place and name, which its dice come from)
	wizard.flying = arena.flies()
	wizard.fly_box = arena.fly_box()
	arena.add_child(wizard)
	if seat_name != "" and Net.online():
		WizardNet.share(wizard)
	return wizard


## A creature standing at a point. A kind that is a wizard (a giant's or a golem's role) is made as
## a wizard.
static func add_mob(arena: Arena, kind: String, feet: Vector2) -> Node2D:
	if Mob.kinds[kind].role == "wizard":
		return add_wizard(arena, PartsLook.seeded_look(kind.hash()), feet)
	var mob := Arena.MOB_SCENE.instantiate()
	mob.kind = kind
	mob.player = arena.player
	mob.position = feet
	arena.add_child(mob)
	return mob
