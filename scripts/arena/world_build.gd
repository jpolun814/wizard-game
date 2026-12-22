class_name WorldBuild
extends RefCounted

## How a world is put together: all at once, or, under the loading screen, a step a frame with the
## tree paused, so the screen goes on moving. The steps are the world's own (see Arena._ready); this
## runs them, waits for what they leave on threads, and keeps the slow parts of showing a new world
## (the wizards' pictures, the first drawing of the ground) out of any one frame.

## Said once the whole world is there and it may be played.
signal finished

## Set before the world is added under the loading screen.
var sliced := false
var done := false

var _world: World
var _waiting := Callable()  # true once what the last step left going is done
var _art_wanted := PackedStringArray()  # the wizards' pictures being read ahead
var _art: Array[Resource] = []  # and held until they are worn
var _hidden: Array[CanvasItem] = []  # pictures of the ground not yet shown


func _init(world: World) -> void:
	_world = world


func run(steps: Array[Callable]) -> void:
	for step: Callable in steps:
		step.call()
		if sliced:
			await _world.get_tree().process_frame
			while _waiting.is_valid() and not _waiting.call():
				await _world.get_tree().process_frame
			_waiting = Callable()
	if sliced:
		_world.get_tree().paused = false  # (a network game pauses it again until everyone is in)


func finish() -> void:
	done = true
	finished.emit()


## The next step is not run until `ready` answers true. Only a sliced build waits.
func wait_for(ready: Callable) -> void:
	_waiting = ready


## The pictures the wizards of this match wear, read on threads before any wizard is made: read as
## each one is made, they were the longest stall of the build.
func read_art() -> void:
	if not sliced:
		return
	for seat in World.WIZARDS:
		for path in PartFrames.files(Net.looks.style_of_seat(seat)["look"]):
			if not _art_wanted.has(path) and ResourceLoader.load_threaded_request(path) == OK:
				_art_wanted.append(path)
	wait_for(func() -> bool:
		for path in _art_wanted:
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return false
		return true)


func hold_art() -> void:
	for path in _art_wanted:
		_art.append(ResourceLoader.load_threaded_get(path))
	_art_wanted.clear()


## Once every wizard wears them.
func drop_art() -> void:
	_art.clear()


## The ground's steps. Its large pictures are drawn a frame each: all together, a castle's first
## drawing was a stall of its own. They are hidden in the frame they are made, so that they are not
## all drawn at once.
func ground_steps(raise_ground: Callable, ground: Callable) -> Array[Callable]:
	var hide_them := func() -> void:
		raise_ground.call()
		if not sliced:
			return
		for child: Node in (ground.call() as Node).get_children():
			if child is CaveDraw:
				child.hide()
				_hidden.append(child)
	return [hide_them, _show_ground]


## Called when the loading screen lifts off a world built under it.
func uncover() -> void:
	Sfx.release()
	Music.play_for(String(_world.state.plan()["biome"]))


# Shows one picture, and goes on showing one a frame while any is left.
func _show_ground() -> void:
	if _hidden.is_empty():
		return
	_hidden.pop_back().show()
	wait_for(func() -> bool:
		if _hidden.is_empty():
			return true
		_hidden.pop_back().show()
		return false)
