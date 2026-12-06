extends Check
## The brain knows every spell. Each spell in the game is given, alone, to a wizard that the brain plays, in the place where a wizard would want it, and the
## wizard must cast it of its own accord (or, for the spells that raise it up to a rival over its head, get up to them). A spell whose data says nothing the brain
## can read (what it strikes with, how it helps, what it covers, mends or does to the world) fails at once. The ways over water are met by `cross_check`, and are only listed here.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/brain_spells_check.tscn            (add `-- only=Hex,Sneak` for some)
## It prints PASS or FAIL for each spell and exits with code 1 if any failed.

const SECONDS := 60.0       # how long each is given
const ELSEWHERE := {"Frost Bridge": "cross_check kind=flood", "Lily Pads": "cross_check kind=flood spells=Lily%Pads"}

## A spell that only sets something up (a curse, a hold, a way up to a rival) is worth nothing to a wizard with no way to hurt anyone, so these are given
## Ignite alongside.
const WITH_AN_ATTACK := ["Black Hole", "Faint", "Geyser", "Hailstorm", "Hex", "Ice Prison", "Leech", "Mudslide", "Oil Slick", "Tornado", "Updraft"]

## How each spell is set up: "gap" the pixels between the two wizards, and flags for what the spell is for. Spells not listed are tried with the defaults.
const SCENES := {
	"Icicles": {"ceiling": true},
	"Flare": {"dark": true}, "Dancing Lights": {"dark": true}, "Bathe": {"burning": true}, "Headwind": {"rush": true, "gap": 150.0}, "Glowcap": {"dark": true}, "Moonbeam": {"dark": true},
	"Adrenaline": {"tired": true}, "Sneak": {"low": true},
	"Cauterize": {"hurt": true, "gap": 1200.0}, "Breathe": {"hurt": true, "gap": 1200.0}, "Mud Mask": {"hurt": true, "gap": 1200.0}, "Healing Spring": {"hurt": true, "gap": 1200.0},  # (worn down to less than half, with no rival near: it mends)
	"Hunter's Mark": {"gap": 720.0, "seed": 4}, "Golem": {"gap": 200.0, "hold": true},  # (a spell for a rival close at hand and standing on the ground: the brain keeps away from one that is not, and a rival put on top of it is never on the ground)
	"Mirage": {"gap": 330.0, "page": true, "page_at": 150.0, "page_spell": "Mirage", "hold": true, "strong": true, "seed": 3},  # a rival some way off (in sight), and a real page for the false one to pass for (one it holds already: a page it wanted, it would go and take first, and then none would be left to pass for)
	"Scythe": {"gap": 80.0, "rush": true}, "Thunderclap": {"gap": 120.0, "rush": true}, "Silence": {"gap": 270.0}, "Tide Surf": {"gap": 220.0},
	"Stone Wall": {"shot_at": true}, "Smoke Screen": {"shot_at": true, "hold": true}, "Decoy": {"shot_at": true}, "Crimson Veil": {"shot_at": true},
	"Obsidian Armor": {"shot_at": true}, "Eclipse": {"shot_at": true, "gap": 300.0, "seed": 3, "hold": true},
	"Barrier": {"shot_at": true, "gap": 340.0, "hold": true}, "Gust": {"shot_at": true, "gap": 340.0, "hold": true}, "Shadow Step": {"shot_at": true},
	"Featherfall": {"fall": true, "spikes": true}, "Geyser": {"up": true}, "Updraft": {"up": true}, "Push": {"up": true, "rise": 100.0}, "Rocket Jump": {"up": true}, "Liana": {"up": true}, "Great Oak": {"up": true}, "Tornado": {"up": true},
}

var _only: Array = []


## Spikes that only say they are there.
class Spikes extends Node2D:
	var box := Rect2()

	func _ready() -> void:
		add_to_group("perils")

	func peril_at(point: Vector2) -> Dictionary:
		return {"harm": 30.0, "pace": 1.0} if box.has_point(point) else {}

	func peril_box() -> Rect2:
		return box

	func undone_by() -> Array:
		return []


## A rival that stands still.
class QuietBrain extends WizardBrain:
	func think(_delta: float) -> void:
		wizard.walk(0.0)


## A rival that stands still and throws a fireball at the wizard under test, now and then.
class ShootingBrain extends WizardBrain:
	var _timer := 1.0

	func think(delta: float) -> void:
		wizard.walk(0.0)
		_timer -= delta
		if _timer > 0.0 or wizard.pen.active():
			return
		var target: Wizard = null
		for other: Wizard in SpellTargets.wizards(wizard.get_tree()):
			if other != wizard and other.global_position.x > -5000.0:
				target = other
		if target == null:
			return
		_timer = 1.3
		var start: Vector2 = wizard.center() + Vector2(signf(target.center().x - wizard.center().x) * 12.0, -6.0)
		# A prop, not a wizard under test: the shot goes off at once, straight at the target (a stroke drawn while the test carries this wizard
		# about would be dragged by its view, as any wizard's is, and the shots would go astray).
		wizard.caster.cast_stroke(SpellData.SPELLS["Ignite"].buttons, BrainStrokes.line(start, start + (target.center() - start).normalized() * 90.0))


