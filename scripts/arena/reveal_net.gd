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
	if not Net.netserver:
		return
	var arena := get_parent() as Arena
	var peer := multiplayer.get_remote_sender_id()
	var facts := facts_for(arena, peer, arena.get_node_or_null(WizardNet.name_for(peer)) as Wizard,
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
			or not Net.interest.view_of(arena, asker).has_point(pointer)):
		return {}
	var spells := []
	for spell_name: String in SpellData.spells:
		if about.ledger.knows_spell(spell_name):
			spells.append(spell_name)
	return {"stamina": about.stamina, "max": about.max_stamina, "spells": spells}


## On the server, each snapshot gap: tells every person who their Scrying Eye is on, and the way
## their Hunter's Mark points (see Interest.scry and Interest.hunt_dir). Only to machines that
## have this scene, and a message counts as told only once it is sent.
func tell(interest: Interest, persons: Dictionary) -> void:
	var arena := get_parent() as Arena
	for peer: int in persons:
		if not Net.is_here(peer):
			continue
		var scried: String = interest.scry.get(peer, "")
		var before: String = _eye_told.get(peer, "")
		if scried != before:
			_eye_told[peer] = scried
			eye_is.rpc_id(peer, scried)
			# the little eye over the watched wizard shows only to those who are told of them
			for mark: Array in [[before, false], [scried, true]]:
				var marked := arena.get_node_or_null(NodePath(String(mark[0]))) as Wizard
				for other: int in persons:
					if (marked != null and other != peer and Net.is_here(other)
							and interest.tells(other, marked)):
						arena.show_eye.rpc_id(other, String(mark[0]), mark[1])
		if interest.hunt_dir.has(peer):
			_hunt_told[peer] = true
			hunt_is.rpc_id(peer, float(interest.hunt_dir[peer]), true)
		elif _hunt_told.has(peer):
			_hunt_told.erase(peer)
			hunt_is.rpc_id(peer, 0.0, false)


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
