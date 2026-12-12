extends Node
## The server's half of cast_check's every-spell run (WIZARD_EVERY). Each spell is drawn in a room
## the spells before it did not leave hazards in (a Flytrap, a Black Hole and a Barbs would hurt, pull
## and break the next stroke), so when the person casts again, what the earlier casts left is taken
## away. A person who has fallen or fainted is stood back up with all their greatest stamina. Their
## stamina is left alone: the check reads what each cast cost.

const EVERY_TICKS := 60

var _ticks := 0
var _casts := 0
var _home := Vector2.INF


func _physics_process(_delta: float) -> void:
	_ticks += 1
	for node: Node in get_tree().get_nodes_in_group("wizards"):
		var person := node as Wizard
		if person == null or person.peer <= 1:
			continue
		if _home == Vector2.INF and _ticks > 120:
			_home = person.global_position  # (where they are put back after a spell pulled them off)
		if person.casts_made != _casts:
			_casts = person.casts_made
			_clear_before(person)
		if _ticks % EVERY_TICKS == 0:
			if person.dead:
				person.revive()
			person.fainted = false
			person.max_stamina = Wizard.MAX_STAMINA


## What the person's earlier spells made, except the one they have just cast.
func _clear_before(person: Wizard) -> void:
	for spell: String in person.made:
		if spell == person.last_spell:
			continue
		for made: Variant in person.made[spell]:
			if is_instance_valid(made) and not (made as Node).is_queued_for_deletion():
				if (made as Node).has_method(&"end"):
					made.call(&"end")
				else:
					(made as Node).queue_free()
		person.made[spell] = []
	if _home != Vector2.INF:
		person.global_position = _home
		person.velocity = Vector2.ZERO
