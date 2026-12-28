extends GutTest

## The F1 panel's way to a won or a lost match (MatchEnd.debug_win and debug_lose).

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


func _first_world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	assert_not_null(world, "no world was built")
	return world


## The F1 panel's win and loss go past every safety a wizard can be in, and both shapes.
func test_the_panels_win_beats_a_rival_in_any_safety() -> void:
	var world := await _first_world()
	var rivals := world.living()
	assert_gt(rivals.size(), 6, "a rival for each safety")
	rivals[0].take_damage(1)  # just struck
	rivals[1].untouchable = 30.0  # as after a second chance
	rivals[2].frozen_time = 30.0
	SecondChance.arm(rivals[3])
	rivals[4].veil = 3
	rivals[5].bear.begin()
	rivals[6].golem.begin()
	world.match_end.debug_win()
	assert_eq(world.living().size(), 0, "one was left standing")


func test_the_panels_loss_beats_a_person_in_any_safety() -> void:
	var world := await _first_world()
	SecondChance.arm(world.player)
	world.player.bear.begin()
	world.player.untouchable = 30.0
	world.match_end.debug_lose()
	assert_true(world.player.dead)


## A wizard another machine plays is that machine's to end.
func test_the_panels_win_leaves_a_likeness_as_it_is() -> void:
	var world := await _first_world()
	var other := world.living()[0]
	other.bear.begin()
	var had := other.max_stamina
	other.set_multiplayer_authority(2)
	world.match_end.debug_win()
	assert_true(other.bear.on, "its shape was ended")
	assert_eq(other.max_stamina, had, "its stamina was emptied")
