class_name SafeFile
extends RefCounted

## Saving a file of the player's so that it cannot be lost: the new contents are written beside it
## and renamed over it only when they are whole (as JsonLog packs a log), and a file that cannot be
## read is set aside under another name instead of being written over.

const PART := ".part"
const DAMAGED := ".damaged-"

# the paths whose unreadable file could not be moved away: writing to one would destroy it
static var _kept := {}


## Replaces the file at `path` with `bytes`. When that fails, the file there is as it was.
static func write(path: String, bytes: PackedByteArray) -> Error:
	if _kept.has(path):
		return ERR_FILE_CORRUPT
	var part := path + PART
	var file := FileAccess.open(part, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK:
		error = ERR_FILE_CANT_WRITE
	else:
		error = DirAccess.rename_absolute(part, path)
	if error != OK:
		DirAccess.remove_absolute(part)
	return error


## Moves a file that cannot be read out of the way of the next save, under a name no earlier one
## has. If it will not move, it is not written to again while the game runs.
static func set_aside(path: String) -> void:
	var n := 1
	while FileAccess.file_exists(path + DAMAGED + str(n)):
		n += 1
	var aside := path + DAMAGED + str(n)
	if DirAccess.rename_absolute(path, aside) == OK:
		push_error("%s could not be read: it is kept as %s and a new one is begun" % [path, aside])
	else:
		_kept[path] = true
		push_error("%s could not be read or moved: it is left alone and nothing is saved" % path)
