class_name BrainBreath
extends RefCounted

## An AI wizard's breath under water: where the nearest air is, how long it is to there, and what
## being out of breath would take from it. A breath run out is harm like any other, by the figures
## the game itself goes by (Lungs), and is counted into every place it could go (see BrainPlaces).

var brain: WizardBrain
var wizard: Wizard
var _air := Vector2.INF  # where its body would breathe, when it last looked


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Whether its head is under and it will need to come up: the Blessing of the Deep Breath is a
## breath too, which runs out, and stone does not breathe.
func holding() -> bool:
	return wizard.lungs.submerged() and not wizard.golem.on


## Looks where the nearest air is, for all that is asked until it looks again.
func look() -> void:
	_air = nearest_air(wizard.center()) if holding() else Vector2.INF


## Where its feet would be, breathing there.
func up() -> Vector2:
	return _air - WizardShow.center_offset()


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
	var at := there + WizardShow.center_offset()
	if (at.is_equal_approx(_air)
			or there.y - Wizard.BODY_HEIGHT + Lungs.HEAD_BELOW <= wizard.lungs.surface()):
		# (it breathes there: it is without only on the way)
		return Lungs.DROWN_RATE * maxf(seconds(wizard.center(), at) - left(), 0.0)
	return Lungs.DROWN_RATE * maxf(under + seconds(at, _air) - left(), 0.0)


## The same for going up at once.
func lost_going_up() -> float:
	return lost(up(), 0.0) if _air != Vector2.INF else 0.0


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
