extends CreatureStage

## The play log marks every state that holds or harms a wizard, each with a letter of its own.


func test_each_state_has_its_letter_in_the_log() -> void:
	var wizard := _wizard(Vector2.ZERO)
	var log_keeper := MatchRecorder.new()
	await wait_physics_frames(2)
	assert_eq(log_keeper._flags(wizard), "-")
	wizard.tangle_time = 9.0
	assert_eq(log_keeper._flags(wizard), "T", "tangled")
	wizard.tangle_time = 0.0
	wizard.sink_time = 9.0
	assert_eq(log_keeper._flags(wizard), "Q", "mired")
	wizard.sink_time = 0.0
	wizard.fear_time = 9.0
	assert_eq(log_keeper._flags(wizard), "N", "on the run")
	wizard.fear_time = 0.0
	for ill: Array in [[Hemorrhage.new(), "I"], [Hex.new(), "X"]]:
		var node: Node2D = ill[0]
		node.set("target", wizard)
		if node is Hex:
			node.set("caster", _lab.player)
		_lab.add_child(node)
		await wait_physics_frames(2)
		assert_eq(log_keeper._flags(wizard), ill[1])
		node.free()
	log_keeper.free()
	wizard.free()


## What a match records, kept in memory.
class Catcher:
	extends MatchRecorder

	var rows: Array = []

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	func _exit_tree() -> void:
		pass

	func _recording() -> bool:
		return true

	func _write(type: String, fields := {}) -> void:
		rows.append([type, fields.duplicate()])


## The hits and falls written while a wizard with this much stamina is out of air, for so long.
func _out_of_breath(wizard: Wizard, stamina: float, ticks: int) -> Array:
	var log_keeper := Catcher.new()
	_lab.add_child(log_keeper)
	_lab.recorder = log_keeper
	wizard.died.connect(func() -> void: log_keeper.rows.append(["fall", {}]))
	wizard.max_stamina = stamina
	wizard.stamina = stamina
	wizard.lungs.air = 0.0
	for _tick in ticks:
		wizard.lungs.tick(1.0 / 60.0)
	_lab.recorder = null
	var rows := log_keeper.rows
	log_keeper.free()
	return rows


func test_a_death_by_drowning_has_its_cause_in_the_log() -> void:
	var wizard := _wizard(Vector2.ZERO)
	await wait_physics_frames(2)
	wizard.lungs.soak(wizard.global_position.y - 200.0, false)
	var stats := MatchStats.of(wizard)
	var was := [stats.me, stats.taken]
	stats.me = wizard
	var hurts := []
	wizard.damaged.connect(func(amount: int) -> void: hurts.append(amount))
	wizard.flash = 0.0
	var rows := _out_of_breath(wizard, 10.0, 300)
	assert_true(wizard.dead)
	var types := rows.map(func(row: Array) -> String: return row[0])
	assert_eq(types, ["hit", "hit", "hit", "hit", "fall"], "a second's worth each, then the rest")
	var total := 0
	for row: Array in rows.slice(0, -1):
		assert_eq([row[1]["with"], row[1]["by"]], ["drowning", null])
		assert_eq(row[1]["victim"], wizard.get_instance_id())
		total += row[1]["amount"]
	assert_eq(total, 10, "all that was lost, and no more")
	# and nothing anyone sees or counts has changed
	assert_eq([hurts, wizard.flash, stats.taken], [[], 0.0, was[1]])
	assert_eq(wizard.mending.recent_blows(), 0.0, "no blow")
	stats.me = was[0]
	wizard.free()


func test_a_smothering_is_the_doing_of_whoever_cast_it() -> void:
	var wizard := _wizard(Vector2.ZERO)
	var caster := _wizard(Vector2(600.0, 0.0))
	await wait_physics_frames(2)
	var vacuum := Vacuum.new()
	vacuum.target = wizard
	vacuum.caster = caster
	_lab.add_child(vacuum)
	var rows := _out_of_breath(wizard, 2.0, 120)
	assert_eq(rows.map(func(row: Array) -> String: return row[0]), ["hit", "fall"])
	assert_eq([rows[0][1].get("with"), rows[0][1].get("by")], ["Vacuum", caster.get_instance_id()])
	vacuum.free()
	wizard.free()
	caster.free()


## The machine that drives a body says what it lost: a likeness's breath is only shown.
func test_a_likeness_writes_no_drowning() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.set_multiplayer_authority(2)
	await wait_physics_frames(2)
	wizard.lungs.smother(true)
	assert_eq(_out_of_breath(wizard, 10.0, 120), [])
	wizard.free()
