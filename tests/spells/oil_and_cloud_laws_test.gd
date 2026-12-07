extends GdUnitTestSuite
## Layer: spells (the laws of oil and of clouds, with real spells on the caster's side and stand-ins on the other).
## Oil: a real oil slick, cast through the caster, oils whoever stands in it (Substances.oil). A creature standing on the slick, then set alight,
## burns twice as long as one that was never oiled (Substances.OILED_BURN). The control: the same creature, with no slick, is not oiled.
## Clouds: a real wind spell (made_of wind) blows a stand-in cloud away (Elements: moving air thins a cloud it passes through). The control: the
## same cloud with no wind is left alone. Rain is not in this file: it comes from the world's squalls, not from a spell.
## A failing line names the spell or the law.

const SETTLE_FRAMES := 90
const WAIT_FRAMES := 60
const ACT_FRAMES := 10
const GRID := 8.0
const SEARCH := 20


func _cast_in_front(spell_name: String, wizard: Wizard, behind := false) -> void:
	var spell: Spell = SpellData.spells[spell_name]
	var picture := GestureTemplates.preview_points(spell.gesture)
	# Behind the caster for a slick: in front of the lab's own lava, a slick lights at once (oil meets fire), which is right for the game
	# and says nothing about the slick's own law.
	var side := -110.0 if behind else 110.0
	var stroke := BrainStrokes.offset(picture, wizard.center() + Vector2(side, 0.0), 1.0)
	WizardHand.ensure_caster(wizard).cast_stroke(SpellData.SCHOOL_BUTTONS[spell.school], stroke)


func _room(wizard_setup := true) -> Arena:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	if wizard_setup:
		ArenaDebug.learn_every_page(arena)
		arena.player.infinite_time = 0.0
		arena.player.stamina = arena.player.max_stamina
	return arena


## A point the source reaches, searched near it. Vector2.INF when none is.
func _reached(sources: Array, method: String) -> Vector2:
	for source in sources:
		if not (source is Node2D) or not source.has_method(method):
			continue
		var origin: Vector2 = (source as Node2D).global_position
		for dy in range(-SEARCH, SEARCH + 1):
			for dx in range(-SEARCH, SEARCH + 1):
				var point := origin + Vector2(dx, dy) * GRID
				if source.call(method, point):
					return point
	return Vector2.INF


## An oil slick: the real spell lays it, a creature stands on it, and the creature is judged oiled. Returns "" when the law holds.
func _oil_row(spell_name: String) -> String:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	ArenaDebug.learn_every_page(arena)
	arena.player.infinite_time = 0.0
	arena.player.stamina = arena.player.max_stamina
	_cast_in_front(spell_name, arena.player, true)
	var slick: Node2D = null
	for frame in WAIT_FRAMES:
		await SuiteRoom.frames(self, 1)
		var slicks := get_tree().get_nodes_in_group("oil_slicks")
		if not slicks.is_empty():
			slick = slicks[0]
			break
	if slick == null:
		host.queue_free()
		await SuiteRoom.frames(self, 1)
		return "%s: it laid no oil slick within %d frames" % [spell_name, WAIT_FRAMES]
	var on_it := (slick as OilSlick).lies_at()[2]
	var oiled := SuiteMob.new()
	oiled.global_position = on_it + Vector2(0.0, -2.0)
	var plain := SuiteMob.new()
	plain.global_position = arena.player.global_position + Vector2(-200.0, 0.0)
	arena.add_child(oiled)
	arena.add_child(plain)
	await SuiteRoom.frames(self, ACT_FRAMES)
	var was_oiled := oiled.oiled_time > 0.0
	Substances.ignite(oiled)
	Substances.ignite(plain)
	var burn_oiled := oiled.burning_time
	var burn_plain := plain.burning_time
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	if not was_oiled:
		return "%s: a creature standing on its slick was not oiled" % spell_name
	if burn_oiled <= burn_plain:
		return "%s: an oiled creature burned for %.1f, not longer than one never oiled (%.1f)" % [spell_name, burn_oiled, burn_plain]
	# The control: the same creature on the same spot with no slick. It must not be oiled.
	var control := await _room()
	var lone := SuiteMob.new()
	lone.global_position = on_it + Vector2(0.0, -2.0)
	control.add_child(lone)
	await SuiteRoom.frames(self, ACT_FRAMES)
	var stray := lone.oiled_time > 0.0
	control.get_parent().queue_free()
	await SuiteRoom.frames(self, 1)
	if stray:
		return "%s: a creature with no slick under it was oiled (the control)" % spell_name
	return ""


## A cloud (a stand-in) and a real wind: the wind must thin the cloud away. Returns "" when the law holds.
func _cloud_row(spell_name: String) -> String:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	ArenaDebug.learn_every_page(arena)
	arena.player.infinite_time = 0.0
	arena.player.stamina = arena.player.max_stamina
	var before: Array[int] = []
	for wind in get_tree().get_nodes_in_group("winds"):
		before.append(wind.get_instance_id())
	_cast_in_front(spell_name, arena.player)
	var point := Vector2.INF
	for frame in WAIT_FRAMES:
		await SuiteRoom.frames(self, 1)
		var made: Array = []
		for wind in get_tree().get_nodes_in_group("winds"):
			if not before.has(wind.get_instance_id()):
				made.append(wind)
		point = _reached(made, "blows_at")
		if point != Vector2.INF:
			break
	if point == Vector2.INF:
		host.queue_free()
		await SuiteRoom.frames(self, 1)
		return "%s: its wind reaches no point near it" % spell_name
	var cloud := SuiteCloud.new()
	cloud.global_position = point
	arena.add_child(cloud)
	await SuiteRoom.frames(self, ACT_FRAMES)
	var thinned := cloud.dissipated
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	if not thinned:
		return "%s: its wind blew through a cloud and the cloud did not thin" % spell_name
	var control := await _room()
	var still := SuiteCloud.new()
	still.global_position = point
	control.add_child(still)
	await SuiteRoom.frames(self, ACT_FRAMES)
	var stray := still.dissipated
	control.get_parent().queue_free()
	await SuiteRoom.frames(self, 1)
	if stray:
		return "%s: a cloud with no wind by it thinned (the control)" % spell_name
	return ""


func test_oil_oils_whoever_stands_in_it_and_oiled_burns_longer() -> void:
	var problems := PackedStringArray()
	print("PROGRESS oil slick")  # (the runner kills a silent job after five minutes)
	var problem: String = await _oil_row("Oil Slick")
	if problem != "":
		problems.append(problem)
	assert_array(problems).override_failure_message("the oil law broke:\n  %s" % "\n  ".join(problems)).is_empty()


func test_wind_thins_a_cloud_it_passes_through_and_leaves_a_still_one_alone() -> void:
	var problems := PackedStringArray()
	var names: Array[String] = []
	for spell_name: String in SpellData.spells:
		if (SpellData.spells[spell_name] as Spell).made_of.has("wind"):
			names.append(spell_name)
	names.sort()
	for spell_name in names:
		print("PROGRESS wind %s against a cloud" % spell_name)
		var problem: String = await _cloud_row(spell_name)
		if problem != "":
			problems.append(problem)
	assert_array(problems) \
		.override_failure_message("%d of %d wind spells broke the cloud law:\n  %s" % [problems.size(), names.size(), "\n  ".join(problems)]) \
		.is_empty()
