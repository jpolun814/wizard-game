extends GutTest

## Unit checks for #475 Phase D:
## - LocalServer ephemeral port selection & loopback CLI arguments
## - Net.match_ai_level() average server-side rating calculation
## - GameSettings.server_address default
## - Single-entry main menu scene structure (#358)


func test_local_server_pick_port_and_args() -> void:
	var port := LocalServer.pick_port()
	assert_gt(port, 0, "ephemeral port must be positive")
	var args := LocalServer.build_args(port)
	assert_true(args.has("--headless"), "loopback server must be headless")
	assert_true(args.has("--netserver"), "loopback server must pass --netserver")
	assert_true(args.has("--bind=127.0.0.1"), "loopback server must bind only to 127.0.0.1")
	assert_true(args.has("--port=%d" % port), "loopback server must pass the picked port")
	assert_true(args.has("--local"), "loopback server must pass --local for pause/shutdown RPCs")


func test_match_ai_level_averages_server_ratings() -> void:
	var connections := {
		2: {"uuid": "a", "address": "127.0.0.1", "rating": 2.0},
		3: {"uuid": "b", "address": "127.0.0.1", "rating": 6.0},
		4: {"uuid": "c", "address": "127.0.0.1", "rating": 4.0},
	}
	assert_eq(NetRatings.match_ai_level(connections, [2, 0, 3, 4]), 4,
		"average of 2, 6, 4 ignoring empty seat 0")
	connections[2]["rating"] = 100.0
	assert_eq(NetRatings.rating_of(connections, 2), float(BrainLevel.LEVELS),
		"ratings clamp to BrainLevel.LEVELS")
	connections[3]["rating"] = -5.0
	assert_eq(NetRatings.rating_of(connections, 3), 1.0, "ratings clamp to 1.0")
	assert_eq(NetRatings.match_ai_level(connections, []), NetRatings.server_ai_level(),
		"empty room falls back to default")


func test_game_settings_has_server_address() -> void:
	assert_true(GameSettings.DEFAULTS.has("server_address"),
		"GameSettings must include server_address")
	assert_eq(str(GameSettings.DEFAULTS["server_address"]), "",
		"empty server_address triggers automatic local loopback server")


func test_menu_scene_single_play_entry() -> void:
	var packed := load("res://scenes/menu.tscn") as PackedScene
	assert_not_null(packed)
	var menu := packed.instantiate()
	assert_not_null(menu.get_node_or_null("Box/Main/Play"), "menu must have Play button")
	assert_not_null(menu.get_node_or_null("Box/Main/Tutorial"), "menu must keep Tutorial")
	assert_not_null(menu.get_node_or_null("Box/Main/Library"), "menu must keep Library")
	assert_not_null(menu.get_node_or_null("Box/Main/Settings"), "menu must keep Settings")
	assert_not_null(menu.get_node_or_null("Box/Main/Quit"), "menu must keep Quit")
	assert_null(menu.get_node_or_null("Box/Main/SinglePlayer"), "no separate SinglePlayer entry")
	assert_null(menu.get_node_or_null("Box/Main/Multiplayer"), "no separate Multiplayer entry")
	assert_null(menu.get_node_or_null("Box/Single"), "no Single submenu")
	assert_null(menu.get_node_or_null("Box/Multi"), "no Multi submenu")
	menu.free()
