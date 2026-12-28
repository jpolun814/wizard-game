extends "res://tests/support/brain_test.gd"

## An AI wizard points a shot from where it will leave: the gem of its staff, not its chest (#427).
## Its own stroke is drawn, read and cast as in a match, and has to strike.

const BEARINGS := [-90.0, 90.0, 0.0, 180.0, -45.0, -135.0, 45.0, 135.0]
const FAR := [90.0, 270.0]
const HIGH := 330.0  # how far over the floor it hangs, so that a rival fits under it
# The bearings (from its middle) at which a spell may be refused, for the gem is ahead of the body
# and under it: from there such a mark lies steeper than from the middle, past what the game reads.
# Water Jet, upward: steeper than about 53 degrees its cone is an Icicles V (`misread` in
# data/ai/stroke_drift.json; the owner keeps that limit, #295). Lodestone and Thorn Whip: their
# shapes are read only within 45 degrees of level (`BrainStrokes.TILT_MOST`), and Thorn Whip's
# downward ones are misread besides.
const MAY_REFUSE := {
	"Water Jet": [-45.0, -135.0],
	"Lodestone": [-45.0, -135.0, 45.0, 135.0],
	"Thorn Whip": [-45.0, -135.0, 45.0, 135.0],
}

var _misses := PackedStringArray()
var _aim := INF  # the angle the game read from the last stroke


## A brain that decides nothing of itself: its stroke is begun by the test.
class Still:
	extends WizardBrain

	func think(_delta: float) -> void:
		pass


func before_each() -> void:
	_lab.player.set_physics_process(false)  # (it is out of the way: it must not fall out of the room)
	await super()
	_brain = Still.new(_me)
	_me.brain = _brain
	_brain.set_level(9)
	_brain.skill = 1.0
	_brain.clumsy = 0.0  # no unsteady hand: what is asked here is where it points
	_me.ledger = Ledger.of(["Eldritch Blast", "Jolt", "Pebble", "Ignite"])
	_me.infinite_time = 1.0e9
	_me.global_position = TestStage.floor_spot(_lab, -20) + Vector2(0.0, -HIGH)
	_me.gravity = 0.0
	WizardHand.ensure_caster(_me).cast_resolved.connect(
		func(_spell: String, _kind: String, _at: Vector2, aim: float, _info: Dictionary) -> void:
			_aim = aim)


func after_all() -> void:
	if not _misses.is_empty():
		gut.p("how far each shot passed from the middle of its mark (px):\n" + "\n".join(_misses))
	super()


## The rival, hanging still at this much from it.
func _hang(off: Vector2) -> void:
	if is_instance_valid(_rival):
		_rival.free()
	_rival = _wizard_at(_me.global_position + off)
	_rival.gravity = 0.0
	_rival.infinite_time = 1.0e9
	_rival.grace = 0


## Looks, aims and draws this spell at the rival; gives how far from their middle the flight it was
## sent on passes, and whether it took stamina from them. {} when the hand would not draw it.
func _shoot(spell: String) -> Dictionary:
	for _k in 2:
		_me.eyes.snap()
		_brain._sense(0.3)
	_brain.opponent = _rival
	if not _brain.hand.can_draw(spell, {"w": _rival}):
		return {}
	_me.made.erase(spell)
	_aim = INF
	var stroke := _brain.hand.attack_stroke(spell)
	assert_true(_brain.hand.begin_cast(spell, stroke, 0.1), spell)
	_me.set_physics_process(true)
	for _k in 90:
		await wait_physics_frames(1)
		if _struck():
			break
	_me.set_physics_process(false)
	var out := {"cast": _me.made.has(spell), "miss": _passes(spell), "struck": _struck()}
	for node: Variant in _me.made.get(spell, []):
		if is_instance_valid(node):
			(node as Node).free()
	for node: Node in get_tree().get_nodes_in_group("shots"):
		node.free()
	return out


## Whether anything has been done to the rival: stamina taken, or a throw, or a state.
func _struck() -> bool:
	return (_rival.max_stamina < Wizard.MAX_STAMINA or _rival.shove != Vector2.ZERO
		or _rival.slow_time > 0.0 or _rival.wet_time > 0.0 or _rival.burning_time > 0.0)


