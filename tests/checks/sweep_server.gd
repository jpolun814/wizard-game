extends Node
## The server's half of sweep_check (a check runs it in the server: Net._add_probe). Once the person
## has walked for a moment in a world, it does the things WIZARD_SCENARIO names (a list, one after
## another, PERIOD ticks apart) to their wizard, as a rival's cast would (the cast goes to the
## person's machine as any cast does), so the check can see whether the machine of the person walks
## as the server's copy does.

const WAIT_TICKS := 90  # the person has walked this many ticks before the first happens
const PERIOD := 600  # ticks from one to the next: every effect is over by then (sweep_check has the same)
# Fight or Flight makes the person fight or flee as the dice go: with luck 1 they flee
const LUCK := {"flight": 1}

var _from := -1
var _next := 0
var _full := 0.0
var _put: Array[Node] = []  # creatures this put in the world, taken away with what a cast made
## The casts made at the caster's mouth: its copy must be seen beside the person on both machines.
const BESIDE := ["frostbridge", "icemelt", "spore", "push", "waterjet", "tide", "tornado", "scythe", "oak", "sphere", "quake", "icespear", "prison", "whip", "oil", "sinkhole", "updraft", "spring", "vacuum", "stonefall", "insects"]
## The scenarios of the person's own spells, which the person casts.
const OWN := ["rocketjump", "shadowstep", "featherfall", "wildshape", "tidesurf", "adrenaline", "obsidian", "sneak"]
## How far to the left of the person the caster stands, where it is not the usual 50 px: a cloud of
## spores hangs in the air 110 to 230 px from the mouth, so that is where the person must be.
const APART := {"spore": 150.0}
const NEAR := 30  # ticks before a cone that its caster comes to stand beside the person
var _at_home := Vector2.ZERO
var _count_at := -1  # the tick at which the ice still there is counted (icemelt)
var _burn_at := -1  # the tick at which a fire is cast on the ice made first (icemelt)
var _rival: Wizard = null  # the one that casts: it stays 50 px to the left of the person, on both machines (a cone or a clap is made at the caster)


func _physics_process(_delta: float) -> void:
	var scenarios := OS.get_environment("WIZARD_SCENARIO").split(",")
	var person: Wizard = null
	for w: Node in get_tree().get_nodes_in_group("wizards"):
		if w is Wizard and w.peer > 1 and not w.dead and w.get_parent().is_in_group(&"world"):
			person = w
	if person == null:
		return
	if _from < 0:
		_from = person.input_tick
		_full = person.max_stamina
		# (the rivals do not think: a rival's own blow would be a shove the server alone knows of, which
		# is the same arrival correction in every scenario and says nothing about the one being looked at)
		for other: Node in get_tree().get_nodes_in_group("wizards"):
			if other is Wizard and other != person:
				other.brain = null
				if _rival == null and not other.dead:
					_rival = other
					_at_home = other.global_position
	# (each one hurts: they are kept whole, so that what is looked at is the walk and not a fall)
	person.max_stamina = _full
	person.stamina = _full
	if _count_at >= 0 and person.input_tick >= _count_at:
		_count_at = -1
		print("SWEEP server: ice left after the fire: ", get_tree().get_nodes_in_group("slippery").size())
	if _burn_at >= 0 and person.input_tick >= _burn_at:
		_burn_at = -1
		_count_at = person.input_tick + 120
		print("SWEEP server: ice before the fire: ", get_tree().get_nodes_in_group("slippery").size())
		var where := person.center()
		var line := PackedVector2Array([where + Vector2(-60, 40), where + Vector2(0, 40),
			where + Vector2(60, 40)])
		var spread := {"rect": Rect2(where + Vector2(-60, -40), Vector2(120, 80)), "start": where,
			"extent": Vector2(120, 80), "accuracy": 1.0, "line": line, "length": 120.0,
			"gem": WizardShow.launch_tip(_rival)}
		print("SWEEP server: Firewall on the ice at tick ", person.input_tick)
		(person.get_parent() as Arena).casting.casts_to_persons(
			"Firewall", "shape", where, 0.0, spread, _rival, 0)
	if _next >= scenarios.size():
		return
	var due := WAIT_TICKS + _next * PERIOD - (person.input_tick - _from)  # ticks to go
	if scenarios[_next] in BESIDE and due <= NEAR:
		# (a cone is made at the caster, which each machine finds for itself: both must have seen
		# the rival there before it is cast)
		_rival.global_position = person.global_position + Vector2(-float(APART.get(scenarios[_next], 50.0)), 0.0)
	if due > 0:
		return
	if scenarios[_next] in OWN or _next % 2 == 0:
		_fire(person, scenarios[_next])  # (a person's own spell is cast as their record runs)
	else:
		# (a rival's cast made in its own step after the person's record of the tick was taken: the
		# other scenarios are cast before it is taken, from here: both orders must meet the server)
		call_deferred("_fire", person, scenarios[_next])
	_next += 1


