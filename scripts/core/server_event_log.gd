class_name ServerEventLog
extends RefCounted

## Structured JSONL event log written by the dedicated server (`#475 Phase E`).
## Records connects (UUID + IP), disconnects, malformed packets, kicks, rate limits, high-ping
## warnings/kicks, and client snaps so operators can audit matches without client-uploaded logs.

static var folder := "user://server_logs"
var _file: FileAccess
var _path := ""


## Opens a new timestamped JSONL log file under `dir_path`. Returns OK on success.
func open(dir_path := "") -> Error:
	close()
	var target_dir := dir_path if dir_path != "" else folder
	var err := DirAccess.make_dir_recursive_absolute(target_dir)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	_path = "%s/events_%s.jsonl" % [target_dir, JsonLog.stamp()]
	_file = FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		_path = ""
		return FileAccess.get_open_error()
	return OK


## Current log file path, or empty when closed.
func path() -> String:
	return _path


## True while the event log is open and writable.
func is_open() -> bool:
	return _file != null


## Writes one structured JSONL event line and flushes it so crashes never drop recent events.
func record(kind: String, fields := {}) -> void:
	if _file == null:
		return
	var row := {"t": Time.get_datetime_string_from_system(true), "event": kind}
	for key: Variant in fields:
		row[String(key)] = fields[key]
	_file.store_line(JSON.stringify(row))
	_file.flush()


## Closes the open file handle.
func close() -> void:
	if _file != null:
		_file.close()
		_file = null
