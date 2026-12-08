extends Node
## A check of a dedicated server that is already running (for example the Linux build in Docker): this machine joins it at
## 127.0.0.1 on the port WIZARD_PORT names, and reports whether the connection was made and kept for a while. Run it as a
## scene: godot --headless --path . tests/checks/join_check.tscn  (with WIZARD_PORT set to the server's port).

const HOLD_SECONDS := 15.0  # how long the connection must stay up to count as kept


func _ready() -> void:
	multiplayer.connected_to_server.connect(func() -> void: print("join check: connected"))
	multiplayer.connection_failed.connect(func() -> void: print("join check: connection failed"))
	var err := Net.join("127.0.0.1")
	print("join check: join asked, returned %d" % err)
	await get_tree().create_timer(3.0).timeout
	print("join check: in the room: scene '%s', roster %s, me %d" % [Net.scene, str(Net.roster), multiplayer.get_unique_id()])
	await get_tree().create_timer(HOLD_SECONDS - 3.0).timeout
	var status := multiplayer.multiplayer_peer.get_connection_status() if multiplayer.multiplayer_peer != null else -1
	var kept := status == MultiplayerPeer.CONNECTION_CONNECTED
	print("join check: kept after %d seconds: %s (status %d, id %d)" % [int(HOLD_SECONDS), str(kept), status, multiplayer.get_unique_id()])
	print("join check: " + ("PASSED" if kept else "FAILED"))
	get_tree().quit(0 if kept else 1)
