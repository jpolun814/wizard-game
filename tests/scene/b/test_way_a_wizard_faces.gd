extends GutTest

## Which way a person's wizard is drawn facing under the dedicated server, on the server and on
## their own machine: nobody runs backwards.

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


## Only the server's word turns a body back again, so nothing on their machine turns it.
func test_a_persons_own_copy_is_not_turned_by_a_pull_or_a_shove() -> void:
	var own := _lab.player
	own.peer = Net.my_id()
	own.set_multiplayer_authority(7, false)
	own.pull(Vector2(-900.0, 0.0), 0.1)
	assert_lt(own.shove.x, 0.0, "it feels the pull")
	assert_eq(own.look_dir, 0.0)
	own.push(Vector2(300.0, 0.0))
	assert_eq(own.shove.x, 300.0, "it feels the shove")
	assert_eq(own.look_dir, 0.0)
	own.set_multiplayer_authority(1, false)
	own.peer = 0


## They have cast to the left, and draw to the right as they run there.
func test_the_server_turns_a_person_to_where_they_draw() -> void:
	var guest: Wizard = WIZARD_SCENE.instantiate()
	guest.peer = 7
	guest.human = true
	guest.position = TestStage.floor_spot(_lab, -10)
	_lab.add_child(guest)
	WizardHand.ensure_caster(guest)
	guest.pose.cast("Ignite", -1.0)
	assert_eq(guest.look_dir, -1.0)
	guest.velocity.x = 200.0
	for way: float in [1.0, -1.0]:
		var record := InputRecord.new()
		record.buttons = SpellData.LEFT
		record.cursor = PackedVector2Array([guest.center(), guest.center() + Vector2(90.0 * way, 0)])
		guest.pad.take(record)
		WizardHand.read_hand(guest)
		guest.pose.tick(0.016)
		assert_eq(guest.look_dir, way)
	guest.caster.clear_stroke()
	guest.casting = false
	guest.pose.tick(0.016)
	assert_eq(guest.look_dir, 0.0, "it faces the way it runs again")
	guest.free()
