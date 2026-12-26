class_name SkyBrain
extends WizardBrain

## A rival wizard's mind in the sky world, where nobody walks: it flies. It is the ordinary brain,
## deciding by the same scores; only the places it can make for
## (any way through the air: `SkyPlaces`) and the errands it can have (no map of ways: `SkyGoals`)
## are its own.

# where it has felt the end of the sky (the sky has no walls to see: it simply stops there)
var _felt_left := -INF
var _felt_right := INF
var _felt_top := -INF
var _felt_bottom := INF


func _new_places() -> BrainPlaces:
	return SkyPlaces.new(self, wizard)


func _new_goals() -> BrainGoals:
	return SkyGoals.new(self, wizard)


func think(delta: float) -> void:
	_unthought += delta
	_slow_wait += 1
	if allow_slow and _slow_wait >= THINK_EVERY:
		_think_slowly(_unthought)
		_unthought = 0.0
		_slow_wait = 0
	_think_quickly(delta)


func _think_slowly(delta: float) -> void:
	_feet_free = false
	if dormant:
		wizard.pad.walk = 0.0
		wizard.pen.drop()
		return
	picture.forget_gone()
	_run_clocks(delta)
	_sense(delta)
	feel_the_edge()
	travel.read_page_underfoot()
	if chant.is_typing():
		chant.while_typing()
		return
	goals.tick()
	_use_hands()
	_feet_free = true


func _think_quickly(delta: float) -> void:
	picture.forget_gone()  # (its feet may choose a place between two looks about)
	chant.type_tick(delta)
	go.tick_thought(delta)
	if not _feet_free:
		return
	var way := Vector2.ZERO
	if settle <= 0.0 and not hand.hold_still > 0.0:
		places.step(delta)
		way = (places as SkyPlaces).heading()
	# (the same share of its pace both ways: what slows it slows the whole flight)
	WizardMotion.walk(wizard, way.x * WizardMotion.walking_speed(wizard))
	# a wizard that wants to stay level leans a little against the drift, or it would sink off the
	# place it is going to
	var level := -Wizard.FLY_DRIFT / WizardMotion.flying_speed(wizard)
	wizard.pad.fly = level if absf(way.y) < 0.05 else way.y
	if absf(way.x) <= 0.05 and settle <= 0.0 and not hand.hold_still > 0.0:
		# (it faces the way it flies, and turns to its rival by a step toward them while it hangs)
		turn_to_rival()


## What it has felt: the end of the sky pushed it back, as a wall does a walker.
func feel_the_edge() -> void:
	var at := wizard.global_position
	if wizard.edge_touch.x > 0.0:
		_felt_right = at.x
	elif wizard.edge_touch.x < 0.0:
		_felt_left = at.x
	if wizard.edge_touch.y > 0.0:
		_felt_bottom = at.y
	elif wizard.edge_touch.y < 0.0:
		_felt_top = at.y


## The room it takes the sky to have: as far as the screen can show the world (what a
## person sees the view stop at), and no farther than an end it has felt. The edge itself
## is not read.
func air_box() -> Rect2:
	var shown: Rect2 = (wizard.get_parent() as Arena).view_limits
	var left := maxf(shown.position.x, _felt_left)
	var top := maxf(shown.position.y, _felt_top)
	var right := minf(shown.end.x, _felt_right)
	var bottom := minf(shown.end.y, _felt_bottom)
	return Rect2(left, top, maxf(right - left, 1.0), maxf(bottom - top, 1.0))


## The screen does not fall with a wizard that flies, so the view's own motion is all that
## bends a stroke here (see BrainHand.drag_ok).
func drag_gravity() -> float:
	return 0.0


func status() -> String:
	return "sky:" + goal