## The casts that are only a spell and its targeting (and, for Liana, the line its vine is drawn on), as sweep_server casts them.
## Static, so the fed tests on a person's machine cast exactly what the server casts. Returns [] for the rest, which _fire does itself.
## Whether the rival stays where it cast (headwind's wind blows from there); every other caster goes back to its home after the cast.
static func stays(scenario: String) -> bool:
	return scenario == "headwind"


static func cast_of(scenario: String, at: Vector2, info: Dictionary) -> Array:
	var spell := ""
	var targeting := "positional"
	match scenario:
		"bleed":
			spell = "Hemorrhage"
		"clap":
			spell = "Thunderclap"
		"flight":
			spell = "Fight or Flight"
		"bramble":
			spell = "Bramble"
			targeting = "shape"
		"geyser":
			spell = "Geyser"
			targeting = "shape"
		"headwind":
			spell = "Headwind"
		"liana":
			spell = "Liana"
			targeting = "shape"
			info["line"] = PackedVector2Array([at + Vector2(0, 20), at + Vector2(0, -60), at + Vector2(0, -140)])
		"blizzard":
			spell = "Blizzard"
			targeting = "shape"
		"flytrap":
			spell = "Flytrap"
		"gust":
			spell = "Gust"
			targeting = "directional"
		"blackhole":
			spell = "Black Hole"
			targeting = "positional"
		"supernova":
			spell = "Supernova"
			targeting = "positional"
		"spore":
			spell = "Spore Puff"
			targeting = "cone"
		"push":
			spell = "Push"
			targeting = "angled"
		"waterjet":
			spell = "Water Jet"
			targeting = "cone"
		"tide":
			spell = "Tide Surf"
			targeting = "directional"
		"tornado":
			spell = "Tornado"
			targeting = "shape"
		"scythe":
			spell = "Scythe"
			targeting = "positional"
		"oak":
			spell = "Great Oak"
			targeting = "shape"
		"sphere":
			spell = "Flaming Sphere"
			targeting = "directional"
		"quake":
			spell = "Earthquake"
			targeting = "positional"
		"icespear":
			spell = "Frostbolt"
			targeting = "directional"
		"prison":
			spell = "Ice Prison"
			targeting = "shape"
		"whip":
			spell = "Thorn Whip"
			targeting = "pointed"
		"oil":
			spell = "Oil Slick"
			targeting = "shape"
		"sinkhole":
			spell = "Sinkhole"
			targeting = "shape"
		"spring":
			spell = "Healing Spring"
			targeting = "positional"
		"updraft":
			spell = "Updraft"
			targeting = "positional"
		"vacuum":
			spell = "Vacuum"
			targeting = "positional"
		"stonefall":
			spell = "Stonefall"
			targeting = "positional"
		"insects":
			spell = "Insect Plague"
			targeting = "positional"
		"frostbridge":
			spell = "Frost Bridge"
			targeting = "shape"
		"mud":
			spell = "Mudslide"
			targeting = "shape"
		_:
			return []
	return [spell, targeting]


