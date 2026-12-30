class_name RevealNet
extends Node

## What the dedicated server tells a person about rivals they have chants for (Stage 4 of
## docs/handoff/29_authoritative_server.md): who their Scrying Eye is on, and what Insight shows
## of a rival. A rival's stamina and pages are private, so they are asked for and answered, never
## synced. It is a child of the arena called "Reveal", so its rpc calls are at one path everywhere.

## The wizard this person's Scrying Eye is on, as the server chose them (empty: none). See
## Interest.scry.
var eye_target := ""
## The wizards (by name) whose person has said the Chant of the Scrying Eye in this world, which
## holds for the world only. Kept on the server (see Interest.scry).
var scryers := {}

var _eye_told := {}  # peer id -> the wizard we last told that person their Scrying Eye is on
var _eyes_up := {}  # peer id -> {wizard name: true}: the little eyes that person has been told of
var _hunt_told := {}  # peer id -> true while their machine is being told the way of a mark
var _arrow: HuntDirection  # on a person's machine: what the edge arrow points at


func _init() -> void:
	name = "Reveal"


@rpc("authority", "call_remote", "reliable")
func eye_is(wizard_name: String) -> void:
	eye_target = wizard_name


## A person's pointer rests on a rival while Insight is on: the server says what Insight shows, if
## it may (see `facts_for`).
@rpc("any_peer", "call_remote", "reliable")
func ask_insight(wizard_name: String, pointer: Vector2) -> void:
	if not Net.dedicated:
		return
	var arena := get_parent() as Arena
	var peer := multiplayer.get_remote_sender_id()
	if not Net.abuse.allow_rpc(peer, "ask_insight", Time.get_ticks_msec()):
		var uid := String(Net.connections[peer]["uuid"]) if Net.connections.has(peer) else str(peer)
		Net.event_log.record("rate_limited", {"uuid": uid, "rpc": "ask_insight"})
		return
	var wname := WizardNet.name_for(peer)
	if wname == "":
		return
	var facts := facts_for(arena, peer, arena.get_node_or_null(wname) as Wizard,
		wizard_name, pointer)
	if not facts.is_empty():
		insight_is.rpc_id(peer, wizard_name, facts["stamina"], facts["max"], facts["spells"])


@rpc("authority", "call_remote", "reliable")
func insight_is(wizard_name: String, stamina: float, max_stamina: float, spells: Array) -> void:
	(get_parent() as Arena).insight.learned(wizard_name, stamina, max_stamina, spells)


## What Insight may tell the person at this peer about a rival: nothing (empty) unless they have
## said the chant, the rival is one they are told of, and the pointer is on their screen and by the
## rival.
static func facts_for(arena: Arena, peer: int, asker: Wizard, wizard_name: String,
	pointer: Vector2) -> Dictionary:
	var about := arena.get_node_or_null(NodePath(wizard_name)) as Wizard
	if (asker == null or about == null or asker.dead or about.dead or about == asker
			or not asker.ledger.is_settled("insight") or not Net.interest.tells(peer, about)
			or not pointer.is_finite()  # (no test of how far off it is holds for NAN)
			or about.center().distance_to(pointer) > InsightTip.REACH
			or not Net.interest.screen_of(arena, asker).has_point(pointer)):
		return {}
	var spells := []
	for spell_name: String in SpellData.spells:
		if about.ledger.knows_spell(spell_name):
			spells.append(spell_name)
	return {"stamina": about.stamina, "max": about.max_stamina, "spells": spells}


## On the server, each snapshot gap: tells every person who their Scrying Eye is on, who else
## carries the little eye, and the way their Hunter's Mark points (see Interest.scry and
## Interest.hunt_dir). Only to machines that have this scene, and a message counts as told only once
## it is sent.
func tell(interest: Interest, persons: Dictionary) -> void:
	var arena := get_parent() as Arena
	var here := persons.keys().filter(Net.is_here)
	for message: Array in eye_marks(interest, here):
		arena.show_eye.rpc_id(message[0], message[1], message[2])
	for peer: int in here:
		var scried: String = interest.scry.get(peer, "")
		if scried != _eye_told.get(peer, ""):
			_eye_told[peer] = scried
			eye_is.rpc_id(peer, scried)
		if interest.hunt_dir.has(peer):
			_hunt_told[peer] = true
			hunt_is.rpc_id(peer, float(interest.hunt_dir[peer]), true)
		elif _hunt_told.has(peer):
			_hunt_told.erase(peer)
			hunt_is.rpc_id(peer, 0.0, false)


## The little eyes to put up and take down, as [peer, wizard name, on], for the people who have this
## scene. A person should see it over every wizard someone else watches and they are told of. Either
## can change while the other holds, so what each has been told is kept and only the difference is
## sent.
func eye_marks(interest: Interest, here: Array) -> Array:
	var arena := get_parent() as Arena
	var out := []
	for peer: int in here:
		var wanted := {}
		for watcher: int in interest.scry:
			var name_watched := String(interest.scry[watcher])
			var watched := arena.get_node_or_null(NodePath(name_watched)) as Wizard
			if watcher != peer and watched != null and interest.tells(peer, watched):
				wanted[name_watched] = true
		var told: Dictionary = _eyes_up.get(peer, {})
		for named: String in told:
			if not wanted.has(named):
				out.append([peer, named, false])
		for named: String in wanted:
			if not told.has(named):
				out.append([peer, named, true])
		_eyes_up[peer] = wanted
	# (someone without the scene has no eyes up: it is all said again if they come back)
	for peer: int in _eyes_up.keys():
		if not here.has(peer):
			_eyes_up.erase(peer)
	return out


## On a person's machine: the way their Hunter's Mark points, or that it is over. Only a direction
## comes: the arrow at the edge of the screen needs no more.
@rpc("authority", "call_remote", "unreliable_ordered")
func hunt_is(angle: float, on: bool) -> void:
	var arena := get_parent() as Arena
	if not on:
		if is_instance_valid(_arrow):
			_arrow.queue_free()
		return
	if not is_instance_valid(_arrow):
		_arrow = HuntDirection.new()
		arena.add_child(_arrow)
	_arrow.point(arena.player.center(), angle)
