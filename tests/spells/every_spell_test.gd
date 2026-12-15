extends GdUnitTestSuite
## Layer: spells. Every spell is cast ONCE, in a waiting room of its own (a real caster in a real scene, opened as the game opens one: SuiteRoom,
## under a MatchHost), and watched for the longest window any of its checks needs. Then six tests each read what was seen and judge ONE rule over
## every spell:
##  1. Every spell's own picture casts that spell: its picture, drawn with its school's buttons, is read as THAT spell (`Casting.cast_made` names it).
##  2. Every cast is paid for: stamina, or maximum stamina for Blood, went down (a spell with a `heal` line gives back at once, so it is left out).
##  3. Every cast asks for a sound (the game's own record of the sounds it asks for: it cannot say how they sound).
##  4. Every spell does something: within its effects window something new shows in the world, or the caster pays, or the caster's states change.
##  5. Every state a spell's data says it applies shows on the rival standing in front, or on the caster. Fight or Flight: either of its two.
##  6. Every spell cleans up after its time: once its time + 5 s is up, nothing it made is left in "shots", "clouds" or "fires" unless it is in
##     "lasting". A spell longer than 40 s is not judged here (it is said). A rival's own body flames are not counted for a spell whose old
##     cleanup file had no rival (see _watch: the reason is written there).
## Rules, not numbers: nothing pins a cost, a damage figure or a duration. A failing line names the spell.
## This file replaces spell_cast_test.gd, the seven spell_effects_<school>_test.gd and the eight spell_cleanup_* files: the same checks, each spell
## cast once, not three times (docs/handoff/32_faster_tests.md, step 4).
##
## Which spells: all of them, unless the runner names schools in SUITE_SCHOOLS (comma-separated), to split this file into jobs (tools/test.py).

const SETTLE_FRAMES := 90
const SETTLE_BEFORE_MOVE := 10  # frames after the cast before the rival is moved onto what the spell made
const AFTER_CAST_FRAMES := 20  # (spell_cast_test.gd: the cast is left to work this long at the least; the watch below is always longer)
const WATCH_FRAMES := 90       # (spell_effects: the shortest watch for "it does something")
const MAX_EFFECTS := 600       # (spell_effects: the longest watch for a spell that applies a state)
const MAX_FRAMES := 2400       # 40 seconds of game time: the longest spell (Decoy, 24 seconds) plus its 5 (spell_cleanup_long_test.gd)
const GROUPS := ["shots", "clouds", "fires"]
const NEEDS_A_RIVAL := ["Faint", "Leech"]  # someone near the stroke, in sight, in front
# Flaming Sphere climbs walls and turns back until it has rolled its full reach (4300 px, about 25 s on flat ground).
# Its cleanup window is shorter, so it is counted as lasting here (owner, 2026-12-14). Its cleanup is not checked by this test.
const LASTING_BY_DESIGN := ["Flaming Sphere"]
const NEEDS_A_CEILING := ["Icicles"]       # rock overhead: the waiting room has a slab for it (Lab.CEILING)

var seen := {}  # spell name -> what _watch saw (filled once, in before(); every test reads it)


func before() -> void:
	for spell_name in _spells_to_try():
		print("PROGRESS casting %s" % spell_name)  # (the runner kills a job whose log is silent for five minutes: a long loop must say where it is)
		seen[spell_name] = await _watch(spell_name)


func _spells_to_try() -> Array[String]:
	var named := OS.get_environment("SUITE_SCHOOLS")
	var schools := named.split(",") if named != "" else PackedStringArray()
	var names: Array[String] = []
	for spell_name: String in SpellData.spells:
		if schools.is_empty() or schools.has((SpellData.spells[spell_name] as Spell).school):
			names.append(spell_name)
	names.sort()
	return names


