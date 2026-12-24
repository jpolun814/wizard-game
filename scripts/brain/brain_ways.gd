class_name BrainWays
extends RefCounted

## The ways on foot an AI wizard has worked out over the ground it has seen, to pages and to places
## to look at, and the paying for them: a search is paid for out of the match's budget, as planning
## is, so a busy world does not have every brain search for every page in one tick (time slicing).
## What is not paid for yet is told apart from what has no way to it: the budget makes an answer
## later, never another answer.

# what one search of the ground it has seen takes of the match's budget (see PlanBudget): a search
# was timed at 6 to 15 ms in a busy jungle, a unit of the budget at about 0.2 ms
# (60 units starved a wizard in the ocean soak: a search then needs the whole tick)
const SEARCH_UNITS := 30.0

var brain: WizardBrain

var _credit := 0.0  # what it has been granted toward its next search
# page (instance id) or place -> the way last found to it: {"from", "to", "path"}
var _found := {}


func _init(owner: WizardBrain) -> void:
	brain = owner


## Its body has changed: the ways it had worked out were for the one before.
func forget() -> void:
	_found.clear()


## The way from about here to a place, by the name it is kept under: empty when there is none, null
## when its search is not paid for yet.
func from_here(start: Vector2i, stand: Vector2i, id: Variant) -> Variant:
	var kept: Dictionary = _found.get(id, {})
	if (not kept.is_empty() and kept["to"] == stand
			and Vector2(start - (kept["from"] as Vector2i)).length() <= 4.0):
		return kept["path"]
	_credit += brain.plan_budget.take(brain, SEARCH_UNITS - _credit)
	if _credit < SEARCH_UNITS:
		return null
	_credit -= SEARCH_UNITS
	if _found.size() > 64:
		_found.clear()
	var path: Array[Vector2i] = brain.travel.known_path(start, stand)
	_found[id] = {"from": start, "to": stand, "path": path}
	return path


## The same, going on with the way last found, from wherever that was, while its search is not paid
## for (null when none has been found): for an errand it may be on already.
func last_known(start: Vector2i, stand: Vector2i, id: Variant) -> Variant:
	var path: Variant = from_here(start, stand, id)
	return path if path != null else _found.get(id, {}).get("path")