## How near the middle of the rival the flight of the last cast comes, worked out from the angle
## the game read from the stroke, out of the gem, with what it falls on the way.
func _passes(spell: String) -> float:
	if _aim == INF:
		return INF
	var does: Dictionary = SpellData.spells[spell].strikes
	var speed: float = does.get("speed", 100000.0)
	var way := Vector2.from_angle(_aim)
	var from := SpellCast.start_of(SpellData.spells[spell], _me, _aim, WizardStance.launch_tip(_me))
	var least := INF
	var last := from
	for k in range(1, 2001):
		var t := k * 1.0 / speed
		var at := from + way * speed * t + Vector2(0.0, 0.5 * float(does.get("fall", 0.0)) * t * t)
		least = minf(least,
			_rival.center().distance_to(Geometry2D.get_closest_point_to_segment(_rival.center(),
			last, at)))
		last = at
	return least


func _strikes(spell: String, weapon: String, bearings: Array, far: Array) -> void:
	_me.magic.weapon = weapon
	for bearing: float in bearings:
		for gap: float in far:
			for facing: float in [1.0, -1.0]:
				_me.facing = facing
				_me.look_dir = 0.0  # (a cast leaves it turned)
				_hang(Vector2.from_angle(deg_to_rad(bearing)) * gap)
				await wait_physics_frames(2)
				var what := "%s, %s, %d deg, %d px, facing %d" % [spell, weapon, bearing, gap, facing]
				var shot := await _shoot(spell)
				if shot.is_empty():
					fail_test("not drawn: " + what)
					continue
				_misses.append("%s: %.1f%s" % [what, shot["miss"], "" if shot["struck"] else " MISSED"])
				assert_true(shot["struck"], "%s passed %.1f px from them" % [what, shot["miss"]])


func test_eldritch_blast() -> void:
	await _strikes("Eldritch Blast", "wand", BEARINGS, FAR)
	await _strikes("Eldritch Blast", "staff_skull", [-90.0, 90.0, 0.0, 180.0], FAR)


func test_pebble() -> void:
	await _strikes("Pebble", "wand", BEARINGS, FAR)
	await _strikes("Pebble", "staff_skull", [-90.0, 90.0, 0.0, 180.0], FAR)


func test_ignite() -> void:
	await _strikes("Ignite", "wand", BEARINGS, FAR)
	await _strikes("Ignite", "staff_skull", [-90.0, 90.0, 0.0, 180.0], FAR)


## Jolt is only drawn level (its data says so), so level is all there is to ask of it.
func test_jolt() -> void:
	await _strikes("Jolt", "wand", [0.0, 180.0], FAR)
	await _strikes("Jolt", "staff_skull", [0.0, 180.0], FAR)


## The bolt flies level at the height of the gem: it can be had by whoever that line crosses, and
## by no one over or under it.
func test_jolt_reaches_the_heights_its_line_crosses() -> void:
	var gem := WizardStance.launch_tip(_me).y - _me.center().y
	var half := Wizard.BODY_HEIGHT * 0.5
	for off: float in [gem - half + 2.0, gem + half - 2.0, gem - half - 6.0, gem + half + 6.0]:
		_hang(Vector2(250.0, off))
		await wait_physics_frames(2)
		var crosses := absf(off - gem) < half
		var shot := await _shoot("Jolt")
		_brain.picture.refresh()
		assert_eq(_brain.attack.possible("Jolt", _brain.picture.foes[0]), crosses,
			"%.0f px below its middle, the gem %.0f" % [off, gem])
		if crosses:
			assert_true(shot.get("struck", false), "%.0f px below its middle" % off)


## Rock across the line from the gem stops the shot, though the middle sees past it: there is then
## no shot to choose.
func test_no_shot_through_rock_the_middle_sees_past() -> void:
	_me.facing = 1.0
	_me.look_dir = 0.0  # (a cast leaves it turned)
	var gem := WizardStance.launch_tip(_me) - _me.center()
	# Hang the foe straight above the gem so the gem->foe line is separated horizontally from the
	# center->foe line regardless of release-pose height (273cfdf0 lowered gem.y to ~0).
	_hang(Vector2(gem.x, -160.0))
	await wait_physics_frames(2)
	_brain.clock += 5.0
	_me.eyes.snap()
	_brain._sense(0.3)
	var foe: Dictionary = _brain.picture.foes[0]
	assert_true(_brain.attack.possible("Eldritch Blast", foe), "with nothing between")
	var rock := StaticBody2D.new()
	var holder := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(4.0, 16.0)
	holder.shape = shape
	rock.add_child(holder)
	_lab.add_child(rock)
	rock.global_position = _me.center() + Vector2(gem.x, -40.0)
	await wait_physics_frames(2)
	assert_true(_brain.danger.clear_line(_me.center(), foe["center"]), "the middle sees them")
	assert_false(_brain.attack.possible("Eldritch Blast", foe), "rock across the line of the shot")
	rock.free()