## How long a spell's effect goes on, from its data: span, lasts, the longest of its parts (after + for), its strike's timing, and the clock of
## a state it applies (burning, wet, frozen).
func _seconds_of(spell: Spell) -> float:
	var longest := maxf(spell.span, spell.lasts)
	for part in spell.parts:
		longest = maxf(longest, float(part.get("after", 0.0)) + float(part.get("for", 0.0)))
	longest = maxf(longest, float(spell.strikes.get("after", 0.0)) + float(spell.strikes.get("for", 0.0)))
	if spell.applies.has("burning"):
		longest = maxf(longest, Substances.BURN_SECONDS)
	if spell.applies.has("wet"):
		longest = maxf(longest, Substances.WET_SECONDS)
	if spell.applies.has("frozen"):
		longest = maxf(longest, Blizzard.CHILL_TO_FREEZE)  # the cold takes hold after this long in the snow
	return longest


## Every node under a node, the node itself included.
func _all_under(node: Node, out: Array) -> Array:
	out.append(node)
	for child in node.get_children():
		_all_under(child, out)
	return out


## The nearest thing the spell made (new since `ids_before`) that is in one of the groups a spell's reach is kept in. Null when there is none.
func _made_by(spell: Spell, ids_before: Dictionary, near: Vector2) -> Node2D:
	# The group a spell's element keeps its nodes in comes first (its data says what it is made of); "danger" is what every spell joins.
	var groups_of := {"oil": "oil_slicks", "cloud": "clouds", "wind": "winds", "fire": "fires", "shot": "shots", "water": "waters",
		"flare": "flares", "light": "lasting", "plant": "lasting", "rock": "lasting", "ice": "lasting", "lightning": "shots"}
	var wanted: Array[String] = ["danger"]
	for element in spell.made_of:
		if groups_of.has(element):
			wanted.push_front(groups_of[element])
	var best: Node2D = null
	var best_distance := 300.0
	for group in wanted:
		for node in get_tree().get_nodes_in_group(group):
			if ids_before.has(node.get_instance_id()) or not (node is Node2D) or not node.is_inside_tree() or node is Wizard:
				continue
			var distance := (node as Node2D).global_position.distance_to(near)
			if distance < best_distance:
				best = node
				best_distance = distance
		if best != null:
			return best
	return best


## The side of the caster (-110 or 110 px) with no fire within 260 px of the place a spell is cast to: the lab has its own flames, and a slick
## or a spell laid in one of them lights at once, which is the world's law and not the spell's.
func _clear_side(wizard: Wizard) -> float:
	for side in [-110.0, 110.0]:
		var spot := wizard.center() + Vector2(side, 0.0)
		var clear := true
		for fire in get_tree().get_nodes_in_group("fires"):
			if fire is Node2D and (fire as Node2D).global_position.distance_to(spot) < 260.0:  # (an oil slick can be 300 px wide)
				clear = false
		if clear:
			return side
	return -110.0


## Where a spell reaches, for the rival to stand in: the first thing it made, then the nearest point the made thing says is in its reach
## (`danger_at`, which every spell implements), or the points an oil slick covers (`lies_at`), or else the thing's own place. Vector2.INF when
## the spell made nothing near.
func _reach_of(spell: Spell, ids_before: Dictionary, near: Vector2) -> Vector2:
	var made := _made_by(spell, ids_before, near)
	if made == null:
		return Vector2.INF
	if made.has_method("danger_at"):
		# The reach is searched around the place the spell was cast to, not around the thing made: a reach can lie away from its origin.
		var best := Vector2.INF
		for dy in range(-25, 26):
			for dx in range(-25, 26):
				var point := near + Vector2(dx, dy) * 8.0
				if made.danger_at(point) and (best == Vector2.INF or point.distance_to(near) < best.distance_to(near)):
					best = point
		if best != Vector2.INF:
			return best
	if made.has_method("lies_at"):
		return made.lies_at()[2]
	return made.global_position


func _in_a_group(node: Node) -> bool:
	for group in GROUPS:
		if node.is_in_group(group):
			return true
	return false


