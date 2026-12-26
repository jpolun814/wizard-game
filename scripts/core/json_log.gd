class_name JsonLog
extends RefCounted

## A log in JSON Lines (jsonlines.org): one JSON object to a line, each with `t` (seconds), `type`
## and that type's own named fields. It is written plain, so
## a log cut short keeps every whole line, and once closed it is packed with Zstandard
## (`.jsonl.zst`) in the background (see LogWorker): the level is high (the project setting
## compression/formats/zstd/compression_level) and takes some seconds on a long match, which must
## not stop the game. `tools/log_reader.py` reads both.

const PLAIN := ".jsonl"
const PACKED := ".jsonl.zst"
# seconds unwritten before a plain log is taken to be left over (one being written is flushed every
# few seconds)
const LEFT_BEHIND := 120

static var _open := {}     # path -> true, for the logs this program is writing
static var _second := ""   # the time and program of the last name handed out (see stamp)
static var _named := 0     # how many names have been handed out for it

var path := ""
var _file: FileAccess


## The part of a log's name that sets it apart from every other begun: the time to the second, the
## process id (two programs may run on one machine) and, from the second name one program takes in a
## second, a number. Two logs of one name are one file, written by both at once.
static func stamp() -> String:
	var second := "%s_p%d" % [
		Time.get_datetime_string_from_system().replace(":", "-"),
		OS.get_process_id(),
	]
	_named = _named + 1 if second == _second else 1
	_second = second
	return second if _named == 1 else "%s_%d" % [second, _named]


## A new log at `base` (a path with no ending), or null if it cannot be written.
static func create(base: String) -> JsonLog:
	DirAccess.make_dir_recursive_absolute(base.get_base_dir())
	var file := FileAccess.open(base + PLAIN, FileAccess.WRITE)
	if file == null:
		return null
	var out := JsonLog.new()
	out.path = base + PLAIN
	out._file = file
	_open[out.path] = true
	return out


func write(t: float, type: String, fields := {}) -> void:
	if _file == null:
		return
	var record := {"t": snappedf(t, 0.01), "type": type}
	record.merge(fields)
	_file.store_line(JSON.stringify(record, "", false))


func flush() -> void:
	if _file != null:
		_file.flush()


func is_open() -> bool:
	return _file != null


## Where the log will be once it is packed.
func packed_path() -> String:
	return path.trim_suffix(PLAIN) + PACKED


## Ends the log and packs it in the background. `then` is called on the main thread with the packed
## file's path.
func close(then := Callable()) -> void:
	if _file == null:
		return
	_file.close()
	_file = null
	_open.erase(path)
	pack_in_background(path, then)


static func pack_in_background(plain: String, then := Callable()) -> void:
	LogWorker.add(plain, _pack.bind(plain, then))


## Keeps the logs of one kind in a folder under a number of bytes, removing the oldest first. It
## looks at every file, so it runs on a thread: hundreds of logs stalled the start of a world.
static func keep_under(folder: String, prefix: String, budget: int) -> void:
	LogWorker.add("%s/%s*" % [folder, prefix], _forget_old.bind(folder, prefix, budget))


static func _forget_old(folder: String, prefix: String, budget: int) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	var files: Array = []
	var total := 0
	for name in dir.get_files():
		if not name.begins_with(prefix) or not (name.ends_with(PLAIN) or name.ends_with(PACKED)):
			continue
		var path := "%s/%s" % [folder, name]
		var size := _size_of(path)
		files.append([FileAccess.get_modified_time(path), path, size])
		total += size
	files.sort()
	var i := 0
	while total > budget and i < files.size():
		DirAccess.remove_absolute(files[i][1])
		total -= int(files[i][2])
		i += 1


static func _size_of(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


## Packs the plain logs a program that stopped early left in a folder.
static func pack_leftovers(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	var now := Time.get_unix_time_from_system()
	for name in dir.get_files():
		var plain := "%s/%s" % [folder, name]
		if (name.ends_with(PLAIN) and not _open.has(plain) and now
				- FileAccess.get_modified_time(plain) > LEFT_BEHIND):
			pack_in_background(plain)


## Waits until every log being packed is done (for a tool that reads one).
static func wait() -> void:
	LogWorker.wait()


## The records of a log, plain or packed. A line not yet ended (the log is still being written, or
## was cut short) is left out.
static func read(from: String) -> Array[Dictionary]:
	var bytes := FileAccess.get_file_as_bytes(from)
	if from.ends_with(PACKED) and not bytes.is_empty():
		bytes = bytes.decompress(_unpacked_size(bytes), FileAccess.COMPRESSION_ZSTD)
	var out: Array[Dictionary] = []
	if bytes.is_empty():
		return out
	var lines := bytes.get_string_from_utf8().split("\n")
	# (what follows the last line's end: nothing, or a line not finished)
	lines.remove_at(lines.size() - 1)
	for line in lines:
		var record: Variant = JSON.parse_string(line)
		if record is Dictionary:
			out.append(record)
	return out


## The size a Zstandard frame says it unpacks to (RFC 8878, section 3.1.1: the frame header).
static func _unpacked_size(frame: PackedByteArray) -> int:
	var descriptor := frame[4]
	var single_segment := (descriptor >> 5) & 1
	var size_flag := descriptor >> 6
	var at: int = 5 + (1 - single_segment) + [0, 1, 2, 4][descriptor & 3]
	match size_flag:
		0:
			return frame[at]
		1:
			return frame.decode_u16(at) + 256
		2:
			return frame.decode_u32(at)
	return frame.decode_u64(at)


## The packed file is written beside the plain one under another name and renamed when it is whole,
## and only then is the plain one removed.
static func _pack(plain: String, then: Callable) -> void:
	var raw := FileAccess.get_file_as_bytes(plain)
	if raw.is_empty():
		DirAccess.remove_absolute(plain)
		return
	var packed := plain.trim_suffix(PLAIN) + PACKED
	var part := packed + ".part"
	var file := FileAccess.open(part, FileAccess.WRITE)
	if file == null:
		return
	file.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or DirAccess.rename_absolute(part, packed) != OK:
		return
	DirAccess.remove_absolute(plain)
	if then.is_valid():
		then.call_deferred(packed)
