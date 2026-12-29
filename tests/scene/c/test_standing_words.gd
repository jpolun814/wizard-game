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


func test_only_the_server_decides_what_becomes_of_a_standing_thing() -> void:
	assert_true(ThingNet.decides(_lab.player), "host/solo decides")
	assert_true(ThingNet._is_word_of(_lab.player, 1), "server word accepted")
	assert_false(ThingNet._is_word_of(_lab.player, OTHER), "client word rejected")


func test_what_a_recipe_makes_that_nothing_was_told_of_is_taken_away() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var wizard := _lab.player
	var info := SpellSweep.info_for("Stone Wall", wizard, spot)
	info["number"] = 5
	var made := _lab.standing.make(["Stone Wall", "raised", spot, -PI * 0.5, info,
		String(wizard.name), 1, 5, 99, wizard.get_multiplayer_authority()], [])
	assert_eq(made.size(), 0)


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


## #475 Phase B: friend-hosting stand-in is retired; only the server decides damage.
func test_a_client_never_decides_for_a_wall_or_boulder() -> void:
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
		assert_almost_eq(thing._health, had, 0.01, "a client never decides damage")
		# the host is told it with the rest of what stands
		assert_eq(StandingCasts.state_of(thing, Vector2.ZERO)["values"]["_health"], thing._health)
	# someone before this machine in line, and the host itself, decide in its stead
	for there: Dictionary in [{2: "lab"}, {1: "lab"}]:
		Net._scenes = there
		var had: float = wall._health
		wall.struck(10.0, wall.global_position)
		assert_eq(wall._health, had, "two machines decide: %s here" % there)
