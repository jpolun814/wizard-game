extends GutTest

## The peaks' second range stands behind the ground with no sky under it (#312).


## The most the ground under any ridge of these mountains stands below the foot of its rock.
func _short(floors: PackedInt32Array, ridges: Array) -> float:
	var short := 0.0
	for ridge: PackedVector2Array in ridges:
		var rock := MountainRidges.rock_of(ridge, floors, 32.0)
		var foot := rock[rock.size() - 1].y
		for column in range(int(ridge[0].x / 32.0), int(ridge[ridge.size() - 1].x / 32.0) + 1):
			short = maxf(short, floors[column] * 32.0 - foot)
	return short


func test_a_ridge_over_a_deep_valley_reaches_its_floor() -> void:
	var floors := PackedInt32Array()
	floors.resize(60)
	floors.fill(50)
	for column in range(25, 35):
		floors[column] = 70
	var ridge := PackedVector2Array([Vector2(10, 50) * 32.0, Vector2(20, 46) * 32.0,
		Vector2(40, 46) * 32.0, Vector2(50, 50) * 32.0])
	assert_eq(_short(floors, [ridge]), 0.0)


func test_no_sky_shows_under_a_ridge_of_any_mountains() -> void:
	var short := 0.0
	for width: int in [240, 340, 560]:
		for seed_value in 10:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var floors: PackedInt32Array = SurfaceGen.build(width, "mountains", rng)["floor"]
			short = maxf(short, _short(floors, MountainRidges.plan(floors, SurfaceGen.MARGIN,
				seed_value + 53, 32.0)))
	assert_eq(short, 0.0, "pixels of sky under a ridge")
