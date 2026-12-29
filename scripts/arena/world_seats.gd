class_name WorldSeats
extends RefCounted

## The seats of a match: which wizard sits where, who plays it (a person on this machine, a person
## on another, or a brain) and how the match goes on when one
## leaves or falls. The wizards themselves are in `world.seats`; this works out where they start and
## watches over them.

var world: World

# on the host: the seats whose fall has been seen, and whose pages have been dropped
var _fallen := {}


func _init(owner: World) -> void:
	world = owner


## The player's seat in the match. The dedicated server holds no seat (-1); playing alone it is 0;
## in a network game it is the seat the server assigned this client.
func my_seat() -> int:
	if Net.dedicated:
		return -1
	return maxi(Net.seat_of(Net.my_id()), 0) if Net.online() else 0


## Where each seat starts, in the world. Playing alone the player has a place of their own and the
## others the places farthest from it,
## in an order drawn from the seed; in a network game every seat's place is drawn from the seed, so
## every machine agrees on them.
func places() -> Array[Vector2]:
	var places := world.spawn_tiles.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value + 4421
	var out: Array[Vector2] = []
	if Net.online():
		for k in range(places.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var swap: Vector2i = places[k]
			places[k] = places[j]
			places[j] = swap
		for seat in world.WIZARDS:
			out.append(world.stand_at(places[seat % places.size()]))
		return out
	places.sort_custom(func(a: Vector2i,
		b: Vector2i) -> bool: return absi(a.x - world.start_tile.x) > absi(b.x - world.start_tile.x))
	# the player's own place is taken out by name: one over it in the same column sorts as near
	places.erase(world.start_tile)
	# which look starts where is drawn from the seed: the one between the others has the hardest start
	for k in range(world.WIZARDS - 2, 0, -1):
		var j := rng.randi_range(0, k)
		var swap: Vector2i = places[k]
		places[k] = places[j]
		places[j] = swap
	out.append(world.stand_at(world.start_tile))
	for i in world.WIZARDS - 1:
		out.append(world.stand_at(places[i]))
	return out


## The wizard of one seat, at its seat's place holding the pages its seat was dealt: the player's
## own, the people on other machines, and brains in the seats nobody took. The host plays the
## brains; every other machine has a likeness of each. Asked for seat by seat, in order.
func spawn_seat(seat: int) -> void:
	var places := places()
	if not Net.dedicated and seat == my_seat():
		world.seats.append(world.player)
		return
	var state: Dictionary = world.state.vitals[seat] if world.carried else {"alive": true}
	var person := _person_for_seat(seat)
	# a seat whose person left, or a brain beaten in an earlier world
	if person == 0 or (person < 0 and not state["alive"]):
		world.seats.append(null)
		return
	var wizard: Wizard
	if person > 0:
		wizard = ArenaSpawns.add_person(world, person, places[seat], seat)
		if not state["alive"]:
			WizardBody.stay_fallen(wizard)  # beaten in an earlier world: it watches, unseen
	elif Net.online() and not Net.is_host():
		wizard = _brains_likeness(seat, places[seat])
	else:
		wizard = ArenaSpawns.add_wizard(world, Net.looks.rival_look(seat), places[seat],
			WizardNet.name_for_seat(seat))
		wizard.nav = world.nav
	if state.has("max") and not wizard.is_likeness():
		# (the machine that drives a wizard keeps its stamina: a brain's on the host, and on the
		# dedicated server a person's too)
		wizard.max_stamina = state["max"]
		wizard.stamina = state["stamina"]
	wizard.ledger = world.ledgers[seat]
	world.seats.append(wizard)


## On the server: the peer id in a seat (0 if departed, -1 if AI). On a client: 0 if the seat
## departed (from `Net.seat_states`), or -1 otherwise (clients never receive other peer IDs).
func _person_for_seat(seat: int) -> int:
	if not Net.online():
		return -1
	if Net.is_host():
		return Net.roster[seat] if seat < Net.roster.size() else -1
	if seat < Net.seat_states.size():
		return 0 if Net.seat_states[seat] == 0 else -1
	return -1


## Once every seat has its wizard.
func watch_roster() -> void:
	for wizard in world.seats:
		if wizard != world.player:
			world.rivals.append(wizard)
	if Net.online():
		Net.roster_changed.connect(on_roster_changed)
		on_roster_changed()  # (someone may have left while the world was loading)


## Hands seat 0's player wizard over to an AI brain (used by headless soak tests and AI arenas).
func give_player_to_a_brain() -> void:
	world.player.human = false
	WizardHand.ensure_caster(world.player)
	world.player.brain = world.new_brain(world.player)
	world.player.nav = world.nav


## On a dedicated server nobody is at the machine: its placeholder `player` is not a seat and is
## hidden so all 8 seats belong to players or brains.
func hide_server_anchor() -> void:
	world.player.human = false
	world.player.gone = true
	world.player.visible = false
	world.player.remove_from_group(&"wizards")
	world.player.set_physics_process(false)


## On a machine other than the host: a likeness of the wizard in a seat, on the server.
func _brains_likeness(seat: int, feet: Vector2) -> Wizard:
	var wizard: Wizard = world.WIZARD_SCENE.instantiate()
	wizard.name = WizardNet.name_for_seat(seat)
	wizard.peer = 0
	wizard.human = false
	wizard.look = Net.looks.rival_look(seat)
	wizard.position = feet
	wizard.set_multiplayer_authority(1)
	world.add_child(wizard)
	WizardNet.share(wizard)
	return wizard


## Someone left the game: their wizard falls where it stands, on every machine.
func on_roster_changed() -> void:
	if (Net.dedicated and not world.match_end.won
			and Net.roster.all(func(peer: int) -> bool: return peer <= 0)):
		# the last person has left: the brains would only play on to themselves, so the server goes back
		# to the waiting room for the next people
		world.match_end.decide()
		world.get_tree().create_timer(2.0).timeout.connect(world.match_end.back_to_room)
		return
	if Net.is_host():
		for wizard in world.rivals:
			if (is_instance_valid(wizard) and wizard.human and wizard.peer > 0
					and not Net.roster.has(wizard.peer) and not wizard.dead):
				WizardBody.abandon(wizard)
	else:
		for seat in world.seats.size():
			var wizard := world.seats[seat]
			if (is_instance_valid(wizard) and wizard != world.player and not wizard.dead
					and seat < Net.seat_states.size() and Net.seat_states[seat] == 0):
				WizardBody.abandon(wizard)


## On the host: a wizard that has fallen leaves its whole book where it fell, for anyone to read, on
## every machine. Someone who was on the way here when they left the game has no wizard to fall:
## their book lies where they would have started.
func watch_falls() -> void:
	if world.leaving:
		return  # (who goes on is settled: the book of one who leaves now lies in the next world)
	for seat in world.seats.size():
		var wizard := world.seats[seat]
		if _fallen.has(seat) or (wizard != null
				and (not is_instance_valid(wizard) or not wizard.dead)):
			continue
		_fallen[seat] = true
		# one beaten in an earlier world dropped its book there
		if world.carried and not world.state.vitals[seat]["alive"]:
			continue
		if wizard != null:
			world.pages.drop(wizard)
		else:
			world.pages.leave_book(world.ledgers[seat], places()[seat], "Seat%d" % seat)
