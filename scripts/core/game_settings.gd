class_name GameSettings
extends RefCounted

## What this machine's player has chosen about sound, the window and the cut-scenes, kept in
## `user://options.cfg` so it is there next time.
## Everything here is about the one machine: in a network game each person plays by their own
## choices. Nothing reads the file until `load_saved`
## is called (the sound autoload does it at start-up), so an AI tool, which never calls it, always
## sees
## the plain defaults.

const WINDOWED := 0
const FULLSCREEN := 1
const BORDERLESS := 2
const FRAME_CAPS := [0, 60, 120, 144]  # frames a second the game may draw at most; 0 is no limit
const DEFAULTS := {
	"master": 1.0, "effects": 1.0, "music": 1.0,
	"window": WINDOWED, "vsync": true, "frame_cap": 0,
	"skip_opening": false, "skip_ending": false,
	# the small fps counter in the corner (K turns it on and off; see PerfRecorder)
	"perf_counter": false,
	# after a match in a network game, how this person played is sent to the machine that keeps the
	# game (see MatchRecorder)
	"share_logs": true,
	# write match & performance logs during real matches (on by default; turn off on slower PCs)
	"record_logs": true,
	# the level the person last set on the waiting room's wall of crystals, so it is there when they
	# come back (0: none yet, the rating is used)
	"wall_level": 0,
	# the wizard this person plays (see WizardLook); no look chosen yet is ""
	"look": "",
	# saved favorite wizard looks in the character creator (array of PartsLook strings)
	"favorite_looks": [],
	# optional remote server address (empty = launch local loopback --netserver automatically)
	"server_address": "",
}

const PATH := "user://options.cfg"  # the file the choices are kept in
static var values: Dictionary = DEFAULTS.duplicate()
static var _window_applied := -1  # the screen choice last put to work; -1 before any


static func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS[key])


static func set_value(key: String, value: Variant) -> void:
	values[key] = value
	apply()
	save()


## How skilled an AI wizard is before it is given a level (see WizardBrain.skill and BrainLevel: the
## waiting room's wall sets the level, and there is no setting for it).
static func rival_skill() -> float:
	return 0.65


static func skip_opening() -> bool:
	return get_value("skip_opening")


static func skip_ending() -> bool:
	return get_value("skip_ending")


static func load_saved(force := false) -> void:
	if not force and _under_tool():
		apply()  # an AI tool sees the plain defaults, not what the person at this machine has chosen
		return
	var file := ConfigFile.new()
	SafeFile.recover(PATH)
	if FileAccess.file_exists(PATH):
		if file.load(PATH) == OK:
			for key: String in DEFAULTS:
				values[key] = _of_the_right_kind(file.get_value("options", key, DEFAULTS[key]),
					DEFAULTS[key])
		else:
			SafeFile.set_aside(PATH)
	apply()


## A saved choice is used only if it is the kind of value the choice is (a damaged or hand-edited
## file may hold text where a volume goes): otherwise the default stands.
static func _of_the_right_kind(value: Variant, default: Variant) -> Variant:
	if typeof(value) == typeof(default):
		return value
	if typeof(default) == TYPE_FLOAT and typeof(value) == TYPE_INT:
		return float(value)  # (a volume written as 1)
	return default


static func _under_tool() -> bool:
	for arg in OS.get_cmdline_args():
		if arg.contains("ai_tools/"):
			return true
	return false


static func save() -> void:
	# an AI tool must never write over what the person at this machine chose
	if _under_tool() and PATH == "user://options.cfg":
		return
	var file := ConfigFile.new()
	for key: String in values:
		file.set_value("options", key, values[key])
	var error := SafeFile.write(PATH, file.encode_to_text().to_utf8_buffer())
	if error != OK:
		push_error("the settings could not be saved (%s)" % error_string(error))


## The loudness in decibels of a volume choice ("master", "effects" or "music"), for its bus.
static func bus_db(key: String) -> float:
	return linear_to_db(maxf(float(get_value(key)), 0.0001))


## Puts the choices to work: the volumes on the sound buses, the window's mode, and whether frames
## wait for the screen. The effects bus alone is written by Sfx, every frame, because Silence
## fades it from the chosen volume.
static func apply() -> void:
	AudioServer.set_bus_volume_db(0, bus_db("master"))
	var music := AudioServer.get_bus_index("Music")
	if music >= 0:
		AudioServer.set_bus_volume_db(music, bus_db("music"))
	var wanted := int(get_value("window"))
	# only a change to the screen choice touches the window: a window the player maximised stays as it
	# is
	if wanted != _window_applied:
		var mode := DisplayServer.WINDOW_MODE_WINDOWED
		if wanted == FULLSCREEN:
			mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		elif wanted == BORDERLESS:
			mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		if _window_applied != -1 or wanted != WINDOWED:
			DisplayServer.window_set_mode(mode)
		_window_applied = wanted
	Engine.max_fps = int(FRAME_CAPS[clampi(int(get_value("frame_cap")), 0, FRAME_CAPS.size() - 1)])
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if get_value("vsync") else DisplayServer.VSYNC_DISABLED
	)
