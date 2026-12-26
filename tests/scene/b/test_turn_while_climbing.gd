extends GutTest

## An AI wizard taking hold of a vine takes no step to turn toward its rival: a step sideways lets
## go of a vine, and it stood at the foot of one stepping off and back for as long as its rival was
## behind it, to drowning where the vine came up out of a jungle pool (#250).

var _host: MatchHost


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_no_step_toward_a_rival_behind_it_while_it_takes_hold() -> void:
	_host = TestWorlds.host(self)
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	var rival: Wizard = world.rivals[0]
	for _frame in 120:
		await get_tree().physics_frame
	assert_true(rival.is_on_floor(), "it stands")
	var brain := rival.brain
	world.player.global_position = rival.global_position + Vector2(300.0, 0.0)
	brain.opponent = world.player
	var foes: Array[Dictionary] = [{"w": world.player}]
	brain.picture.foes = foes
	rival.facing = -signf(brain.sight.seen_center(world.player).x - rival.global_position.x)
	rival.pad.walk = 0.0
	rival.pad.climb = true
	brain.turn_to_rival()
	assert_eq(rival.pad.walk, 0.0, "it holds still to take the vine")
	rival.pad.climb = false
	brain.turn_to_rival()
	assert_ne(rival.pad.walk, 0.0, "with no vine to take it turns as before")
