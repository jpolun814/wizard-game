extends CreatureStage

## What a stream, a wind and a tether do to what they touch.


## The jet pushes a boulder once each time it works, however many drops are on it, as it pushes a
## body.
func test_water_jet_pushes_a_boulder_once_a_tick() -> void:
	var speeds := []
	for drops: int in [1, 18]:
		var rock := Boulder.new()
		rock.gravity_scale = 0.0
		rock.position = _spot + Vector2(0.0, -200.0)
		_lab.add_child(rock)
		var jet := WaterJet.new()
		jet.dice = _lab.state.dice.branch()
		jet.caster = _lab.player
		_lab.add_child(jet)
		jet.set_physics_process(false)
		for k in drops:
			jet._drops.append({"pos": rock.position + Vector2(-20.0, 0.0), "vel": Vector2.RIGHT, "age": 0.1,
				"life": 1.0, "size": 1.0, "stopped": k % 2 == 1})
		await wait_physics_frames(1)
		jet._work()
		await wait_physics_frames(2)
		speeds.append(rock.linear_velocity.length())
		rock.free()
		jet.free()
	assert_gt(speeds[0], 100.0)
	assert_almost_eq(speeds[1], speeds[0], 5.0)
