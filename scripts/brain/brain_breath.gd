class_name BrainBreath
extends RefCounted

## An AI wizard's breath under water: where the nearest air is, how long it is to there, and what
## being out of breath would take from it. A breath run out is harm like any other, by the figures
## the game itself goes by (Lungs), and is counted into every place it could go (see BrainPlaces)
## and into every stroke it would stop its swim for (see HandOptions).

const STEP := 0.05  # how finely a stop is followed (a computing budget)

var brain: WizardBrain
var wizard: Wizard
var _air := Vector2.INF  # where its body would breathe, when it last looked


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Whether its head is under and its breath runs down there. (Stone does not breathe.)
func holding() -> bool:
	return wizard.lungs.submerged() and not wizard.golem.on


## Looks where the nearest air is, for all that is asked until it looks again.
func look() -> void:
	_air = nearest_air(wizard.center()) if holding() else Vector2.INF


## Where its feet would be, breathing there.
func up() -> Vector2:
	return _air - WizardShow.center_offset(wizard)


## The seconds a swim takes from one point to another: the way across and then up or down, which it
## may have to take, at the pace strokes come to between them.
static func seconds(from: Vector2, to: Vector2) -> float:
	return ((absf(to.x - from.x) + absf(to.y - from.y))
			/ (Wizard.SWIM_STROKE - Wizard.SWIM_GRAVITY * Wizard.STROKE_EVERY * 0.5))


## The maximum stamina it would lose to having no breath, being about a place (feet) for so many
## seconds from now and only then going up for air. The way up from there counts, as it cannot be
## left out: that is what makes a breath that would only just last worth going up on.
func lost(there: Vector2, under: float) -> float:
	if _air == Vector2.INF:
		return 0.0
	var at := there + WizardShow.center_offset(wizard)
	if (at.is_equal_approx(_air)
			or there.y - FormBody.height(FormBody.of(wizard)) + Lungs.HEAD_BELOW <= wizard.lungs.surface()):
		# (it breathes there: it is without only on the way)
		return Lungs.DROWN_RATE * maxf(seconds(wizard.center(), at) - left(), 0.0)
	return Lungs.DROWN_RATE * maxf(under + seconds(at, _air) - left(), 0.0)


## The same for going up at once.
func lost_going_up() -> float:
	return lost(up(), 0.0) if _air != Vector2.INF else 0.0


## What standing for so many seconds to draw would take from it, over going up at once. A body
## out of its depth takes no stroke meanwhile: it goes on up from the last one, then sinks, as far
## as the bed; its lungs fill only while its head is out; and from there it has all the way up to
## swim. None of that costs anything to one with breath to spare.
func lost_by_stopping(seconds_stopped: float) -> float:
	var surface := wizard.lungs.surface()
	if surface == INF or wizard.golem.on:
		return 0.0
	var here := wizard.global_position
	var middle := WizardShow.center_offset(wizard)
	# feet under this: head under
	var under_below := surface + FormBody.height(FormBody.of(wizard)) - Lungs.HEAD_BELOW
	var fall_most := bed()
	var breath_left := left()
	var drowned := 0.0
	var feet := here
	var passed := 0.0
	while passed < seconds_stopped:
		var step := minf(STEP, seconds_stopped - passed)
		passed += step
		feet.y = here.y + minf(sunk(wizard.velocity.y, passed).x, fall_most)
		if feet.y > under_below:
			drowned += maxf(step - breath_left, 0.0)
			breath_left = maxf(breath_left - step, 0.0)
		else:
			breath_left = minf(breath_left + step * Lungs.BREATH * 2.0, maxf(breath_left, Lungs.BREATH))
	var worked: Dictionary = brain.notice.worked()  # (the same for every stroke it weighs in a look)
	if not worked.has("air"):
		worked["air"] = nearest_air(here + middle)
	var air: Vector2 = worked["air"]
	var at_once := maxf(seconds(here + middle, air) - left(), 0.0) if here.y > under_below else 0.0
	if feet.y > under_below:
		drowned += maxf(seconds(feet + middle, air) - breath_left, 0.0)
	return Lungs.DROWN_RATE * maxf(drowned - at_once, 0.0)


## How far under it the bed is: none when it stands on it.
func bed() -> float:
	var worked: Dictionary = brain.notice.worked()
	if not worked.has("bed"):
		worked["bed"] = 0.0 if wizard.is_on_floor() else brain.ground.drop_below()
	return worked["bed"]


## How far a body out of its depth has come down, and how fast it is then sinking, so many seconds
## after its last stroke left it going at `speed` (down is positive): see WizardMotion.fall.
static func sunk(speed: float, after: float) -> Vector2:
	var pull := Wizard.SWIM_GRAVITY * signf(Wizard.SINK_SPEED - speed)
	var turning := minf(after, (Wizard.SINK_SPEED - speed) / pull) if pull != 0.0 else 0.0
	var then := speed + pull * turning
	return Vector2((speed + then) * 0.5 * turning + then * (after - turning), then)


## The seconds it can still be under. (The Deep Breath leaves the lungs full when it ends.)
func left() -> float:
	return wizard.lungs.air + maxf(wizard.deep_breath_time, 0.0)


## The nearest air from under the water: the surface straight over it when nothing solid is in the
## way, else over open water a little to one side,
## or an air pocket (AirPocket) if one is nearer.
func nearest_air(here: Vector2) -> Vector2:
	var top := wizard.lungs.surface()
	if top == INF:
		return here  # (in no water: it is breathing)
	var best := Vector2.INF
	var half := wizard.eyes.rect().size.x * 0.5  # as far to either side as it can see
	for dx: float in [0.0, -0.15 * half, 0.15 * half, -0.35 * half, 0.35 * half, -0.6 * half,
		0.6 * half, -half, half]:
		var below := Vector2(here.x + dx, here.y)
		var over := Vector2(below.x, top - 30.0)  # (its head out of the water)
		if (dx == 0.0 or brain.danger.clear_line(here, below)) and brain.danger.clear_line(below, over):
			best = over
			break
	for pocket: Sighting in brain.notice.known(&"air_pockets"):
		var inside := pocket.global_position + Vector2(0.0, -(pocket.facts["size"] as Vector2).y * 0.5)
		if not brain.danger.clear_line(here, inside):
			# (a pocket behind a wreck's hull is no use: it is reached round the hull, not through it)
			continue
		if best == Vector2.INF or here.distance_to(inside) < here.distance_to(best):
			best = inside
	return best if best != Vector2.INF else Vector2(here.x, top - 30.0)
