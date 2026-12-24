extends GutTest

## The places for sounds: the newest is heard, and what is out of hearing gives way first.


func test_a_sound_out_of_hearing_costs_no_heard_one_its_place() -> void:
	var camera := Camera2D.new()
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	add_child_autofree(camera)
	camera.make_current()
	await wait_process_frames(2)
	var near := camera.get_screen_center_position()
	var far := near + Vector2(5000.0, 0.0)
	var old := Sfx.cue("Thunderclap", "thunder", near)
	var unheard: Array[Node] = []
	for _i in Sfx.POLYPHONY - 1:
		unheard.append(Sfx.cue("Thunderclap", "thunder", far))
	assert_not_null(Sfx.cue("Ignite", "cast", near))
	assert_false(old.is_queued_for_deletion(), "the old one that is heard stays")
	assert_true(unheard[0].is_queued_for_deletion(), "one out of hearing went")
	for _i in Sfx.POLYPHONY:
		Sfx.cue("Thunderclap", "thunder", near)
	assert_null(Sfx.cue("Ignite", "cast", far), "all are heard: an unheard one gets no place")


func test_at_the_limit_the_oldest_sound_makes_room() -> void:
	var first := Sfx.cue("Thunderclap", "thunder")
	var second := Sfx.cue("Thunderclap", "thunder")
	Sfx.hold()  # (one held for a world being built gives up its place too)
	for _i in Sfx.POLYPHONY - 2:
		Sfx.cue("Thunderclap", "thunder")
	assert_not_null(Sfx.cue("Ignite", "cast"), "the newest is heard")
	assert_true(first.is_queued_for_deletion(), "and the oldest cut off")
	assert_false(second.is_queued_for_deletion(), "only it")
	for _i in Sfx.POLYPHONY:
		assert_not_null(Sfx.cue("Ignite", "cast"))
	Sfx.release()
