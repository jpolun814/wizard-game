extends Node

## One AI wizard in a real world, with the book it is given, and a rival that stands still. Facts about a spell may be changed before it begins; what it casts is
## counted. Run through tools/ai_follows_facts.py, which says what to change and what should follow.
##
##     godot --headless --fixed-fps 60 --path . ai_tools/arena/facts_probe.tscn -- book=Glowcap dark=1 gap=1200 seconds=120 dice=0 [cost=Ignite:40] [lasts=Glowcap:8]

## A rival that stands still.
class QuietBrain extends WizardBrain:
	func think(_delta: float) -> void:
		WizardMotion.walk(wizard, 0.0)


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	var asked := {"book": "", "dark": "0", "gap": "220", "seconds": "60", "dice": "0", "cost": "", "lasts": ""}
	for arg in OS.get_cmdline_user_args():
		asked[arg.get_slice("=", 0)] = arg.get_slice("=", 1).replace("%", " ")
	var costs := _changes(asked["cost"])
	for spell_name: String in costs:  # the game and the AI both read this one
		SpellData.spells[spell_name].cost = costs[spell_name]
	var lasting := _changes(asked["lasts"])
	for spell_name: String in lasting:  # what the AI reads; the world is made to match below
		var helps: Dictionary = SpellData.spells[spell_name].helps.duplicate()
		helps["light"] = lasting[spell_name]
		SpellData.spells[spell_name].helps = helps

	state.hurry = 100.0
	state.random_start = false
	state.arrive_by_portal = false
	state.next_seed = 8
	Dice.reset(int(asked["dice"]) + 77)
	var tree := get_tree()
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
	world.set_process(false)
	var spot: Vector2 = person.global_position
	person.set_physics_process(false)
	person.global_position = Vector2(-9000.0, -9300.0)
	var gap := float(asked["gap"])
	tester.global_position = spot
	rival.global_position = spot + Vector2(gap, 0.0)
	rival.brain = QuietBrain.new(rival)
	rival.ledger = Ledger.of(["Ignite"])
	if asked["dark"] == "1":
		for node in tree.get_nodes_in_group("darkness"):
			node.color = Color(0.08, 0.08, 0.12)
	for k in 30:
		await tree.physics_frame
	tester.ledger = Ledger.of(Array(asked["book"].split(",")))
	var cast := {}
	world.casting.cast_made.connect(func(spell: String, _origin: Vector2, _aim: float, who: Wizard) -> void:
		if who == tester:
			cast[spell] = int(cast.get(spell, 0)) + 1)
	var born := {}  # glowcap id -> when it was first seen
	var time := 0.0
	while time < float(asked["seconds"]) and is_instance_valid(tester) and not tester.dead:
		await tree.physics_frame
		time += 1.0 / 60.0
		rival.stamina = 200.0
		rival.max_stamina = 200.0
		tester.max_stamina = Wizard.MAX_STAMINA
		if lasting.has("Glowcap"):  # the cap in the world goes out when the changed figure says it does
			for cap: Node in tree.get_nodes_in_group("glowcaps"):
				born.get_or_add(cap.get_instance_id(), time)
				if time - float(born[cap.get_instance_id()]) >= float(lasting["Glowcap"]):
					cap.queue_free()
	print("PROBE %s" % JSON.stringify({"seconds": snappedf(time, 0.1), "cast": cast}))
	get_tree().quit()


## "Name:figure,Name:figure" as a dictionary.
func _changes(text: String) -> Dictionary:
	var out := {}
	for part in text.split(",", false):
		out[part.get_slice(":", 0)] = float(part.get_slice(":", 1))
	return out