## A pebble falls on the way, to a creature as to a rival.
func test_a_far_creature_is_lobbed_at() -> void:
	_me.facing = 1.0
	_me.look_dir = 0.0  # (a cast leaves it turned)
	_me.global_position = TestStage.floor_spot(_lab, -20) + Vector2(0.0, -HIGH)
	var mob := _creature_at(_me.global_position + Vector2(450.0, 0.0))
	mob.set_physics_process(false)
	mob.spawn_left = 0.0  # (it has risen: a shot can hurt it)
	await wait_physics_frames(2)
	_me.eyes.snap()
	var before: int = mob.hp
	var stroke := _brain.hand.strike_stroke("Pebble", mob.center())
	assert_true(_brain.hand.begin_cast("Pebble", stroke, 0.1), "it is drawn")
	_me.set_physics_process(true)
	for _k in 90:
		await wait_physics_frames(1)
		if mob.hp < before:
			break
	_me.set_physics_process(false)
	assert_lt(mob.hp, before, "the pebble drops short of it")


## Whom a rival's aimed shot was meant for is read from where it left them, wherever on the screen
## its stroke was drawn.
func test_a_shot_at_it_is_known_for_one() -> void:
	_hang(Vector2(270.0, 0.0))
	var other := _wizard_at(_me.global_position + Vector2(270.0, -270.0))
	await wait_physics_frames(2)
	for k in 2:
		_me.eyes.snap()
		_brain._sense(0.3)
	_rival.facing = -1.0
	var aim := (_me.center() - SpellCast.start_ahead(SpellData.spells["Pebble"], _rival, PI)).angle()
	var drawn_at := _me.center() + Vector2(-100.0, 0.0)  # (past it, for one who shoots its way)
	_brain.belief._cast_by("Pebble", drawn_at, aim, _rival)
	assert_eq(_brain.belief.record(_rival)["at_me"], 1)
	other.free()


## The ball rolls the way the mark lies, though its own start is farther on than the mark.
func test_a_ball_of_fire_rolls_at_a_mark_nearer_than_its_start() -> void:
	_me.magic.weapon = "staff_skull"
	var spell: Spell = SpellData.spells["Flaming Sphere"]
	for side: float in [1.0, -1.0]:
		_me.facing = side
		_me.look_dir = 0.0  # (a cast leaves it turned)
		var mark := _me.center() + Vector2(40.0 * side, 0.0)
		assert_gt((BrainAim.start(_brain, spell, mark) - mark).x * side, 0.0, "it starts past the mark")
		var stroke := MoveWorld.stroke_at(_brain.go, spell, mark)
		assert_eq(signf(StrokeMeasure.far_way(stroke).x), side, "side %d" % side)


## The rest of what an AI wizard points at an angle strikes too, level and slanting. What its hand
## draws is cast as itself; what it will not draw is only what `MAY_REFUSE` says.
func test_the_other_shots_and_the_streams() -> void:
	for spell: String in ["Frostbolt", "Lodestone", "Thorn Whip", "Water Jet", "Fire Breath",
			"Spore Puff"]:
		_me.ledger = Ledger.of([spell])
		_me.magic.weapon = "wand"
		for bearing: float in [0.0, 180.0, -45.0, -135.0, 45.0, 135.0]:
			for gap: float in [110.0, 180.0]:
				for facing: float in [1.0, -1.0]:
					_me.facing = facing
					_me.look_dir = 0.0  # (a cast leaves it turned)
					_hang(Vector2.from_angle(deg_to_rad(bearing)) * gap)
					await wait_physics_frames(2)
					var what := "%s, %d deg, %d px, facing %d" % [spell, bearing, gap, facing]
					var shot := await _shoot(spell)
					if shot.is_empty():
						assert_has(MAY_REFUSE.get(spell, []), bearing, "not drawn: " + what)
						continue
					assert_true(shot["cast"], "drawn and read as another spell: " + what)
					assert_true(shot["struck"], what)
