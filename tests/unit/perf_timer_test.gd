extends GdUnitTestSuite
## PerfTimer (scripts/core/perf_timer.gd): what the performance recorder reads about the parts of the game. Begin and end add up, a name that was
## not begun is ignored, and nothing is timed while no recorder is attached.


func before_test() -> void:
	PerfTimer.reset()
	PerfTimer.active = true


func after_test() -> void:
	PerfTimer.reset()
	PerfTimer.active = false


func test_begin_and_end_add_up_to_the_time_between() -> void:
	PerfTimer.begin(&"unit_part")
	OS.delay_msec(20)
	PerfTimer.end(&"unit_part")
	var frame := PerfTimer.take_frame()
	assert_bool(frame.has(&"unit_part")).is_true()
	assert_int(int(frame[&"unit_part"])).is_greater_equal(15000)  # microseconds: at least about 15 ms of the 20 ms slept


func test_parts_begun_again_in_a_frame_are_added() -> void:
	for i in 2:
		PerfTimer.begin(&"unit_twice")
		OS.delay_msec(10)
		PerfTimer.end(&"unit_twice")
	var total := int(PerfTimer.take_frame()[&"unit_twice"])
	assert_int(total).is_greater_equal(18000)


func test_a_name_that_was_not_begun_is_ignored() -> void:
	PerfTimer.end(&"unit_never_begun")
	assert_bool(PerfTimer.take_frame().has(&"unit_never_begun")).is_false()


func test_nothing_is_timed_when_no_recorder_is_attached() -> void:
	PerfTimer.active = false
	PerfTimer.begin(&"unit_off")
	OS.delay_msec(5)
	PerfTimer.end(&"unit_off")
	assert_bool(PerfTimer.take_frame().has(&"unit_off")).is_false()


func test_taking_the_frame_clears_it() -> void:
	PerfTimer.begin(&"unit_clear")
	PerfTimer.end(&"unit_clear")
	PerfTimer.take_frame()
	assert_bool(PerfTimer.take_frame().has(&"unit_clear")).is_false()


func test_a_part_inside_another_is_not_counted_twice() -> void:
	PerfTimer.begin(&"unit_outer")
	OS.delay_msec(10)
	PerfTimer.begin(&"unit_inner")
	OS.delay_msec(20)
	PerfTimer.end(&"unit_inner")
	OS.delay_msec(10)
	PerfTimer.end(&"unit_outer")
	var frame := PerfTimer.take_frame()
	assert_int(int(frame[&"unit_inner"])).is_greater_equal(18000)
	assert_int(int(frame[&"unit_inner"])).is_less(28000)  # its own time, about 20 ms
	assert_int(int(frame[&"unit_outer"])).is_greater_equal(16000)
	assert_int(int(frame[&"unit_outer"])).is_less(26000)  # about 20 ms of its own: the 20 ms inside is not in it
