extends GutTest

## The host a test builds its worlds under (TestWorlds).


## A test's host leaves the match recorder as it found it.
func test_a_tests_host_gives_the_recorder_back() -> void:
	var was := MatchRecorder.silent
	MatchRecorder.silent = false
	var other := TestWorlds.host(self)
	assert_true(MatchRecorder.silent, "quiet while it stands")
	other.free()
	assert_false(MatchRecorder.silent, "as it was")
	MatchRecorder.silent = was
