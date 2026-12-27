extends NetworkStage

## Under the dedicated server every blow is struck there, and each person's machine is told of the
## ones for its play log (#446): their own wizard's, and no more of anyone else than they are shown.

const PERSON := 2
const OTHER := 3


## What a match records, kept in memory.
class Catcher:
	extends MatchRecorder

	var rows: Array = []

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	func _exit_tree() -> void:
		pass  # (there is no file to close)

	func _recording() -> bool:
		return true

	func _write(type: String, fields := {}) -> void:
		rows.append([type, fields.duplicate()])


func after_each() -> void:
	Net.interest.active = false
	Net.interest.seen = {}
	super()


## Two people's wizards on the server, each told of the other only when `seen`.
func _people(seen: bool) -> Array[Wizard]:
	var world := await _world_on_the_server([1, PERSON, OTHER])
	var out: Array[Wizard] = [world.seats[1], world.seats[2]]
	Net.interest.active = true
	Net.interest.seen = {PERSON: {String(out[0].name): true}, OTHER: {String(out[1].name): true}}
	if seen:
		Net.interest.seen[PERSON][String(out[1].name)] = true
		Net.interest.seen[OTHER][String(out[0].name)] = true
	out[0].max_stamina = 80.0
	return out


func test_both_people_in_a_blow_are_told_of_it() -> void:
	var people: Array[Wizard] = await _people(true)
	var hurt := String(people[0].name)
	var by := String(people[1].name)
	assert_eq(BlowNews.words(people[0], people[1], "Fireball", 9.0), [
		[people[0], [hurt, by, "Fireball", 9.0, 80.0]],
		[people[1], [hurt, by, "Fireball", 9.0, null]]])


func test_nobody_is_told_of_one_they_are_not_shown() -> void:
	var people: Array[Wizard] = await _people(false)
	assert_eq(BlowNews.words(people[0], people[1], "Fireball", 9.0), [
		[people[0], [String(people[0].name), "", "Fireball", 9.0, 80.0]],
		[people[1], ["", String(people[1].name), "Fireball", 9.0, null]]])


func test_a_blow_on_oneself_is_told_once_and_a_brains_to_nobody() -> void:
	var people: Array[Wizard] = await _people(true)
	assert_eq(BlowNews.words(people[0], people[0], "", 2.0).size(), 1)
	var brains := get_tree().get_nodes_in_group("wizards").filter(
		func(w: Wizard) -> bool: return w.peer == 0)
	assert_eq(BlowNews.words(brains[0], brains[1], "Fireball", 2.0), [])
	assert_eq(BlowNews.words(brains[0], people[1], "Fireball", 2.0).size(), 1, "the striker's")


func test_what_is_told_is_written_in_the_persons_log() -> void:
	var world := await _first_world()
	_join_the_server()
	var own := ArenaSpawns.add_person(world, multiplayer.get_unique_id(), world.player.global_position)
	var rival: Wizard = world.rivals[0]
	var log := Catcher.new()
	add_child_autofree(log)
	world.recorder = log
	own._log_blow(String(own.name), String(rival.name), "Fireball", 9.0, 71.0)
	own._log_blow("", String(own.name), "Fireball", 4.0, null)
	world.recorder = null
	assert_eq(log.rows.size(), 2)
	var taken: Dictionary = log.rows[0][1]
	assert_eq([log.rows[0][0], taken["victim"], taken["by"], taken["with"], taken["amount"],
		taken["max_stamina"]], ["hit", own.get_instance_id(), rival.get_instance_id(), "Fireball",
		9, 71])
	var dealt: Dictionary = log.rows[1][1]
	assert_eq([dealt["victim"], dealt["by"], dealt["amount"], dealt["max_stamina"], dealt["x"]],
		[null, own.get_instance_id(), 4, null, null])


## A fall comes on the server's reliable line, behind the blow that did it: a snapshot, which can
## overtake that, does not fell the person's wizard and close their log.
func test_a_snapshot_does_not_fell_the_persons_wizard() -> void:
	var world := await _first_world()
	_join_the_server()
	var own := ArenaSpawns.add_person(world, multiplayer.get_unique_id(), world.player.global_position)
	own.set_physics_process(false)
	var told := WizardState.snapshot(own)
	told["dead"] = true
	WizardPredict.reconcile(own, told, 0)
	assert_false(own.dead)
