class_name SafeFile
extends RefCounted

## Saving a file of the player's so that it cannot be lost: the new contents are written beside it
## and renamed over it only when they are whole (as JsonLog packs a log), and a file that cannot be
## read is set aside under another name instead of being written over.

const PART := ".part"
const DAMAGED := ".damaged-"

# the paths whose unreadable file could not be moved away: writing to one would destroy it
static var _kept := {}


## Replaces the file at `path` with `bytes`. When that fails, the file there is as it was, or, where
## it had already been taken away for the new one, the new one is left beside it for `recover`.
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
	# (Godot's rename on Windows removes the old file before it moves the new one: with the old
	# one gone, the new one is the only copy)
	if error != OK and (FileAccess.file_exists(path) or not stored):
		DirAccess.remove_absolute(part)
	return error


## Finishes a save that stopped between the old file's removal and the new one's move into its
## place. Called before a saved file is read.
static func recover(path: String) -> void:
	if FileAccess.file_exists(path) or not FileAccess.file_exists(path + PART):
		return
	if DirAccess.rename_absolute(path + PART, path) != OK:
		_kept[path] = true
		push_error("%s could not be put back from %s: nothing is saved over it" % [path, path + PART])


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
