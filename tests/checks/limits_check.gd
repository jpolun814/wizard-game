extends Node

## The limits of a person's body and screen, which a brain's wizard is held to as well (CLAUDE.md section 12):
## - it sees only its own screen, and no one faded from sight by Sneak (the person at this machine included), unless a hex's star is over them;
## - a Decoy it did not see come out of nothing is taken for its caster;
## - a stroke must lie on its screen, only one is drawn at a time, none while a chant is typed;
## - the view follows the wizard, so a stroke drawn on the move is dragged: a click held still while walking draws a line;
## - its screen shakes as a person's would (an eruption or avalanche near it, an earthquake anywhere), and its hand shakes with it.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/limits_check.tscn

var _failures := 0


## A brain that only walks, at a set speed: for the stroke a moving wizard draws.
class Walker extends WizardBrain:
	var speed := 0.0

	func think(_delta: float) -> void:
		wizard.walk(speed)


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = 8
	state.hurry = 100.0
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var me: Wizard = world.player
	var rivals: Array[Wizard] = []
	for found: Wizard in get_tree().get_nodes_in_group("wizards"):
		if found != me:
			rivals.append(found)
	var looker := rivals[0]
	var other := rivals[1]
	for k in range(2, rivals.size()):
		rivals[k].set_physics_process(false)
		rivals[k].global_position = Vector2(-9000.0, -9000.0 - k * 100.0)
	other.set_physics_process(false)
	var brain: WizardBrain = looker.brain
	looker.ledger = Ledger.of([])  # a bare book: no Hunter's Mark or eye to find the hidden by, nothing of its own to cast
	await _settle()

	# Sight: its own screen, and nothing past it.
	me.set_physics_process(false)
	me.global_position = looker.global_position + Vector2(200.0, 0.0)
	await _frames(WizardBrain.THINK_EVERY + 3)  # (it looks every few frames)
	_verdict(brain.eyes_see(me), "a brain sees a person standing near it, on its screen")
	me.global_position = looker.global_position + Vector2(Eyes.HALF.x + 150.0, 0.0)
	await _frames(3)
	_verdict(not brain.eyes_see(me), "but not one past the edge of its screen")
	# Sneak hides the person at this machine too (it once did not).
	me.global_position = looker.global_position + Vector2(200.0, 0.0)
	me.fade_from_sight(20.0)
	await _frames(WizardBrain.THINK_EVERY + 3)  # (it looks every few frames)
	_verdict(not brain.eyes_see(me), "a person who has cast Sneak is not seen by a brain")
	var last_seen: Vector2 = brain.sight.known[me.get_instance_id()]["at"] if brain.sight.known.has(me.get_instance_id()) else Vector2.INF
	me.set_physics_process(false)  # (it stays where it is put: the world would carry a wizard set outside its bounds back to where the looker walks to)
	me.global_position = looker.global_position + Vector2(-Eyes.HALF.x - 4000.0, 0.0)  # they slip away unseen, out of its sight, and so far that a looker wandering after them in the wait does not come in sight of them again
	await _frames(30)
	var thought: Vector2 = brain.sight.seen_feet(me)
	_verdict(thought.distance_to(last_seen) < 2.0, "it thinks them where it last saw them, not where they went (%s)" % (thought - last_seen))
	var stood := looker.global_position
	for k in int((BrainSight.REMEMBER * brain.memory + 0.5) * 60.0):  # (a wizard of a higher level keeps them in mind longer)
		looker.global_position = stood  # held where it stands: it would walk to where it last saw them and come upon them again
		await get_tree().physics_frame
	_verdict(not brain.sight.known.has(me.get_instance_id()), "and after a while forgets them")
	me.global_position = looker.global_position + Vector2(200.0, 0.0)  # back on its screen, still faded
	await _frames(3)
	_verdict(not brain.eyes_see(me), "(still unseen on its screen)")
	var hex := Hex.new()
	hex.target = me
	hex.caster = looker  # the brain's own wizard cast it: a curse is seen by its caster
	world.add_child(hex)
	await _frames(3)
	_verdict(brain.eyes_see(me), "but a hexed one is, by the one who cast the dark star: it floats over them")
	hex.caster = other  # a curse cast by someone else is not the brain's to see
	await _frames(3)
	_verdict(not brain.eyes_see(me), "and a curse cast by another wizard does not show it")
	hex.caster = looker
	hex.queue_free()
	me.break_sneak()
	await _frames(3)

	# Strokes: on the screen, one at a time, never while typing.
	me.global_position = Vector2(-9000.0, -7000.0)
	looker.brain = Walker.new(looker)  # (its own brain would be about its own business: a chant, a spell of its own)
	looker.interrupt_cast()
	await _frames(20)
	var near := _dot(looker.center() + Vector2(40.0, -20.0))
	var far := _dot(looker.center() + Vector2(Eyes.HALF.x + 200.0, 0.0))
	_verdict(not looker.pen.begin(far, SpellData.LEFT, 0.5), "a stroke off the edge of its screen cannot be begun")
	_verdict(looker.pen.begin(near, SpellData.LEFT, 0.5), "one on its screen can")
	_verdict(not looker.pen.begin(near, SpellData.LEFT, 0.5), "but not a second while the first is drawn")
	looker.interrupt_cast()
	looker.brain = brain
	brain.chant.open("haste")
	_verdict(brain.chant.is_typing() and not looker.pen.begin(near, SpellData.LEFT, 0.5), "nor while a chant is being typed")
	_verdict(not brain.hand.begin_cast("Ignite", near, 0.5) and not brain.chant.is_typing(), "a brain that wants to draw closes the chant box first, and the words are lost")

	# The view drags a stroke: a click held still while the wizard walks draws a line, as it does for a person.
	var walker := Walker.new(looker)
	looker.brain = walker
	walker.speed = Wizard.SPEED
	await _frames(40)  # it is walking, and the view has caught up with it
	var drawn := [PackedVector2Array()]
	var spot := looker.center() + Vector2(0.0, -40.0)
	looker.pen.begin(_dot(spot, 40), SpellData.LEFT, 0.6)
	await _frames(45)
	drawn[0] = looker.pen.last_drawn()  # (where the cursor was put down, the screen's drag in it)
	var span := GestureTemplates.bounds(drawn[0]).size.x if drawn[0].size() > 1 else 0.0
	_verdict(span > 100.0, "a click held still while walking draws a line (%.0f px long)" % span)
	walker.speed = 0.0
	await _frames(40)
	drawn[0] = PackedVector2Array()
	looker.pen.begin(_dot(looker.center() + Vector2(0.0, -40.0), 40), SpellData.LEFT, 0.6)
	await _frames(45)
	drawn[0] = looker.pen.last_drawn()
	span = GestureTemplates.bounds(drawn[0]).size.x if drawn[0].size() > 1 else -1.0
	_verdict(span >= 0.0 and span < 4.0, "and standing still, a point (%.0f px)" % span)
	looker.brain = brain

	# A Decoy: taken for its caster unless it was seen coming.
	me.global_position = Vector2(-9000.0, -7000.0)  # (out of the way: the nearest figure it sees is the one it deals with)
	me.fade_time = 100.0  # (and out of sight, should the world put them back on its ground: a person put back beside it would be nearer than the shadow)
	other.global_position = Vector2(-9000.0, -8000.0)
	var shadow := Decoy.new()
	shadow.caster = other
	shadow.position = Vector2(-9000.0, -8500.0)  # conjured out of its sight
	world.add_child(shadow)
	await _frames(40)
	shadow.global_position = looker.global_position + Vector2(220.0, 0.0)
	for k in 12:  # (it looks about a few times a second, and what it takes the shadow for is settled at one of those looks)
		await _frames(10)
		if brain.sight.lure == shadow and brain.opponent == other:
			break
	_verdict(brain.sight.lure == shadow and brain.opponent == other, "a shadow it did not see conjured is taken for its caster")
	shadow.queue_free()
	await _frames(3)
	var seen := Decoy.new()
	seen.caster = other
	seen.position = looker.global_position + Vector2(220.0, 0.0)  # conjured before its eyes
	world.add_child(seen)
	await _frames(10)
	_verdict(brain.sight.lure != seen, "one it watched come out of nothing is known for a shadow")
	seen.queue_free()
	me.fade_time = 0.0

	# A page just read is looked at before its spell is drawn.
	looker.ledger = Ledger.of([])  # (a book with nothing in it, whatever pages the match dealt: Ignite may have been one)
	brain._read_until.clear()  # (and no memory of having read one before)
	await _frames(WizardBrain.THINK_EVERY + 1)  # (it takes in the new, empty book when it next looks)
	looker.ledger.learn("Ignite")
	await _frames(WizardBrain.THINK_EVERY + 1)
	_verdict(not brain.ready_to_cast("Ignite"), "a spell whose page was just read is not drawn at once")
	await _frames(int(WizardBrain.READ_MAX * 60.0) + 5)
	looker.stamina = looker.max_stamina  # (it may have spent itself meanwhile; the question is only whether the page has been read)
	_verdict(brain.ready_to_cast("Ignite"), "but is once the page has been looked at")

	# Shaking: a shake near the wizard shakes its own screen and its stroke; one far off does not; a still screen leaves the stroke alone.
	var line := PackedVector2Array([looker.global_position + Vector2(0, -40), looker.global_position + Vector2(80, -40)])
	for k in 6 * 60:  # (whatever shook before has died away: a fight or a fall near it in the world shakes it now and then)
		if looker.eyes.shake_px() < 0.1:
			break
		await _frames(1)
	_verdict(looker.eyes.shake_px() < 0.5 and _shaken(brain, line) == line, "a still screen leaves a stroke as it was drawn")
	GameCamera.shake_near(get_tree(), looker.global_position + Vector2(5000.0, 0.0), 0.8, 900.0)
	_verdict(looker.eyes.shake_px() < 0.5, "an eruption far off does not shake its screen")
	GameCamera.shake_near(get_tree(), looker.global_position + Vector2(100.0, 0.0), 0.8, 900.0)
	var shaken := _shaken(brain, line)
	_verdict(looker.eyes.shake_px() > 2.0 and shaken != line, "one close by shakes its screen (%.1f px) and the stroke it draws with it" % looker.eyes.shake_px())
	await _frames(int(3.0 * 60.0))
	_verdict(looker.eyes.shake_px() < 0.5, "and the shake dies away as a person's does")

	print("a brain is held to a person's limits" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## A stroke that does not move: the mouse held still, a button down.
func _dot(at: Vector2, count := 2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in count:
		out.append(at)
	return out


func _settle() -> void:
	await _frames(30)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _verdict(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1


## A stroke with each of its positions nudged as the screen's shaking (and a drained hand) nudges them as they are put down.
func _shaken(by: WizardBrain, points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(by.hand.shake_at(p))
	return out
