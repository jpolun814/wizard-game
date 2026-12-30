extends GutTest

## Unit checks for #475 Phase E:
## - ServerEventLog writes valid JSONL records
## - NetAbuse enforces per-IP connect rate limit, malformed-packet strikes, and RPC rate limits
## - NetTelemetry warns and kicks on sustained >500 ms ping
## - BlowNews / _receive_play_log are removed
## - PerfRecorder.settings_changed detects missing files safely


func test_server_event_log_writes_valid_jsonl() -> void:
	var tmp_dir := "user://test_server_logs_%d" % Time.get_ticks_usec()
	var log_obj := ServerEventLog.new()
	assert_eq(log_obj.open(tmp_dir), OK)
	log_obj.record("connect", {"uuid": "abc-123", "ip": "127.0.0.1"})
	log_obj.record("malformed_packet", {"uuid": "abc-123"})
	log_obj.record("kick", {"uuid": "abc-123", "reason": "flood"})
	var log_path := log_obj.path()
	log_obj.close()
	var raw := FileAccess.get_file_as_string(log_path)
	var lines := raw.strip_edges().split("\n")
	assert_eq(lines.size(), 3, "three JSONL events written")
	var first: Variant = JSON.parse_string(lines[0])
	assert_true(first is Dictionary)
	assert_eq(first["event"], "connect")
	assert_eq(first["uuid"], "abc-123")
	DirAccess.remove_absolute(log_path)
	DirAccess.remove_absolute(tmp_dir)


func test_net_abuse_connect_limit_strikes_and_rpc_limit() -> void:
	var abuse := NetAbuse.new()
	var t0 := 1000
	for i in NetAbuse.CONNECT_LIMIT:
		assert_true(abuse.allow_connect("203.0.113.5", t0 + i * 100))
	assert_false(abuse.allow_connect("203.0.113.5", t0 + 1000),
		"connects beyond CONNECT_LIMIT inside window are blocked")
	assert_true(abuse.allow_connect("203.0.113.5", t0 + NetAbuse.CONNECT_WINDOW_MS + 2000),
		"connects allowed again after window expires")

	for i in NetAbuse.MAX_MALFORMED_STRIKES - 1:
		assert_false(abuse.add_malformed_strike(7))
	assert_true(abuse.add_malformed_strike(7), "kick triggered at MAX_MALFORMED_STRIKES")
	abuse.forget(7)
	assert_eq(abuse.strikes_of(7), 0, "forget clears peer strikes")

	for i in NetAbuse.RPC_LIMIT:
		assert_true(abuse.allow_rpc(9, "ask_insight", t0 + i * 10))
	assert_false(abuse.allow_rpc(9, "ask_insight", t0 + 500),
		"RPC flood blocked within rolling window")


func test_net_telemetry_high_ping_warn_and_kick() -> void:
	var tel := NetTelemetry.new()
	assert_eq(tel.check_peer_ping(4, 120, 0), "ok")
	assert_eq(tel.check_peer_ping(4, 650, 1000), "ok")
	assert_eq(tel.check_peer_ping(4, 650, 1000 + NetTelemetry.WARN_AFTER_MS), "warn")
	assert_eq(tel.check_peer_ping(4, 650, 1000 + NetTelemetry.WARN_AFTER_MS + 100), "high",
		"stays high after warning so server keeps high-ping banner lit")
	assert_eq(tel.check_peer_ping(4, 650, 1000 + NetTelemetry.KICK_AFTER_MS), "kick")
	assert_eq(tel.check_peer_ping(4, 80, 20000), "ok", "normal RTT resets high-ping timer")
	tel.reset()
	assert_eq(tel.ping_ms, 0)
	assert_eq(tel.server_tick_ms, 0.0)


func test_blow_news_and_receive_play_log_removed() -> void:
	assert_false(FileAccess.file_exists("res://scripts/core/blow_news.gd"))
	var net_src := FileAccess.get_file_as_string("res://scripts/core/net.gd")
	assert_false(net_src.contains("_receive_play_log"),
		"_receive_play_log must be removed to close the disk-fill vector")
	assert_false(net_src.contains("LOG_MAX_FILES"),
		"old client-uploaded log storage constants must be removed")
	assert_false(PerfRecorder.settings_changed("res://definitely_missing_file.cfg", 0))
