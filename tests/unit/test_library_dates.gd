extends GutTest


func test_a_match_is_dated_as_the_player_saw_it() -> void:
	var bias: int = Time.get_time_zone_from_system()["bias"]  # minutes from UTC
	# late on the 15th by the player's clock (early on it, east of Greenwich): the UTC date differs
	var local := Time.get_unix_time_from_datetime_dict(
		{"year": 2026, "month": 6, "day": 15, "hour": 23 if bias < 0 else 0, "minute": 30, "second": 0})
	assert_eq(LibraryScreen._date(int(local) - bias * 60), "15 Jun 2026")