## Casts one spell in a room of its own and watches it. Returns what was seen:
## {"cast": names Casting said were cast, "misfires": n, "paid": bool, "sounds": n, "made": bool, "states": the states seen on the rival or the
## caster (a set, by name), "cleanup_ran": bool, "left": names of what is still standing after its time, "lasting": bool}.
func _watch(spell_name: String) -> Dictionary:
	var spell: Spell = SpellData.spells[spell_name]
	# The cleanup window: its data's time plus five seconds, never shorter than the minimum watch and never longer than MAX_FRAMES.
	var cleanup_seconds := _seconds_of(spell) + 5.0
	var cleanup_ran := cleanup_seconds * 60.0 <= MAX_FRAMES
	var frames := clampi(ceili(cleanup_seconds * 60.0), WATCH_FRAMES, MAX_FRAMES)
	# The effects window (spell_effects): a spell that applies a state is watched as long as its data says plus three seconds, at most MAX_EFFECTS.
	var effects_window := WATCH_FRAMES
	if spell.applies.size() > 0:
		effects_window = clampi(ceili((_seconds_of(spell) + 3.0) * 60.0), WATCH_FRAMES, MAX_EFFECTS)
	# A flat room for every spell (the sparring room: no pond, lava or fires to light or wet anything). Icicles hang from
	# rock, so it keeps the waiting room, the one room with an overhead slab.
	var scene := "res://scenes/lab.tscn" if NEEDS_A_CEILING.has(spell_name) else "res://scenes/sparring.tscn"
	var host := await SuiteRoom.open(self, scene)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	# The sparring room's own AI wizards stand still too (their brains sleep, and the partner is held asleep): one that casts during
	# another spell's turn would have its flames counted as this spell's (see the cleanup check). The test's rival is stopped below.
	for other: Node in get_tree().get_nodes_in_group(&"wizards"):
		if other is Wizard and other != wizard and (other as Wizard).brain != null:
			(other as Wizard).brain.dormant = true
	if arena is Sparring:
		(arena as Sparring).hold_partner = true
	ArenaDebug.learn_every_page(arena)
	wizard.infinite_time = 0.0  # (the waiting room grants unlimited stamina: a cost can only be seen with that taken away)
	wizard.stamina = wizard.max_stamina
	# An oil slick is cast on the side of the caster with no fire near it: in front of the lab's lava it lights at once (oil meets fire), and
	# that is the world's law, not the spell's. Every other spell is cast at a rival in front. A spell that applies a state, or needs someone in
	# sight, gets a rival, held still on the spot the test puts it (on what the spell makes, below).
	var side := _clear_side(wizard) if spell.made_of.has("oil") else 110.0
	var in_front := wizard.center() + Vector2(side, 0.0)
	var rival: Wizard = null
	if NEEDS_A_RIVAL.has(spell_name) or spell.applies.size() > 0:
		rival = ArenaSpawns.add_wizard(arena, wizard.look, in_front if spell.made_of.has("oil") else wizard.global_position + Vector2(110.0, 0.0))
		rival.brain = null  # (it stands still where the test puts it: an AI rival would walk off what it is moved onto)
		await SuiteRoom.frames(self, 2)
		if not spell.made_of.has("oil"):
			in_front = rival.center()
	if NEEDS_A_CEILING.has(spell_name):
		var span: Vector2i = Lab.CEILING + Vector2i(Lab.SHIFT, Lab.SHIFT)  # (a person on their own: the room is moved right)
		in_front.x = ArenaGen.column_x((span.x + span.y) / 2)

	# Before the cast: what the cleanup check must not count (what was there already), and the states and stamina to compare against.
	var before_cast := {}
	for group in GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			before_cast[node.get_instance_id()] = true
	var nodes_before := arena.get_child_count()
	var stamina_before := wizard.stamina
	var max_before := wizard.max_stamina
	var caster_states_before: Array = wizard.bubbles.states().keys()
	var before_states := {}
	for who in [wizard, rival]:  # (untyped: a freed rival in a typed loop stops the game)
		if who != null and is_instance_valid(who):
			before_states[who] = who.bubbles.states().keys()

	# The cast, as spell_cast_test.gd makes it: the spell's own picture, in front, through the caster the game itself uses.
	var result := {"cast": [], "misfires": 0}
	var cast_names: Array = result["cast"]
	# Only what THIS wizard casts counts: a rival standing by casts spells of its own.
	arena.casting.cast_made.connect(func(cast_name: String, _o: Vector2, _a: float, by: Wizard) -> void:
		if by == wizard:
			cast_names.append(cast_name))
	var caster := WizardHand.ensure_caster(wizard)
	caster.misfired.connect(func() -> void: result["misfires"] += 1)
	var picture := GestureTemplates.preview_points(spell.gesture)
	var stroke := BrainStrokes.offset(picture, in_front, 1.0)
	Sfx.heard.clear()
	Sfx.recording = true  # (the game's own record of which sounds were asked for: it cannot say how they sound)
	caster.cast_stroke(SpellData.SCHOOL_BUTTONS[spell.school], stroke)
	Sfx.recording = false
	result["paid"] = wizard.stamina < stamina_before or wizard.max_stamina < max_before  # (a Blood spell is paid for in maximum stamina)
	result["sounds"] = Sfx.heard.size()

	# What the cast made, as the effects check finds it: the nodes new since the cast, near the place it was cast to.
	var ids_after_cast := {}
	for node in _all_under(get_tree().root, []):
		ids_after_cast[node.get_instance_id()] = true
	var moved := false
	var made := false
	var seen_states := {}
	var made_nodes := {}  # the nodes this spell made, by instance id, kept from the cast on (a node made later still counts)
	# The rival in front (kept for the states check) can burn or be thrown, and a body that burns keeps its own flames wherever it lies
	# (scripts/wizard/body_flames.gd). Those flames are the rival's, not the spell's. The old cleanup files had no rival for a spell like
	# this one, so they could never count them: they are not counted here either. Faint and Leech had a rival in their old cleanup file,
	# so for them everything under the rival still counts.
	var rival_flames_count := NEEDS_A_RIVAL.has(spell_name)
	for frame in frames:
		await SuiteRoom.frames(self, 1)
		if not is_instance_valid(arena) or not is_instance_valid(wizard):
			break  # (a spell that ends the room, or the caster: what it showed so far is what there is)
		# An area spell (a wall, a slick, a cloud, a pull) reaches only where it lies, so a rival standing off it is never in it. After it has
		# settled, the rival is put onto the first thing the spell made, to stand in its reach.
		if not moved and rival != null and is_instance_valid(rival) and frame == SETTLE_BEFORE_MOVE and spell.applies.size() > 0:
			var reach := _reach_of(spell, ids_after_cast, in_front)
			if reach != Vector2.INF:
				rival.global_position = reach + Vector2(0.0, -2.0)  # (feet just above the reach)
				moved = true
		if frame < effects_window:
			if arena.get_child_count() > nodes_before:
				made = true
			for who in [wizard, rival]:  # (untyped: a freed rival in a typed loop stops the game)
				if who != null and is_instance_valid(who):
					for state in who.bubbles.states().keys():
						if not (before_states.get(who, []) as Array).has(state):
							seen_states[state] = true  # (a state the spell did not put on: one it already had before the cast does not count)
		if frame == effects_window - 1 and is_instance_valid(wizard):
			# The caster's own checks, on the frame the effects window ends (by then its stamina may have grown back).
			if wizard.stamina < stamina_before or wizard.max_stamina < max_before:
				made = true  # the caster paid for it
			for state in wizard.bubbles.states().keys():
				if not caster_states_before.has(state):
					made = true  # the caster is in a new state
		for group in GROUPS:
			for node in get_tree().get_nodes_in_group(group):
				if before_cast.has(node.get_instance_id()):
					continue
				if not rival_flames_count and rival != null and is_instance_valid(rival) and rival.is_ancestor_of(node):
					continue
				made_nodes[node.get_instance_id()] = node

	var left: Array = []
	var lasting := false
	for node in made_nodes.values():
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not node.is_inside_tree() or not _in_a_group(node):
			continue
		if node.is_in_group("lasting") or LASTING_BY_DESIGN.has(spell_name):
			lasting = true
		left.append(node.get_class() + (" " + node.name if node.name != "" else ""))
	if is_instance_valid(host):
		host.queue_free()  # (a room of its own for each spell: nothing one casts reaches the next)
	await SuiteRoom.frames(self, 1)
	return {"cast": cast_names, "misfires": result["misfires"], "paid": result["paid"], "sounds": result["sounds"], "made": made,
		"states": seen_states, "cleanup_ran": cleanup_ran, "left": left, "lasting": lasting}


