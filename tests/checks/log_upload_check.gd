extends Node

## A packed play log is kept by the machine that keeps the game in a folder of its own (not the folder a person's recording is made in), and the
## sender deletes its file once it is told the log is kept.

func _ready() -> void:
	var ok := true
	var dir := "user://log_upload_check"
	var log := JsonLog.create(dir + "/net_check")
	log.write(0.0, "head", {"seed": 5})
	log.write(0.1, "end")
	var told: Array[String] = []
	log.close(func(at: String) -> void: told.append(at))
	JsonLog.wait()
	var local := dir + "/net_check" + JsonLog.PACKED
	await get_tree().process_frame
	ok = ok and told == [local]  # (a network game sends the packed log from here)
	var packed := FileAccess.get_file_as_bytes(local)
	ok = ok and packed.size() > 4 and packed.decode_u32(0) == 0xFD2FB528  # a real Zstandard file, which any tool can open
	var name := "check_log" + JsonLog.PACKED
	Net._keep_play_log(name, packed, 7)
	var kept := "%s/peer7_%s" % [Net.LOG_DIR, name]
	ok = ok and FileAccess.file_exists(kept)
	ok = ok and Net.LOG_DIR != "user://match_logs"
	if FileAccess.file_exists(kept):
		var back := JsonLog.read(kept)
		ok = ok and back.size() == 2 and back[0]["type"] == "head" and int(back[0]["seed"]) == 5 and back[1]["type"] == "end"
		DirAccess.remove_absolute(kept)
	Net._logs_sent[name] = local
	Net._play_log_kept(name)  # the other machine says it has it
	ok = ok and not FileAccess.file_exists(local) and not Net._logs_sent.has(name)
	print("PASS play logs are packed, kept apart and deleted when kept" if ok else "FAIL play log upload")
	CheckEnd.quit(self)