func _fire(person: Wizard, scenario: String) -> void:
	# what the last one made is taken away first: a tree that falls ten seconds on would strike
	# in this one's time, and what is looked at here is what this one does
	for creature: Node in _put:
		if is_instance_valid(creature):
			creature.queue_free()
	_put.clear()
	for kind: Variant in _rival.made.keys() + person.made.keys():
		for node: Variant in _rival.made.get(kind, []) + person.made.get(kind, []):
			if is_instance_valid(node) and not (node as Node).is_queued_for_deletion():
				(node as Node).queue_free()
	var arena := person.get_parent() as Arena
	var rival := _rival
	rival.global_position = person.global_position + Vector2(-float(APART.get(scenario, 50.0)), 0.0)  # (Thunderclap is centered on its caster)
	var at := person.center()
	var line := PackedVector2Array([at + Vector2(-60, 40), at + Vector2(0, 40), at + Vector2(60, 40)])
	var info := {"rect": Rect2(at + Vector2(-60, -40), Vector2(120, 80)), "start": at, "extent": Vector2(120, 80),
		"accuracy": 1.0, "line": line, "length": 120.0}
	var by: Wizard = rival  # (whoever casts: the person's own spells are cast by them)
	var pair := cast_of(scenario, at, info)
	var spell: String = pair[0] if not pair.is_empty() else ""
	var targeting: String = pair[1] if not pair.is_empty() else "positional"
	if pair.is_empty():
		match scenario:
			"stomp":
				# a giant's blow, as the server alone lands it (the creature is gone at once: what is
				# looked at is what the person's machine does with the word of it)
				var giant := ArenaSpawns.add_mob(arena, "giant", person.global_position + Vector2(-90.0, 0.0))
				giant.facing = 1
				giant.player = person
				giant.stomp.land()
				giant.queue_free()
				print("SWEEP server: Stomp on ", person.name, " at tick ", person.input_tick)
				return
			"rocketjump":
				spell = "Rocket Jump"
				targeting = "positional"
				by = person
			"shadowstep":
				spell = "Shadow Step"
				targeting = "directional"
				by = person
			"featherfall":
				spell = "Featherfall"
				targeting = "positional"
				by = person
			"wildshape":
				spell = "Wild Shape"
				targeting = "positional"
				by = person
			"tidesurf":
				spell = "Tide Surf"
				targeting = "directional"
				by = person
			"adrenaline":
				spell = "Adrenaline"
				targeting = "positional"
				by = person
			"obsidian":
				spell = "Obsidian Armor"
				targeting = "positional"
				by = person
			"sneak":
				spell = "Sneak"
				targeting = "positional"
				by = person
			"icemelt":
				spell = "Frost Bridge"
				targeting = "shape"
				_burn_at = person.input_tick + 45  # (the fire comes to the ice a moment later)
			"stonewall":
				spell = "Stone Wall"
				targeting = "raised"
				info["rect"] = Rect2(at + Vector2(40, -80), Vector2(40, 120))
				info["start"] = at + Vector2(60, 0)
			"stair":
				# the person is put on the free end of the nearest swinging stair, which carries them
				var nearest: SwingStair = null
				for node: Node in arena.get_children():
					if node is SwingStair and (nearest == null or node.global_position.distance_to(
							person.global_position) < nearest.global_position.distance_to(person.global_position)):
						nearest = node
				if nearest == null:
					print("SWEEP no swinging stair in this world")
					return
				person.global_position = nearest.ends[0] + Vector2(0.0, -24.0)
				person.velocity = Vector2.ZERO
				print("SWEEP server: Stair on ", person.name, " at tick ", person.input_tick)
				return
			"mob":
				# a creature's blow, as the server alone lands it (its knock reaches the person's machine
				# as a word from the server); it goes on, and is taken away with the rest before the next
				var skeleton := ArenaSpawns.add_mob(arena, "basic", person.global_position + Vector2(-60.0, 0.0))
				skeleton.player = person
				_put.append(skeleton)
				print("SWEEP server: Mob on ", person.name, " at tick ", person.input_tick)
				return
			"alight":
				person.burning_time = 3.5
				return  # (alight, as a walk through a fire leaves them)
			"calm":
				return  # (nothing is done: how much the walk is corrected by itself, turning back each second)
			_:
				print("SWEEP unknown scenario ", scenario)
				return
	info["gem"] = WizardShow.launch_tip(by)  # (as Casting.cast says it, for every machine to start there)
	print("SWEEP server: ", spell, " on ", person.name, " at tick ", person.input_tick)
	arena.casting.casts_to_persons(spell, targeting, at, 0.0, info, by, int(LUCK.get(scenario, 0)))
	if stays(scenario):
		return  # (the wind blows from where the rival stands: it stays)
	rival.global_position = _at_home  # (and no further: left beside the person it fights them)