func test_every_spells_own_picture_casts_that_spell() -> void:
	assert_int(seen.size()).override_failure_message("no spell was cast: the setup is empty").is_greater(0)
	# gdUnit4 stops a test at its first failed assertion, so a loop COLLECTS what is wrong with every spell and asserts once at the end.
	var problems := PackedStringArray()
	for spell_name in seen:
		var result: Dictionary = seen[spell_name]
		if not (result["cast"] as Array).has(spell_name):
			problems.append("%s: its own picture was cast as %s (misfires: %d)" % [spell_name, result["cast"], result["misfires"]])
	assert_array(problems) \
		.override_failure_message("%d of %d spells were not cast by their own picture:\n  %s" % [problems.size(), seen.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_every_spell_cast_is_paid_for() -> void:
	assert_int(seen.size()).override_failure_message("no spell was cast: the setup is empty").is_greater(0)
	var problems := PackedStringArray()
	for spell_name in seen:
		var result: Dictionary = seen[spell_name]
		if not (result["cast"] as Array).has(spell_name):
			continue  # (what follows is only meant of a spell that was cast)
		# (a healing spell, one with a `heal` line, gives back at once what it costs: its price cannot be seen as a drop, so it is left out)
		if not result["paid"] and (SpellData.spells[spell_name] as Spell).heal == "":
			problems.append("%s: it was cast but cost nothing (stamina and maximum stamina are unchanged)" % spell_name)
	assert_array(problems) \
		.override_failure_message("%d spells were cast and cost nothing:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_every_spell_cast_asks_for_a_sound() -> void:
	assert_int(seen.size()).override_failure_message("no spell was cast: the setup is empty").is_greater(0)
	var problems := PackedStringArray()
	for spell_name in seen:
		var result: Dictionary = seen[spell_name]
		if not (result["cast"] as Array).has(spell_name):
			continue
		if result["sounds"] == 0:
			problems.append("%s: it was cast and asked for no sound" % spell_name)
	assert_array(problems) \
		.override_failure_message("%d spells were cast and asked for no sound:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_every_spell_does_something() -> void:
	assert_int(seen.size()).override_failure_message("no spell was cast: the setup is empty").is_greater(0)
	var problems := PackedStringArray()
	for spell_name in seen:
		var result: Dictionary = seen[spell_name]
		if not result["made"]:
			problems.append("%s: cast, and nothing new showed in the world, nothing was paid and the caster's states did not change" % spell_name)
	assert_array(problems) \
		.override_failure_message("%d spells did nothing:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_every_spell_puts_on_the_states_its_data_says() -> void:
	assert_int(seen.size()).override_failure_message("no spell was cast: the setup is empty").is_greater(0)
	var problems := PackedStringArray()
	for spell_name in seen:
		var spell: Spell = SpellData.spells[spell_name]
		var result: Dictionary = seen[spell_name]
		# Fight or Flight is decided by the cast's dice (its header): half the time they fight (confused), half they flee (fleeing). Its data
		# lists both, and one run can show only one of them, so either passes for it.
		var chance: bool = spell_name == "Fight or Flight"
		for state in spell.applies:
			if chance and (result["states"] as Dictionary).has("fleeing") or chance and (result["states"] as Dictionary).has("confused"):
				break
			if not (result["states"] as Dictionary).has(state):
				problems.append("%s: its data says it applies '%s', and no one it stood in front of showed it (or the caster)" % [spell_name, state])
	assert_array(problems) \
		.override_failure_message("%d problems with the spells' states:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_every_spell_cleans_up_after_its_time() -> void:
	assert_int(seen.size()).override_failure_message("no spell was cast: the setup is empty").is_greater(0)
	var problems := PackedStringArray()
	var skipped := PackedStringArray()
	for spell_name in seen:
		var result: Dictionary = seen[spell_name]
		if not result["cleanup_ran"]:
			skipped.append(spell_name)
			continue
		if (result["left"] as Array).size() > 0 and not result["lasting"]:
			problems.append("%s: still in the world after its time, not in \"lasting\": %s" % [spell_name, ", ".join(result["left"])])
	print("SKIPPED (longer than 40 s, not judged here): %s" % ", ".join(skipped))
	assert_array(problems) \
		.override_failure_message("%d spells left something behind:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()
