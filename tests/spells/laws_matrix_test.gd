extends GdUnitTestSuite
## Layer: spells (the world's laws as a matrix: a real spell's element meets the thing the law acts on, and the law holds; the same thing with
## nothing cast on it is left alone).
## Each row of LAWS is one law: the group the spell's own node joins (`group`), the question that says whether a point is reached by it
## (`reaches`, a method of that node), and the group of the thing it acts on (`lane`: "fires" for a flame, "flares" for a flare). The thing is a
## stand-in (tests/support/suite_flame.gd), so the law is judged on what the thing IS, not on which spell made it.
## Done so far: water (puts a flame out) and wind (puts a flare out). Not done: ice, lightning, oil, cloud (rain), until the owner says how each is judged.
## Water from the lab's own pond does not count, and a control room with a wind in it is not judged. A failing line names the spell.

const LAWS := {
	"water": {"group": "waters", "reaches": "wets", "lane": "fires"},
	"wind": {"group": "winds", "reaches": "blows_at", "lane": "flares"},
}
const SETTLE_FRAMES := 90
const WAIT_FRAMES := 60   # how long the spell's reach is looked for after the cast
const ACT_FRAMES := 10    # how long the flame is left with it once it is put where the reach is
const GRID := 8.0    # the spacing of the points looked at, in pixels
const SEARCH := 20   # how many grid steps each way from a source are looked at for a point it reaches


func _spells_with(element: String) -> Array[String]:
	var names: Array[String] = []
	for spell_name: String in SpellData.spells:
		if (SpellData.spells[spell_name] as Spell).made_of.has(element):
			names.append(spell_name)
	names.sort()
	return names


## The first point, near one of the sources, that the source reaches. Vector2.INF when none does.
func _reached_point(sources: Array, reaches: String) -> Vector2:
	for source in sources:
		if not (source is Node2D) or not source.has_method(reaches):
			continue
		var origin: Vector2 = (source as Node2D).global_position
		for dy in range(-SEARCH, SEARCH + 1):
			for dx in range(-SEARCH, SEARCH + 1):
				var point := origin + Vector2(dx, dy) * GRID
				if source.call(reaches, point):
					return point
	return Vector2.INF


func _cast(spell_name: String, wizard: Wizard) -> void:
	var spell: Spell = SpellData.spells[spell_name]
	var picture := GestureTemplates.preview_points(spell.gesture)
	var stroke := BrainStrokes.offset(picture, wizard.center() + Vector2(110.0, 0.0), 1.0)
	WizardHand.ensure_caster(wizard).cast_stroke(SpellData.SCHOOL_BUTTONS[spell.school], stroke)


## One spell against one law, and its control. Returns "" when the law holds, else the line that says what broke.
func _against(law_name: String, spell_name: String) -> String:
	var law: Dictionary = LAWS[law_name]
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	ArenaDebug.learn_every_page(arena)
	wizard.infinite_time = 0.0
	wizard.stamina = wizard.max_stamina
	var before: Array[int] = []
	for source in get_tree().get_nodes_in_group(law["group"]):
		before.append(source.get_instance_id())
	_cast(spell_name, wizard)
	# A spell's node may live for less than a second (Push's zone lasts half a second), so the point is looked for every frame while the
	# node is alive, not once after a wait.
	var point := Vector2.INF
	var made: Array = []
	for frame in WAIT_FRAMES:
		await SuiteRoom.frames(self, 1)
		made = []
		for source in get_tree().get_nodes_in_group(law["group"]):
			if not before.has(source.get_instance_id()) and not source.is_in_group("ponds"):
				made.append(source)
		point = _reached_point(made, law["reaches"])
		if point != Vector2.INF:
			break
	if point == Vector2.INF:
		host.queue_free()
		await SuiteRoom.frames(self, 1)
		return "%s: its %s node reaches no point near it (it made %d nodes in the room)" % [spell_name, law_name, made.size()]
	var thing := SuiteFlame.new()
	thing.lane = law["lane"]
	thing.global_position = point
	arena.add_child(thing)
	await SuiteRoom.frames(self, ACT_FRAMES)
	var acted := thing.quenched
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	if not acted:
		return "%s: its %s reached a %s at (%.0f, %.0f) and it stayed lit" % [spell_name, law_name, law["lane"], point.x, point.y]
	# The control: the same thing at the same point, nothing cast on it. It must be left alone.
	var control := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var room: Arena = control.current
	# The lab's own pond is water too: a control point that the lab's water (or its wind) reaches cannot be judged.
	var lab_has := false
	for source in get_tree().get_nodes_in_group(law["group"]):
		if not source.is_in_group("ponds"):
			lab_has = true
	var lab_reaches := law_name == "water" and Elements.wet_at(get_tree(), point)
	if lab_has or lab_reaches:
		control.queue_free()
		await SuiteRoom.frames(self, 1)
		return "%s: the control cannot be judged: the lab's own %s reaches the point (%.0f, %.0f)" % [spell_name, law["group"], point.x, point.y]
	var lone := SuiteFlame.new()
	lone.lane = law["lane"]
	lone.global_position = point
	room.add_child(lone)
	await SuiteRoom.frames(self, ACT_FRAMES)
	var went := lone.quenched
	control.queue_free()
	await SuiteRoom.frames(self, 1)
	if went:
		return "%s: a %s with nothing cast on it went out (the control)" % [spell_name, law["lane"]]
	return ""


