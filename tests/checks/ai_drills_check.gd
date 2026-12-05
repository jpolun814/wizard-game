extends Node

## Situation drills for the AI wizards: one small, controlled scene for each thing a person with some sense does, and a measure of whether the AI does it.
## Each drill is run with the fact in the scene (a Barrier up, a stroke overhead) and without it, so a pass means the fact makes the difference, not that
## the AI happened to do it. (Before 2026-11-30 the control switched an idea off inside the brain; the brain has no such switches now.)
## What is read is what the brain scores (`HandOptions.weigh`) and where it would put its feet (`BrainPlaces.choose`). A thing's "share" is its positive
## scores out of all of them.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/ai_drills_check.tscn
##     (a name after `--` runs only that drill, e.g. `-- read_stonefall`; `-- shard=0/4` runs every fourth)

const TRIALS := 16
const STEP := 1.0 / 60.0
const AWAY := 64.0  # pixels its chosen place is from it for the drill to count it as getting out of the way
const THROWN := ["Ignite", "Frostbolt", "Barbs", "Pebble"]
const FIRE := ["Ignite", "Fire Breath", "Firewall", "Flaming Sphere"]

var _lab: Sparring
var _failed := false
var _trial_no := 0
var _floor := 0.0  # the court's floor, noted before any drill moves the partner
var _color := Color.WHITE  # the trail's color: the arena colors a person's own trail by the buttons held, so a drill puts its school's back
var _present := true       # whether this trial has the fact in it


func _ready() -> void:
	Library.use_file("user://ai_drills_check.json")
	Library.clear()
	_lab = load("res://scenes/sparring.tscn").instantiate()
	add_child(_lab)
	for k in 30:
		await get_tree().process_frame
	_lab.set_level(8)
	_lab.hold_partner = true  # (the room would put it back in its place whenever the player is out of the court)
	_floor = _lab._partner.global_position.y
	var only := Array(OS.get_cmdline_user_args())
	var share := 0
	var shares := 1
	for arg: String in only.duplicate():
		if arg.begins_with("shard="):  # (every drill throws dice of its own, so it comes out the same whichever drills are run before it)
			share = arg.trim_prefix("shard=").get_slice("/", 0).to_int()
			shares = arg.get_slice("/", 1).to_int()
			only.erase(arg)
	var number := 0
	for drill: Array in _drills():
		if (only.is_empty() or drill[0] in only) and number % shares == share:
			await _run(drill)
		number += 1
	Library.clear()
	get_tree().quit(1 if _failed else 0)


## [name, what it is, a Callable that plays one trial and returns a number, and the change the fact must make: a share less than without it (a negative
## number) or a number more (a positive one)]. The bars are the ones these drills had before.
func _drills() -> Array:
	return [
		["read_stonefall", "steps out from under a boulder it sees drawn over it", _trial_stonefall, 0.5],
		["beyond_barrier", "turns to what is not thrown at a rival behind a Barrier", _trial_shield, 0.3],
		["barrier_habit", "throws little at a rival it has seen raise a Barrier", _trial_habit, -0.4],
		["kit_pages", "counts a page of a school it lacks above one of a school it has", _trial_kit, 0.5],
		["brace_chant", "says the chant that frees its stamina when the rival is off, not on it", _trial_brace, 0.5],
		["rocket_away", "thinks of lifting itself clear when a rival is on it", _trial_rocket, 0.02],
		["safe_window", "turns to its dear spells for a rival who is dazed and cannot answer", _trial_window, 0.015],
		["burn_bridge", "reaches for fire against a rival on lily pads", _trial_bridge, 0.1],
		["land_shot", "aims where a rival in the air will come down", _trial_landing, 30.0],
		["habit_lean", "aims to the side a rival has always stepped to", _trial_habit_lean, 10.0],
		["wary_stroke", "steps out from under a great stroke drawn over it, of a spell it does not know", _trial_wary, 0.5],
		["falling_stone", "steps aside from a boulder it sees falling on it", _trial_stone, 0.5],
		["ambush_sneak", "goes unseen toward a rival it knows of", _trial_ambush, 0.5],
		["decoy_bait", "gives a rival with heavy blows a shadow to throw them at", _trial_decoy, 0.5],
		["shatter_ice", "turns to blows that break the ice against a rival frozen", _trial_ice, 0.02],
		["bear_touch", "chooses a quick cheap shot at a bear, which one blow undoes", _trial_bear, 0.05],
		["keep_reserve", "keeps its dear spells back when it is running low", _trial_reserve, -0.2],
		["press_recovery", "throws a quick shot at a rival just seen to spend dearly", _trial_recover, 0.02],
		["burn_thicket", "reaches for fire against a rival standing in thorns", _trial_thicket, 0.06],
		["worn_caution", "keeps off close work when it is worn down to a small maximum", _trial_worn, -0.2],
		["range_memory", "casts less of what has been missing", _trial_range, -0.15],
	]


