extends NetworkStage

## #350: whose word of a standing cast is taken and who gives it, with the other machines not there;
## what a newcomer that drives a wizard again counts from; and the words that come before the thing.

const OTHER := 7
const AWAY := 8

var _lab: Lab


func before_each() -> void:
	super()
	_lab = TestStage.open(self)
	await wait_physics_frames(10)
	Net.scene = "lab"
	Net._scenes = {OTHER: "lab"}


func after_each() -> void:
	Net.scene = ""
	Net._scenes = {}
	TestStage.close(_lab)
	super()


func test_under_the_dedicated_server_only_its_word_makes_anything() -> void:
	Net.server_drives = true
	assert_false(_lab.standing._may_say(OTHER, OTHER), "a client's cast is made")
	assert_true(_lab.standing._may_say(1, OTHER))


func test_between_friends_the_word_of_one_who_is_here_is_their_own() -> void:
	assert_true(_lab.standing._may_say(OTHER, OTHER))
	assert_false(_lab.standing._may_say(AWAY, OTHER), "another speaks for one who is here")
	assert_true(_lab.standing._may_say(OTHER, AWAY), "nobody speaks for one who is away")


func test_who_tells_a_newcomer() -> void:
	var mine := multiplayer.get_unique_id()
	assert_true(_lab.standing._is_mine_to_tell(mine, OTHER), "its own")
	assert_true(_lab.standing._is_mine_to_tell(AWAY, OTHER), "of one in no room here")
	assert_true(_lab.standing._is_mine_to_tell(OTHER, OTHER), "the newcomer's own, given back")
	assert_false(_lab.standing._is_mine_to_tell(OTHER, AWAY), "of one who is here to tell it")


func test_one_who_comes_back_counts_on_from_what_still_stands() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var wizard := _lab.player
	var info := SpellSweep.info_for("Stone Wall", wizard, spot)
	info["number"] = 5
	var made := _lab.standing.make(["Stone Wall", "raised", spot, -PI * 0.5, info,
		String(wizard.name), 1, 5, 99, wizard.get_multiplayer_authority()], [])
	assert_eq(made.size(), 0, "what nothing was told of is taken away")
	assert_eq(wizard.casts_made, 5)


func test_a_word_that_came_before_its_thing_is_taken_only_from_its_driver() -> void:
	var cap := Glowcap.new()
	cap.name = "Early"
	_lab.things._missed["Early"] = [[], AWAY]
	_lab.add_child(cap)
	_lab.things.apply_missed(cap)
	assert_false(cap.is_queued_for_deletion())
	assert_eq(_lab.things._missed.size(), 0)


func test_a_pit_told_twice_is_dug_once() -> void:
	var ground := _lab.terrain()
	var spot := TestStage.floor_spot(_lab, -10)
	var pit := [spot, 50.0, 80.0, PackedFloat32Array()]
	ground._dug_before([pit])
	var dug := ground._digs.size()
	assert_eq(dug, 1, "the pit is not dug")
	ground._dug_before([pit])
	ground.dug(spot, 50.0, 80.0, PackedFloat32Array())
	assert_eq(ground._digs.size(), 1)


## #419: the host decides what becomes of a wall and a boulder, and a blow struck while it was out
## of the room (reading its stats, say) was lost to everyone. One of those in the room stands in.
func test_someone_in_the_room_decides_while_the_host_is_out_of_it() -> void:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = peer
	var earth := ImageTexture.create_from_image(Image.create(16, 16, false, Image.FORMAT_RGBA8))
	var wall := StoneWall.new()
	wall.wall_texture = earth
	wall.spell = "Stone Wall"
	_lab.add_child(wall)
	wall.setup("Stone Wall", TestStage.floor_spot(_lab, -10) + Vector2(0.0, -90.0), 0.0)
	var boulder := Boulder.new()
	boulder.earth = earth
	boulder.position = TestStage.floor_spot(_lab, -14)
	_lab.add_child(boulder)
	Net._scenes = {}
	for thing: Node2D in [wall, boulder]:
		var had: float = thing._health
		thing.struck(10.0, thing.global_position)
		assert_almost_eq(thing._health, had - 10.0, 0.01, "nobody takes the blow")
		# the host is told it with the rest of what stands
		assert_eq(StandingCasts.state_of(thing, Vector2.ZERO)["values"]["_health"], thing._health)
	# someone before this machine in line, and the host itself, decide in its stead
	for there: Dictionary in [{2: "lab"}, {1: "lab"}]:
		Net._scenes = there
		var had: float = wall._health
		wall.struck(10.0, wall.global_position)
		assert_eq(wall._health, had, "two machines decide: %s here" % there)
