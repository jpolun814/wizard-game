extends Node
## Plays several checks one after another in this one game, so that the game (about four seconds of starting up) is started once for all of them.
##
##     godot --headless --fixed-fps 60 --path . tests/tools/batch_run.tscn -- checks=menu_check,settings_check
##
## Each check is made as its scene, played to its end (it says so through CheckEnd), freed, and the next begins from the same dice. The lines it prints between
## "##### begin NAME" and "##### end NAME CODE SECONDS" are that check's own: tools/run_checks.py cuts them apart and judges each as if it had run alone.
## Whether a check comes out the same in a batch as alone is proved for every check in the batch (`run_checks.py --prove-batches`), not assumed.

var _over := false
var _code := 0


func _ready() -> void:
	await get_tree().process_frame  # (the window's root is busy setting up its children until the first frame)
	var names := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("checks="):
			names = argument.trim_prefix("checks=").split(",", false)
	var worst := 0
	for name in names:
		var code := await _play(name)
		worst = maxi(worst, code)
	get_tree().quit(worst)


## Plays one check to its end and returns its exit code (1 when it could not be made at all).
func _play(name: String) -> int:
	print("##### begin %s" % name)
	var started := Time.get_ticks_msec()
	var scene: PackedScene = load("res://tests/checks/%s.tscn" % name)
	var code := 1
	if scene == null:
		print("FAILED: the scene of %s would not load" % name)
	else:
		_before()
		var check: Node = scene.instantiate()
		_over = false
		get_tree().root.set_meta(CheckEnd.BATCH, self)
		get_tree().root.add_child(check)
		get_tree().current_scene = check
		while not _over:
			await get_tree().process_frame
		code = _code
		get_tree().root.remove_meta(CheckEnd.BATCH)
		check.queue_free()
		get_tree().current_scene = null
		await get_tree().process_frame
		await get_tree().process_frame
	print("##### end %s %d %.1f" % [name, code, (Time.get_ticks_msec() - started) / 1000.0])
	return code


## What a check that ran before may have left changed, put back as a game starts it.
func _before() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	seed(OS.get_environment("WIZARD_SEED").to_int())  # (what SteadyRun does as the game starts)


## A check calls this (through CheckEnd) when it is over.
func ended(_check: Node, code: int) -> void:
	_over = true
	_code = code
