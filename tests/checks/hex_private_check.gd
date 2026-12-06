extends Node

## A Hex is private to the wizard who cast it (owner, 2026-12-04; handoff chapter 26, item 1). Three wizards: A casts a Hex on B, B has faded
## from sight (Sneak), and C is the person at this machine. C must not see B, A must; A's blow on B does half again as much, C's does the
## usual; B's bubble shows the curse to A and to B on their own screen, and to nobody else; and when A dies the Hex is gone.
## A faded wizard is not found by bumping into it: nobody without the Hex sees B, however close (the old 50 px bump is gone).
##
##     godot --headless --fixed-fps 60 --audio-driver Dummy --path . tests/checks/hex_private_check.tscn

var _failures := 0


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = 8
	state.hurry = 100.0
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await _frames(3)
	var person: Wizard = world.player
	var rivals: Array[Wizard] = []
	for found: Wizard in get_tree().get_nodes_in_group("wizards"):
		if found != person:
			rivals.append(found)
	var caster := rivals[0]  # A
	var hexed := rivals[1]  # B
	for k in range(2, rivals.size()):
		rivals[k].set_physics_process(false)
		rivals[k].global_position = Vector2(-9000.0, -9000.0 - k * 100.0)
	for wizard: Wizard in [caster, hexed, person]:
		wizard.set_physics_process(false)  # (they stay where they are put)
	var base := caster.global_position
	caster.global_position = base
	hexed.global_position = base + Vector2(150.0, 0.0)
	person.global_position = base + Vector2(-150.0, 0.0)
	await _frames(30)
	hexed.fade_from_sight(20.0)
	_verdict(hexed.is_faded(), "B has faded from sight")

	# No Hex: a faded wizard is not made out, not by a stranger and not even bumped into.
	person.global_position = hexed.global_position + Vector2(10.0, 0.0)
	_verdict(not hexed.is_seen_by(person), "without a Hex, a faded wizard 10 px away is not seen (the bump is gone)")
	person.global_position = base + Vector2(-150.0, 0.0)

	# A casts a Hex on B.
	var hex := Hex.new()
	hex.target = hexed
	hex.caster = caster
	world.add_child(hex)
	await _frames(3)
	_verdict(hexed.is_seen_by(caster), "A, who cast the Hex, sees B")
	_verdict(not hexed.is_seen_by(person), "C does not see B")
	_verdict(not hexed.is_seen_by(null), "nor does anything else that is not the caster")

	# The bubble: only A, and B on their own screen, show the curse. The recorder logs it for everyone.
	for viewer: Wizard in [caster, hexed, person]:
		_as_viewer(viewer, world)
		hexed.bubbles.tick()
		var drawn := hexed.bubbles.drawn().has("hexed")
		var expect := viewer == caster or viewer == hexed
		_verdict(drawn == expect, "B's bubble shows the curse to %s: %s" % [_name_of(viewer, caster, hexed), str(expect)])
	hexed.bubbles.tick()
	_verdict(hexed.bubbles.states().has("hexed"), "the match log still records the Hex for everyone (the true state)")
	_as_viewer(person, world)

	# The damage: half again from A, the usual from C.
	hexed.max_stamina = 200.0
	hexed.stamina = 200.0
	hexed.take_damage(10, false, false, null, caster)
	var from_caster := 200.0 - hexed.max_stamina
	hexed.max_stamina = 200.0
	hexed.stamina = 200.0
	hexed.take_damage(10, false, false, null, person)
	var from_person := 200.0 - hexed.max_stamina
	_verdict(is_equal_approx(from_caster, 15.0), "A's blow on B does half again as much (%.0f)" % from_caster)
	_verdict(is_equal_approx(from_person, 10.0), "C's blow on B does the usual (%.0f)" % from_person)

	# When A dies the Hex ends.
	caster.dead = true
	await _frames(3)
	_verdict(not is_instance_valid(hex) or hex.is_queued_for_deletion(), "when A dies, the Hex is gone")
	print("RESULT  ", "FAILED" if _failures > 0 else "ok")
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## Makes `viewer` the person at this machine (the one in the "player" group), as a match would.
func _as_viewer(viewer: Wizard, world: World) -> void:
	for wizard: Node in get_tree().get_nodes_in_group("player"):
		wizard.remove_from_group("player")
	viewer.add_to_group("player")


func _name_of(viewer: Wizard, caster: Wizard, hexed: Wizard) -> String:
	if viewer == caster:
		return "the caster (A)"
	if viewer == hexed:
		return "the hexed wizard (B)"
	return "a stranger (C)"


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _verdict(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1