var _dice := 0  # dice=N rolls the dice differently, to look for a roll that fails
var _shard := []  # [K, N] when this run is one shard of the whole


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			_only = Array(arg.substr(5).replace("%", " ").split(","))
		elif arg.begins_with("dice="):
			_dice = int(arg.get_slice("=", 1))
		elif arg.begins_with("shard="):  # shard=K/N: only every Nth spell, from the Kth, so that a whole set can run side by side
			_shard = [int(arg.get_slice("=", 1).get_slice("/", 0)), int(arg.get_slice("/", 1))]
	var names: Array = SpellData.SPELLS.keys()
	names.sort()
	for spell_name: String in names:
		var spell: Spell = SpellData.SPELLS[spell_name]
		if spell.strikes.is_empty() and spell.helps.is_empty() and not spell.heals() and spell.covers == "" and spell.parts.is_empty():
			_verdict(false, "%s: its data says nothing the brain can work its worth out of" % spell_name)
	var turn := -1
	for spell_name: String in names:
		if not _only.is_empty() and not _only.has(spell_name):
			continue
		turn += 1
		if not _shard.is_empty() and turn % _shard[1] != _shard[0]:
			continue
		if ELSEWHERE.has(spell_name):
			print("NOTE  %s is met by %s" % [spell_name, ELSEWHERE[spell_name]])
			continue
		await _try(spell_name)
	print("the brain casts every spell" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## How far from the wizard the rival can stand: the wanted gap, or the nearest less than it where the ground is as high as the wizard stands (a world has gaps
## and hollows, and a rival put over one falls out of the world, or stands where it cannot be seen).
func _level_gap(world: World2D, spot: Vector2, wanted: float) -> float:
	var reach := wanted
	while reach > 60.0:
		var ground := SpellTargets.ground_below(world, spot + Vector2(reach, -200.0), 600.0)
		if absf(ground.y - spot.y) < 6.0:
			return reach
		reach -= 10.0
	return wanted


## One spell, in a fresh world: the wizard that holds it and a rival, on level ground.
func _try(spell_name: String) -> void:
	var scene: Dictionary = SCENES.get(spell_name, {})
	# An attack is wanted when there is a rival to use it on, so the rival keeps the same distance from it: a wizard left to itself with one spell against another's
	# may well do better to go and look for pages, and that is not what is being tried here.
	if not SpellData.SPELLS[spell_name].strikes.is_empty() and not scene.get("rush", false) and not scene.get("up", false):
		scene = scene.merged({"hold": true})
	state.hurry = 100.0
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = scene.get("seed", 8)
	var tree := get_tree()
	Dice.reset(spell_name.hash() + _dice)  # the same dice for the same spell, so that a failure comes again
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await tree.process_frame
	await tree.process_frame
	var person: Wizard = world.player
	var tester: Wizard = null
	var rival: Wizard = null
	for found: Wizard in tree.get_nodes_in_group("wizards"):
		if found == person:
			continue
		if tester == null:
			tester = found
		elif rival == null:
			rival = found
		else:
			found.set_physics_process(false)
			found.global_position = Vector2(-9000.0, -9000.0)
	for mob in tree.get_nodes_in_group("mobs"):
		mob.set_physics_process(false)
		mob.global_position = Vector2(-9000.0, -9000.0)
	for page in tree.get_nodes_in_group("pages"):
		page.queue_free()
	for gate in tree.get_nodes_in_group("field_portals"):
		gate.remove_from_group("field_portals")  # (the brain would otherwise go through a portal in a world of them, with no page left to want)
	world.set_process(false)  # or it carries the person back from the place it is put away to the place it began
	var spot: Vector2 = person.global_position
	person.set_physics_process(false)
	person.global_position = Vector2(-9000.0, -9300.0)
	var gap: float = scene.get("gap", 220.0)
	tester.global_position = spot
	tester.velocity = Vector2.ZERO
	if gap >= 600.0:
		gap = _level_gap(rival.get_world_2d(), spot, gap)
	rival.global_position = spot + Vector2(gap, 0.0)
	rival.velocity = Vector2.ZERO
	rival.brain = ShootingBrain.new(rival) if scene.get("shot_at", false) else QuietBrain.new(rival)
	rival.ledger = Ledger.of(["Ignite"])
	var top := spot.y  # the height the wizard must reach when it is to get up to the rival
	if scene.get("up", false):
		var ledge := StaticBody2D.new()
		var body := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(240.0, 40.0)
		body.shape = box
		ledge.add_child(body)
		top = spot.y - scene.get("rise", 120.0)
		body.one_way_collision = true  # a ledge in the world is a platform that can be jumped up through, and does not hide a rival standing on it
		ledge.position = Vector2(spot.x + 200.0, top + 20.0)
		ledge.collision_layer = 16
		world.add_child(ledge)
		rival.global_position = Vector2(spot.x + 200.0, top - 2.0)
	if scene.get("ceiling", false):
		var roof := StaticBody2D.new()
		var slab := CollisionShape2D.new()
		var plate := RectangleShape2D.new()
		plate.size = Vector2(1200.0, 40.0)
		slab.shape = plate
		roof.add_child(slab)
		roof.position = Vector2(spot.x + gap * 0.5, spot.y - 260.0)
		roof.collision_layer = 1
		world.add_child(roof)
	if scene.get("spikes", false):  # no fall hurts by itself: there is something below to get clear of
		var bed := Spikes.new()
		bed.box = Rect2(spot + Vector2(-300.0, -50.0), Vector2(600.0, 70.0))
		world.add_child(bed)
	if scene.get("page", false):
		var real := PagePickup.new()
		real.page = scene.get("page_spell", "Ignite")
		real.position = spot + Vector2(scene.get("page_at", -120.0), 0.0)
		world.add_child(real)
	if scene.get("dark", false):
		for node in tree.get_nodes_in_group("darkness"):
			node.color = Color(0.08, 0.08, 0.12)
	for k in 30:  # the pair settle on the ground
		await tree.physics_frame
	tester.ledger = Ledger.of([spell_name, "Ignite"] if spell_name in WITH_AN_ATTACK else [spell_name])
	if scene.get("fall", false):
		tester.global_position.y -= 700.0  # a long fall
		tester.velocity = Vector2.ZERO
		tester.eyes.snap()  # (as if it had walked off a ledge up there: its view is with it, not still sliding up after it)
	var time := 0.0
	var done := false
	while time < SECONDS and not done and not tester.dead:
		await tree.physics_frame
		time += 1.0 / 60.0
		if not is_instance_valid(rival) or not is_instance_valid(tester):  # (one has been taken out of the world: there is nothing left to try it on)
			break
		rival.stamina = 200.0
		if scene.get("burning", false):
			tester.burning_time = maxf(tester.burning_time, 3.0)  # (a flame on it that water would take off)
		if scene.get("rush", false):
			rival.global_position = tester.global_position + Vector2(70.0, 0.0)  # a rival who keeps on top of it
		elif scene.get("hold", false):  # and one who keeps its distance, so that its shots take as long to arrive each time, standing on the ground there
			var keep := tester.global_position + Vector2(gap, 0.0)
			rival.global_position = SpellTargets.ground_below(rival.get_world_2d(), keep + Vector2(0.0, -200.0), 600.0) + Vector2(0.0, -1.0)
			rival.velocity = Vector2.ZERO
		rival.max_stamina = 200.0
		if scene.get("tired", false):
			tester.stamina = minf(tester.stamina, 12.0)
		elif scene.get("low", false):
			tester.max_stamina = minf(tester.max_stamina, 80.0)
			tester.stamina = maxf(tester.stamina, 40.0)
		elif scene.get("hurt", false) and tester.mending.kind == "" and HealingSpring.of(tree, tester) == null:
			tester.max_stamina = minf(tester.max_stamina, 60.0)
			tester.stamina = maxf(tester.stamina, 50.0)
		elif scene.get("strong", false):  # (a book with no harm in it feels weak, and a weak wizard soon goes its way rather than fight: whole, it stands)
			tester.max_stamina = Wizard.MAX_STAMINA
			tester.stamina = Wizard.MAX_STAMINA
		else:
			tester.stamina = maxf(tester.stamina, 100.0)
			tester.max_stamina = maxf(tester.max_stamina, 150.0)
		if scene.get("fall", false) and tester.is_on_floor() and tester.last_spell != spell_name:
			tester.global_position.y -= 700.0  # and another, if the first was not enough
			tester.velocity = Vector2.ZERO
			tester.eyes.snap()
		if scene.get("up", false):
			done = tester.global_position.y <= top + 8.0 and tester.global_position.x > spot.x + 90.0
		else:
			done = tester.last_spell == spell_name
	var how := "reached the rival's ledge" if scene.get("up", false) else "cast it"
	var ended := "" if done or time >= SECONDS else (" ended early: the wizard under test is gone" if not is_instance_valid(tester) else (" ended early: the wizard under test is dead (stamina %.0f of %.0f)" % [tester.stamina, tester.max_stamina] if tester.dead else " ended early: the rival is gone"))
	_verdict(done, "%s: the brain %s (%.1f s; %s)%s" % [spell_name, how, time, (tester.brain as WizardBrain).status() if is_instance_valid(tester) else "gone", ended])
	world.queue_free()
	await tree.process_frame


