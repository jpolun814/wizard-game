extends GutTest

## A stroke is not cast by opening the chant box or the menu under it.

var _lab: Lab
var _read := []


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_read = []
	_lab.player.set_physics_process(false)
	_lab.caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
		_i: Dictionary) -> void: _read.append(spell))
	_lab.caster.misfired.connect(func() -> void: _read.append("misfire"))


func after_each() -> void:
	Input.action_release("school_left")
	TestStage.close(_lab)


## One tick of the person's hand, as the wizard takes it, with what came over the wire when asked.
func _tick(record: InputRecord, wired: bool) -> void:
	var taken := record
	if wired:
		taken = NetInput.decode(NetInput.encode([record]))[0]
	_lab.player.pad.take(taken)
	WizardHand.use_chant_box(_lab.player)
	WizardHand.read_hand(_lab.player)


func _held(x: float, enter := false) -> InputRecord:
	var record := InputRecord.new()
	record.buttons = SpellData.LEFT
	var at := _lab.player.center() + Vector2(x, 0.0)
	record.cursor = PackedVector2Array([at, at + Vector2(30.0, 0.0)])
	record.enter = enter
	return record


func test_enter_in_the_middle_of_a_stroke_puts_it_out() -> void:
	for wired: bool in [false, true]:
		_read = []
		_tick(InputRecord.new(), wired)
		_tick(_held(0.0), wired)
		assert_true(_lab.caster.is_drawing())
		_tick(_held(40.0, true), wired)
		assert_true(_lab.player.chant_box.open)
		assert_false(_lab.caster.is_drawing())
		assert_eq(_read, [], "nothing is cast and nothing misfires")
		_lab.player.chant_box.cancel()
		_tick(_held(80.0), wired)
		assert_false(_lab.caster.is_drawing(), "the same press does not begin again")
		_tick(InputRecord.new(), wired)
		_tick(_held(0.0), wired)
		assert_true(_lab.caster.is_drawing(), "a new press draws")
		_lab.caster.clear_stroke()
		_tick(InputRecord.new(), wired)


func test_the_menu_over_a_stroke_puts_it_out() -> void:
	for wired: bool in [false, true]:
		_read = []
		_tick(_held(0.0), wired)
		_tick(_held(40.0), wired)
		Input.action_press("school_left")
		_lab.player.movement_enabled = false  # (what the arena does under a network game's menu)
		_tick(_lab.player.keys.record(1), wired)
		assert_false(_lab.caster.is_drawing())
		assert_eq(_read, [])
		_lab.player.movement_enabled = true
		Input.action_release("school_left")
		_tick(InputRecord.new(), wired)
