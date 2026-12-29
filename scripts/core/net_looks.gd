class_name NetLooks
extends RefCounted

## What each seat in a shared game looks like: the look a person's wizard wears (the one they made,
## or one made up for their seat until they make one), and the look a brain's wizard wears
## in a seat.
## It keeps the looks other people have said they chose (see `Net.say_style`). Split out of Net
## (issue #37): Net keeps the connection, the seats and the sending; this keeps how the seats look.

## peer id -> look: the wizard each other person has chosen to play (server)
var _styles := {}
## seat index -> look: relayed by the server when server_relay is disabled (clients)
var _seat_styles := {}
var _net: Node


func _init(owner: Node) -> void:
	_net = owner


## A person has said which wizard they play.
func chose(peer: int, look: String) -> void:
	_styles[peer] = look


## The server has told this client which look a seat wears.
func chose_seat(seat: int, look: String) -> void:
	_seat_styles[seat] = look


## Drops cached seat looks for seats that are now empty or out of range (clients).
func prune_seat_styles(states: Array) -> void:
	for seat in _seat_styles.keys():
		if int(seat) >= states.size() or int(states[seat]) == 0:
			_seat_styles.erase(seat)


## A person has left: the look they chose is no longer kept.
func forget(peer: int) -> void:
	_styles.erase(peer)


## The look a person's wizard wears: the one they made, or until they have, the first seat's (the
## host's, or the one person's playing alone) starting look and
## the others' made up from their seat, so that two people who have not chosen yet do not look
## alike. (A look saved by an older game, of the found figures, is not one.)
func look_of(peer: int) -> String:
	var chosen := ""
	if peer == _net.my_id():
		chosen = str(GameSettings.get_value("look"))
	elif _styles.has(peer):
		chosen = _styles[peer]
	if WizardLook.is_look(chosen):
		return chosen
	var seat: int = _net.seat_of(peer)
	return PartsLook.default_look() if seat <= 0 else _seat_look(seat, 0)


## A look made up for a seat, the same on every machine for the same match: attempt is how many
## times it has been made again to get away from another look.
func _seat_look(seat: int, attempt: int) -> String:
	var host := _net.get_tree().get_first_node_in_group(&"match_host") as MatchHost
	return (PartsLook.seeded_look((host.state.seed_base if host != null else 0) * 131
			+ seat * 7919 + attempt * 104729 + 17))


## The person in a seat (their peer id), or 0 when a brain has it. On a client other humans' peer
## IDs are hidden, so only its own seat returns its peer id.
func _person_in_seat(seat: int) -> int:
	if _net.online():
		if _net.is_host():
			return _net.roster[seat] if seat < _net.roster.size() else 0
		return _net.my_id() if seat == _net.my_seat else 0
	return _net.my_id() if seat == 0 else 0


## The look the wizard in a seat wears, a person's or a brain's.
func look_of_seat(seat: int) -> String:
	var person := _person_in_seat(seat)
	if person > 0:
		return look_of(person)
	if _seat_styles.has(seat):
		return String(_seat_styles[seat])
	return rival_look(seat)


## The look a brain's wizard in a seat wears: made up from the match and the seat, so every machine
## makes the same, and made again if a person already wears it.
func rival_look(seat: int) -> String:
	var taken: Array[String] = []
	for s in WorldGraph.PLAYERS:
		var person := _person_in_seat(s)
		if person > 0:
			taken.append(look_of(person))
		elif _seat_styles.has(s):
			taken.append(String(_seat_styles[s]))
	var look := _seat_look(seat, 0)
	var attempt := 1
	while taken.has(look) and attempt < 10:
		look = _seat_look(seat, attempt)
		attempt += 1
	return look
