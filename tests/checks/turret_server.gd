extends Node
## The server's half of cast_check's turret test (WIZARD_TURRET): once a person is in the waiting
## room it stands them in front of the room's turret, facing it, and the person's machine casts at
## it with a real stroke. The turret's health must fall on that machine's screen.

const BEFORE_TICKS := 120  # ticks after a person is in the room
const GAP := 140.0  # how far in front of the turret the person is put

var _waited := 0
var _done := false


func _physics_process(_delta: float) -> void:
	if _done:
		return
	var turret: Mob = null
	for mob: Node in get_tree().get_nodes_in_group("mobs"):
		if mob is Mob and mob.kind == "turret":
			turret = mob
	var persons := get_tree().get_nodes_in_group("wizards").filter(
		func(w: Node) -> bool: return w is Wizard and w.peer > 1)
	if turret == null or persons.is_empty():
		return
	_waited += 1
	if _waited >= BEFORE_TICKS:
		_done = true
		var person: Wizard = persons[0]
		person.global_position = Vector2(turret.global_position.x - GAP, turret.global_position.y)
		person.velocity = Vector2.ZERO
		person.facing = 1.0
		print("TURRET server: the person stands ", GAP, " px before the turret")