## Bathe makes its caster wet: its water is on the body, not in a node, so its row is the wizard itself. The caster is set alight, Bathe is cast,
## and the flame must go out; a control wizard, alight with nothing cast on it, must stay alight.
func _bathe_on_the_caster(spell_name: String) -> String:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var wizard: Wizard = (host.current as Arena).player
	ArenaDebug.learn_every_page(host.current as Arena)
	wizard.infinite_time = 0.0
	wizard.stamina = wizard.max_stamina
	Substances.ignite(wizard)
	_cast(spell_name, wizard)
	await SuiteRoom.frames(self, WAIT_FRAMES)
	var out := not wizard.is_burning() and wizard.is_wet()
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	if not out:
		return "%s: the caster was set alight and cast it, and it did not go out (or the caster is not wet)" % spell_name
	var control := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var lone: Wizard = (control.current as Arena).player
	lone.infinite_time = 0.0
	Substances.ignite(lone)
	await SuiteRoom.frames(self, WAIT_FRAMES)
	var still := lone.is_burning()
	control.queue_free()
	await SuiteRoom.frames(self, 1)
	if not still:
		return "%s: a wizard alight with nothing cast on it went out (the control)" % spell_name
	return ""


func test_each_element_law_holds_for_every_spell_made_of_it() -> void:
	var problems := PackedStringArray()
	var count := 0
	for law_name in LAWS:
		for spell_name in _spells_with(law_name):
			print("PROGRESS %s against %s" % [spell_name, LAWS[law_name]["lane"]])  # (the runner kills a silent job after five minutes)
			count += 1
			var problem: String
			if spell_name == "Bathe":
				problem = await _bathe_on_the_caster(spell_name)
			else:
				problem = await _against(law_name, spell_name)
			if problem != "":
				problems.append(problem)
	assert_array(problems) \
		.override_failure_message("%d of %d spells broke their element's law:\n  %s" % [problems.size(), count, "\n  ".join(problems)]) \
		.is_empty()


## The harm laws, on a stand-in body that is wet or dry (no spell): a lightning blow does more harm to a wet body than to a dry one, and the
## same blow to a dry body is left as it is (the control). Force is the only kind that breaks ice. This judges the laws as the game's own
## functions (Damage.laws, Damage.shatters) on what the body IS. It does NOT yet show a real lightning or ice spell's node meeting the
## stand-in: a spell's blow does not reach the body here (the stand-in has no take_damage), so that part is still open.
func test_the_harm_laws_change_a_blow_as_the_world_says() -> void:
	var wet := SuiteBody.new()
	wet.wet_time = 5.0
	var dry := SuiteBody.new()
	var problems := PackedStringArray()
	var on_wet := Damage.laws(wet, 10, Damage.LIGHTNING)
	var on_dry := Damage.laws(dry, 10, Damage.LIGHTNING)
	if on_wet <= 10:
		problems.append("lightning did %d to a wet body, not more than the 10 it did to a dry one's control" % on_wet)
	if on_dry != 10:
		problems.append("lightning changed a dry body's blow: 10 became %d (the control must be left alone)" % on_dry)
	if not Damage.shatters(Damage.FORCE):
		problems.append("force does not shatter ice (Damage.shatters(FORCE) is false)")
	for kind in [Damage.HEAT, Damage.COLD, Damage.LIGHTNING, Damage.PIERCING, Damage.DARK]:
		if Damage.shatters(kind):
			problems.append("the kind '%s' shatters ice, and only force should" % kind)
	wet.free()
	dry.free()
	assert_array(problems) \
		.override_failure_message("%d harm laws are not as the world says:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()
