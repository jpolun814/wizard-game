class_name LocalServer
extends RefCounted

## Manages a headless loopback `--netserver` child process for offline/fallback play (#475 Phase D).
## Spawns the same authoritative server code bound to `127.0.0.1:<ephemeral port>` with `--local`
## so solo play runs the exact same prediction, snapshot, interest, and casting pipeline as online
## play, while allowing local-only pause and guaranteeing clean process teardown on quit.

var pid := -1
var port := 0


## Picks an unused ephemeral UDP port on loopback (`127.0.0.1`).
static func pick_port() -> int:
	var udp := PacketPeerUDP.new()
	var err := udp.bind(0, "127.0.0.1")
	if err != OK:
		return 0
	var chosen := udp.get_local_port()
	udp.close()
	return chosen


## Builds the command-line arguments to launch this executable (or editor project) as a headless
## loopback dedicated server.
static func build_args(listen_port: int) -> PackedStringArray:
	var args := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		args.append("--path")
		args.append(ProjectSettings.globalize_path("res://"))
	args.append_array([
		"--",
		"--netserver",
		"--bind=127.0.0.1",
		"--port=%d" % listen_port,
		"--local",
	])
	return args


## Reads `--port=<n>` from user cmdline args, falling back to `WIZARD_PORT` env var or default.
static func port_from_args(default_port: int) -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			var value := arg.substr(7)
			if value.is_valid_int() and value.to_int() > 0:
				return value.to_int()
	var named := OS.get_environment("WIZARD_PORT")
	return named.to_int() if named != "" else default_port


## Reads optional `--bind=<ip>` from user cmdline args (e.g. `127.0.0.1` for local loopback).
static func bind_ip_from_args() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--bind="):
			return arg.substr(7).strip_edges()
	return ""


## Reads optional `--seed=<n>` from user cmdline args, or -1 to roll a random seed (#474).
static func seed_from_args() -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var value := arg.substr(7)
			return value.to_int() if value.is_valid_int() else -1
	return -1


## True when a spawned loopback server process is still alive.
func is_running() -> bool:
	return pid > 0 and OS.is_process_running(pid)


## Starts a loopback `--netserver` child process on an ephemeral port. Returns OK on success.
func start() -> Error:
	stop()
	var chosen := pick_port()
	if chosen <= 0:
		return ERR_CANT_CREATE
	var exe := OS.get_executable_path()
	if exe == "":
		return ERR_FILE_NOT_FOUND
	var args := build_args(chosen)
	var child := OS.create_process(exe, args, false)
	if child <= 0:
		return ERR_CANT_CREATE
	pid = child
	port = chosen
	return OK


## Waits briefly for a gracefully shutting-down child process to exit before force-killing.
func stop(grace_ms := 0) -> void:
	if pid > 0:
		var deadline := Time.get_ticks_msec() + grace_ms
		while grace_ms > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
			OS.delay_msec(20)
		if OS.is_process_running(pid):
			OS.kill(pid)
	pid = -1
	port = 0


## Detaches the spawned child PID after a graceful shutdown RPC so ENet can flush before exit.
## The child self-quits on `_shutdown_local` or on disconnect.
func release() -> void:
	pid = -1
	port = 0