func _run(drill: Array) -> void:
	var with := 0.0
	var without := 0.0
	for k in TRIALS:  # (one trial with the fact, one without, in turn, so whatever drifts over the run falls on both alike)
		_trial_no = k + 1
		_present = true
		with += await (drill[2] as Callable).call()
		_present = false
		without += await (drill[2] as Callable).call()
	with /= TRIALS
	without /= TRIALS
	var need: float = drill[3]
	var ok := (without > 0.0 and with <= without * (1.0 + need)) if need < 0.0 else (with >= without + need)
	print("%s  %s: %.3f a trial with it, %.3f without" % ["PASS" if ok else "FAIL", drill[1], with, without])
	_failed = _failed or not ok


## The partner is put on the court's floor with a fresh mind, and the player a given way off; nothing of the last trial is left.
func _scene(gap := 260.0) -> WizardBrain:
	for group in ["lasting", "walls", "rocks", "fires", "flora", "clouds", "shots", "projectiles", "danger"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node is Pond:
				node.queue_free()
	var partner: Wizard = _lab._partner
	Dice.reset(_trial_no, _lab.state.dice)
	partner.pen.drop()
	partner.max_stamina = Wizard.MAX_STAMINA
	partner.stamina = partner.max_stamina
	partner.global_position = Vector2(ArenaGen.column_x(-24), _floor)
	partner.velocity = Vector2.ZERO
	_lab.player.pen.drop()
	_lab.player.thaw()
	_lab.player.daze_time = 0.0
	_lab.player.set("_shield_time", 0.0)
	_lab.player.max_stamina = Wizard.MAX_STAMINA
	_lab.player.stamina = Wizard.MAX_STAMINA
	_lab.player.global_position = partner.global_position + Vector2(gap, 0.0)
	_lab.player.velocity = Vector2.ZERO
	partner.brain = WizardBrain.new(partner)
	partner.brain.set_level(8)
	partner.brain.dormant = true  # (its own thinking is held; only what it would choose is read)
	partner.brain.rng.seed = _trial_no * 7919 + 13
	return partner.brain


func _wait(seconds: float) -> void:
	for k in int(seconds * 60.0):
		await get_tree().physics_frame
		if _lab.player.pen.active():
			_lab.player.cast_color = _color
		_lab.player.pen.tick(get_physics_process_delta_time())  # (a person's wizard has no brain to draw its stroke for it)


## One look about, as its thinking would take it.
func _look(b: WizardBrain) -> void:
	b.clock += STEP
	b.belief.tick(STEP)
	b.sight.look_about(STEP)
	b.opponent = b.sight.nearest_foe()
	b.picture.refresh()


func _watch(b: WizardBrain, seconds := 1.0) -> void:
	for k in int(seconds * 60.0):
		await _wait(0.017)
		_look(b)


## The player draws a spell where the partner can see it, as a person would, with the trail on the screen.
func _draw(spell_name: String, stroke: PackedVector2Array, seconds := 0.9) -> void:
	var data: Spell = SpellData.SPELLS[spell_name]
	_color = SpellData.SCHOOL_COLORS[data.school]
	var caster: Caster = _lab.caster
	_lab.player.pen.begin(stroke, SpellData.SCHOOL_COLORS[data.school], func(points: PackedVector2Array) -> void: caster.cast_stroke(data.buttons, points), seconds)


## What everything it could do is scored, once it knows what its stamina is worth.
func _weigh(b: WizardBrain) -> Dictionary:
	b.hands.weigh()
	b.stamina_value.update(b.reaction_time() + b.draw_time(""), b.picture.to_be_had())
	b.hands.weigh()
	return b.hands.scores


## The share of its positive scores that is on the things wanted.
func _share(b: WizardBrain, wanted: Array) -> float:
	var scores := _weigh(b)
	var total := 0.0
	var share := 0.0
	for spell_name: String in scores:
		total += maxf(scores[spell_name], 0.0)
		if spell_name in wanted:
			share += maxf(scores[spell_name], 0.0)
	return share / total if total > 0.0 else 0.0


## Whether the best thing it could do is one of the things wanted.
func _best_is(b: WizardBrain, wanted: Array) -> float:
	var scores := _weigh(b)
	var best := ""
	var high := 0.0
	for spell_name: String in scores:
		if scores[spell_name] > high:
			high = scores[spell_name]
			best = spell_name
	return 1.0 if best in wanted else 0.0


## Whether it would put its feet well away from where they are.
func _gets_away(b: WizardBrain) -> bool:
	b.places.choose()
	var choice: Dictionary = b.places.choice
	return choice.has("there") and absf((choice["there"] as Vector2).x - _lab._partner.global_position.x) >= AWAY


func _stroke_overhead(known: bool) -> float:
	var b := _scene(320.0)
	var partner: Wizard = _lab._partner
	var held_all: bool = partner.ledger.everything
	var held_pages: Dictionary = partner.ledger.pages.duplicate()
	if not known:
		partner.ledger.everything = false
		partner.ledger.pages.clear()
		partner.ledger.learn("Frostbolt")  # (it can still fight: only the stroke's school is strange to it)
	await _watch(b, 1.6)  # (the view settles on the player: a view still moving drags a stroke out of shape)
	if _present:
		var shape := GestureTemplates.preview_points("stonefall")
		var box := GestureTemplates.bounds(shape)
		var out := PackedVector2Array()
		for p in shape:
			out.append(partner.global_position + Vector2(0.0, -150.0) + (p - box.get_center()) * 0.9)
		_draw("Stonefall", BrainStrokes.densify(out), 0.9)
	var away := 0.0
	for frame in 60:
		await _wait(0.017)
		_look(b)
		if _gets_away(b):
			away = 1.0
	await _wait(1.5)
	partner.ledger.everything = held_all
	partner.ledger.pages = held_pages
	return away


func _trial_stonefall() -> float:
	return await _stroke_overhead(true)


## The partner holds no page of that school and has seen none cast: it cannot know the spell from its shape, and a person who sees a great shape swept over
## their head steps out all the same.
func _trial_wary() -> float:
	return await _stroke_overhead(false)


func _trial_stone() -> float:
	var b := _scene(400.0)
	var partner: Wizard = _lab._partner
	await _watch(b, 0.5)
	var rock: Boulder = null
	if _present:
		rock = Boulder.new()
		_lab.add_child(rock)
		rock.global_position = partner.center() + Vector2(0.0, -220.0)
		rock.linear_velocity = Vector2(0.0, 380.0)
	var away := 0.0
	for frame in 30:
		await get_tree().physics_frame
		if is_instance_valid(rock):
			rock.global_position = Vector2(partner.center().x, partner.center().y - 180.0)
			rock.linear_velocity = Vector2(0.0, 380.0)
		_look(b)
		if _gets_away(b):
			away = 1.0
	if is_instance_valid(rock):
		rock.queue_free()
	return away


func _trial_ice() -> float:
	var b := _scene()
	if _present:
		_lab.player.freeze(5.0)
	await _watch(b, 0.5)
	var breaking: Array = SpellData.that_strike().filter(func(n: String) -> bool: return Damage.shatters(String(Damage.OF_SCHOOL.get(SpellData.SPELLS[n].school, ""))) and SpellData.SPELLS[n].strikes.get("harm", 0.0) > 0.0)
	var share := _share(b, breaking)
	_lab.player.thaw()
	return share


## The rival is a bear: one point of strength, which any blow that lands turns back.
func _trial_bear() -> float:
	var b := _scene()
	if _present:
		_lab.player.bear.begin()
	await _watch(b, 0.5)
	var share := _share(b, ["Pebble", "Eldritch Blast", "Jolt", "Frostbolt", "Ignite", "Barbs"])
	if _present:
		_lab.player.bear.end()
	return share


func _trial_shield() -> float:
	var b := _scene()
	if _present:
		_lab.player.raise_shield(30.0)
	await _watch(b, 0.5)
	var share := _share(b, SpellData.that_strike().filter(func(n: String) -> bool: return not n in THROWN))
	_lab.player.set("_shield_time", 0.0)
	return share


func _trial_habit() -> float:
	var b := _scene()
	await _watch(b, 0.5)
	if _present:
		var row := b.belief.record(_lab.player)
		row["casts"]["Barrier"] = 2
		row["total"] = 2
	return _share(b, SpellData.that_are_thrown())


## A page of a school it holds none of against one of a school it holds a lot of. Without: the same two schools, with the book the other way about.
func _trial_kit() -> float:
	var b := _scene()
	var partner: Wizard = _lab._partner
	await _watch(b, 0.3)
	var saved: Ledger = partner.ledger
	var book := Ledger.new()
	for page: String in (["Ignite", "Fire Breath", "Firewall"] if _present else ["Frostbolt", "Icicles", "Ice Prison"]):
		book.learn(page)
	partner.ledger = book
	var chose := 1.0 if b.goals.school_value("Water") > b.goals.school_value("Fire") + 0.2 else 0.0
	partner.ledger = saved
	return chose


## Its stamina is low and the rival has been shooting at it. With: the rival is well off. Without: the rival is on it.
func _trial_brace() -> float:
	var b := _scene(420.0 if _present else 70.0)
	var partner: Wizard = _lab._partner
	await _watch(b, 1.0)
	partner.stamina = 20.0
	partner.infinite_time = 0.0
	b.belief.record(_lab.player)["at_me"] += 1
	b.belief.record(_lab.player)["blows"] += 1
	return _best_is(b, ["boundless"])


func _trial_rocket() -> float:
	var b := _scene(60.0 if _present else 400.0)
	await _watch(b, 0.5)
	return _share(b, SpellData.that_lift_caster())


func _dear() -> Array:
	var dear: Array = []
	for spell: Spell in SpellData.SPELLS.values():
		if spell.cost >= 50.0 and not spell.pays_max():
			dear.append(spell.spell_name)
	return dear


func _trial_window() -> float:
	var b := _scene()
	if _present:
		_lab.player.daze_time = 5.0
	await _watch(b, 0.5)
	var share := _share(b, _dear())
	_lab.player.daze_time = 0.0
	return share


func _trial_bridge() -> float:
	var b := _scene()
	var pads: LilyPads = null
	if _present:
		pads = LilyPads.new()
		pads.on_dry_ground = true  # (the lab has no pond)
		pads.line = BrainStrokes.line(_lab.player.global_position + Vector2(-90.0, -4.0), _lab.player.global_position + Vector2(90.0, -4.0))
		_lab.add_child(pads)
	await _watch(b, 0.6)
	var share := _share(b, FIRE)
	if pads != null:
		pads.queue_free()
		await _wait(0.1)
	return share


func _trial_thicket() -> float:
	var b := _scene()
	var thorns: Bramble = null
	if _present:
		thorns = Bramble.new()
		thorns.line = BrainStrokes.line(_lab.player.global_position + Vector2(-90.0, -4.0), _lab.player.global_position + Vector2(90.0, -4.0))
		_lab.add_child(thorns)
	await _watch(b, 0.6)
	var share := _share(b, FIRE)
	if thorns != null:
		thorns.queue_free()
		await _wait(0.1)
	return share


## How far below where the rival is now it aims. With: the rival is falling from a height. Without: it stands.
func _trial_landing() -> float:
	var b := _scene()
	if _present:
		_lab.player.global_position.y -= 300.0
	await _wait(0.12)
	_look(b)
	if b.opponent == null:
		return 0.0
	return b.predict(0.6).y - b.sight.seen_center(b.opponent).y


func _trial_habit_lean() -> float:
	var b := _scene()
	await _watch(b, 0.3)
	if b.opponent == null:
		return 0.0
	var seen := {}  # eighteen shots, every one stepped from the same way
	for k in 18:
		seen[k] = 1.0
	b.belief.record(_lab.player)["dodged"] = seen if _present else {}
	return b.predict(0.5).x - b.sight.seen_center(b.opponent).x


func _trial_ambush() -> float:
	var b := _scene(600.0 if _present else 70.0)
	await _watch(b, 1.0)
	return _best_is(b, ["Sneak"])


## With: it has seen the rival cast a boulder. Without: it has seen nothing of theirs.
func _trial_decoy() -> float:
	var b := _scene(200.0)
	await _watch(b, 0.5)
	if _present:
		var row := b.belief.record(_lab.player)
		row["casts"]["Stonefall"] = 1
		row["total"] = 1
		row["at_me"] += 1
		row["blows"] += 1
	return _best_is(b, ["Decoy"])


func _trial_reserve() -> float:
	var b := _scene()
	await _watch(b, 0.5)
	if _present:
		_lab._partner.stamina = 60.0
	return _share(b, _dear())


## With: the rival is believed nearly out of stamina, as after a dear spell seen.
func _trial_recover() -> float:
	var b := _scene()
	await _watch(b, 0.5)
	if _present:
		var row := b.belief.record(_lab.player)
		row["stamina"] = 10.0
		row["since_spent"] = 0.0
		row["cast_at"] = b.clock
	return _share(b, SpellData.that_are_thrown())


func _trial_range() -> float:
	var b := _scene()
	await _watch(b, 0.5)
	if _present:
		b.belief.record(_lab.player)["expected"] = 4.0  # (four hits' worth of casts, none landed)
	return _share(b, SpellData.that_are_thrown())


func _trial_worn() -> float:
	var b := _scene(90.0)
	await _watch(b, 0.5)
	if _present:
		_lab._partner.max_stamina = Wizard.MAX_STAMINA * 0.3
		_lab._partner.stamina = _lab._partner.max_stamina
	var share := _share(b, ["Scythe", "Fire Breath", "Spore Puff", "Thunderclap", "Insect Plague", "Flytrap"])
	_lab._partner.max_stamina = Wizard.MAX_STAMINA
	return share
