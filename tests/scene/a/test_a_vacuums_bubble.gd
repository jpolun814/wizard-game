extends CreatureStage

## A Vacuum's bubble is on a head only while it holds its breath there, and the lungs say what the
## bubbles on it say (#425).

var _victim: Wizard
var _caster: Wizard


func before_each() -> void:
	super()
	_caster = _wizard(Vector2(-60.0, 0.0))
	_caster.name = "Someone"
	_victim = _wizard(Vector2(60.0, 0.0))


func after_each() -> void:
	for bubble: Node in _bubbles():
		bubble.free()
	if is_instance_valid(_caster):
		_caster.free()
	_victim.free()
	await super()


func _bubble(level := 1) -> Vacuum:
	var vacuum := Vacuum.new()
	vacuum.target = _victim
	vacuum.caster = _caster
	vacuum.level = level
	_lab.add_child(vacuum)
	return vacuum


## The bubbles that are still on someone.
func _bubbles() -> Array:
	return get_tree().get_nodes_in_group("vacuums").filter(
		func(node: Node) -> bool: return not node.is_queued_for_deletion())


func _rate() -> float:
	return _victim.lungs.timers()["smother_rate"]


func _assert_let_go(brain: WizardBrain, why: String) -> void:
	assert_eq(_bubbles().size(), 0, why + ": no bubble")
	assert_false(_victim.lungs.smothered, why + ": they breathe")
	assert_false(brain.smothering(), why + ": the caster holds nobody")


func test_a_cleansed_wizard_has_no_bubble_left() -> void:
	var brain := WizardBrain.new(_caster)
	_bubble()
	_bubble()
	assert_true(brain.smothering())
	Substances.relieve(_victim)
	_assert_let_go(brain, "cleansed")


func test_a_second_chance_leaves_no_bubble() -> void:
	var brain := WizardBrain.new(_caster)
	_bubble()
	_victim.ledger.armed = true
	assert_true(SecondChance.rescue(_victim))
	_assert_let_go(brain, "a second chance")


func test_the_lungs_take_the_strongest_of_the_bubbles_left() -> void:
	for stronger_first: bool in [true, false]:
		var first := _bubble(3 if stronger_first else 1)
		var one := _rate()
		var second := _bubble(1 if stronger_first else 3)
		var stronger := first if stronger_first else second
		var weaker := second if stronger_first else first
		var strong := Spell.grown_for("Vacuum", "harm", Lungs.DROWN_RATE, 3)
		var weak := Spell.grown_for("Vacuum", "harm", Lungs.DROWN_RATE, 1)
		assert_gt(strong, weak)
		assert_eq(one, strong if stronger_first else weak, "one alone")
		assert_eq(_rate(), strong, "both, stronger first: %s" % stronger_first)
		stronger.free()
		assert_eq(_rate(), weak, "the weaker is left, stronger first: %s" % stronger_first)
		assert_true(_victim.lungs.smothered)
		weaker.free()
		assert_false(_victim.lungs.smothered)


func test_a_caster_hurt_here_lets_go() -> void:
	var brain := WizardBrain.new(_caster)
	_bubble()
	_caster.take_damage(5)
	_assert_let_go(brain, "hurt")


## A copy on a machine that does not decide the caster's blows: the flash of the hurt may be lost on
## the way, so it ends nothing, and the word of the machine that decides does.
func test_a_copy_elsewhere_ends_at_the_deciders_word_alone() -> void:
	_caster.set_multiplayer_authority(2)
	var bubble := _bubble()
	bubble.set_multiplayer_authority(2)
	_caster._show_hurt(10)
	assert_eq(_bubbles().size(), 1, "the hurt shown here changes nothing")
	assert_true(_victim.lungs.smothered)
	bubble.heard([])
	assert_eq(_bubbles().size(), 0)
	assert_false(_victim.lungs.smothered)


## The machine that drives the victim says they breathe (a rest, a second chance), and the machine
## that decides the bubble hears it.
func test_the_victims_word_reaches_the_bubble_through_the_things() -> void:
	var bubble := _bubble()
	bubble.name = "Vacuum_Someone_7"
	_lab.things._struck("Vacuum_Someone_7", 0.0, Vector2.ZERO)
	assert_eq(_bubbles().size(), 0)
	assert_false(_victim.lungs.smothered)


func test_a_cast_bubble_has_one_name_everywhere_and_is_its_casters_to_end() -> void:
	_caster.set_multiplayer_authority(2)
	var cast := SpellCast.new(_lab, "Vacuum", "positional", _victim.center(), 0.0, {"number": 7},
		_caster)
	(AimedSpells.new(_lab).recipes()["Vacuum"] as Callable).call(cast)
	var bubble := _lab.get_node_or_null("Vacuum_Someone_7")
	assert_not_null(bubble)
	if bubble != null:
		assert_eq(bubble.get_multiplayer_authority(), 2)


## Its caster holds it up: it goes with them, however they go (#428). A breath run out is no blow,
## so nothing says they were hurt.
func test_a_drowned_caster_lets_go() -> void:
	_bubble()
	WizardBody.drown(_caster, _caster.max_stamina + 1.0)
	assert_true(_caster.dead, "drowned")
	await wait_physics_frames(2)
	assert_eq(_bubbles().size(), 0, "no bubble")
	assert_false(_victim.lungs.smothered, "they breathe")


func test_a_caster_who_has_left_lets_go() -> void:
	_bubble()
	_caster.free()
	await wait_physics_frames(2)
	assert_eq(_bubbles().size(), 0, "no bubble")
	assert_false(_victim.lungs.smothered, "they breathe")


## Made again for one who came in late, after its caster had gone, it has ended already.
func test_one_made_late_with_its_caster_gone_is_not_made() -> void:
	var cast := SpellCast.new(_lab, "Vacuum", "positional", _victim.center(), 0.0, {"number": 7},
		null)
	cast.late = true
	cast.info["on"] = String(_victim.name)
	cast.info["on_at"] = _victim.center()
	(AimedSpells.new(_lab).recipes()["Vacuum"] as Callable).call(cast)
	assert_eq(_bubbles().size(), 0)
	assert_false(_victim.lungs.smothered)


## Casting anything else ends a held Vacuum, so the AI counts that cost (#462).
func test_casting_cost_includes_a_held_bubble() -> void:
	var brain := WizardBrain.new(_caster)
	brain.picture.foes = [{"w": _victim, "seen": true, "at": _victim.global_position,
		"stamina": _victim.max_stamina, "strength": _victim.max_stamina,
		"hp": _victim.max_stamina, "max_hp": _victim.max_stamina,
		"form": "", "vel": Vector2.ZERO, "open": false}]
	assert_eq(BrainHeld.lost_by_casting(brain), 0.0, "no bubble held")
	var bubble := _bubble()
	assert_gt(BrainHeld.lost_by_casting(brain), 0.0, "dropping the bubble has a cost")
	bubble.end()
	assert_eq(BrainHeld.lost_by_casting(brain), 0.0, "ended bubble costs nothing")
