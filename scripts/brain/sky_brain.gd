class_name SkyBrain
extends WizardBrain

## A rival wizard's mind in the sky world, where nobody walks: it flies. It is the ordinary brain, deciding by the same scores; only the places it can make for
## (any way through the air: `SkyPlaces`) and the errands it can have (no map of ways: `SkyGoals`) are its own.


func _new_places() -> BrainPlaces:
	return SkyPlaces.new(self, wizard)


func _new_goals() -> BrainGoals:
	return SkyGoals.new(self, wizard)


func think(delta: float) -> void:
	if dormant:
		wizard.pad.walk = 0.0
		wizard.pen.drop()
		return
	picture.forget_gone()
	_run_clocks(delta)
	_sense(delta)
	travel.read_page_underfoot()
	if chant.is_typing():
		chant.while_typing()
		return
	goals.tick()
	_use_hands()
	var way := Vector2.ZERO
	if settle <= 0.0 and not hand.hold_still > 0.0:
		places.step(delta)
		way = (places as SkyPlaces).heading()
	wizard.walk(way.x * Wizard.FLY_SPEED)
	# a wizard that wants to stay level leans a little against the drift, or it would sink off the place it is going to
	wizard.pad.fly = -Wizard.FLY_DRIFT / Wizard.FLY_SPEED if absf(way.y) < 0.05 else way.y
	if absf(way.x) > 0.05 and not wizard.pen.active():
		wizard.facing = signf(way.x)
	elif not picture.foes.is_empty() and opponent != null:
		var side := signf(sight.seen_center(opponent).x - wizard.global_position.x)
		wizard.facing = side if side != 0.0 else wizard.facing


## The screen does not fall with a wizard that flies, so the view's own motion is all that bends a stroke here (see BrainHand.drag_ok).
func drag_gravity() -> float:
	return 0.0


func status() -> String:
	return "sky:" + goal
