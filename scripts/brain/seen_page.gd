class_name SeenPage
extends Sighting

## A page (or a fallen wizard's book) as an AI wizard last saw it. It answers what a page answers,
## from what the page showed then (`PagePickup.sight_facts`).


func page() -> String:
	return facts.get("page", "")


func spoils() -> Array[String]:
	var out: Array[String] = []
	out.assign(facts.get("spoils", []))
	return out


## The school of the familiar in a bottle it has seen, or "" for a page.
func bottle() -> String:
	return facts.get("bottle", "")


## A bottle is wanted by a wizard whose familiar is another school (or none); a page as before.
func gives_bottle(ledger: Ledger) -> bool:
	return bottle() != ledger.familiar and not ledger.everything


## How many servings of food are left on a thing it has seen (a bush's berries), or 0 for a page.
func servings() -> int:
	return int(facts.get("servings", 0))


## The maximum stamina all the food left on it would give.
func feeds() -> float:
	return float(servings()) * float(facts.get("gives", 0.0))


## How many pages a sealed page holds (a stack: three).
func count() -> int:
	return int(facts.get("count", 1))


## How a page is sealed as it was seen ("" for a page that says what it holds; see
## PagePickup.sealed).
## (A mirage is never sealed to the brain: it is known as a mirage, see `mirage`.)
func sealed() -> String:
	if mirage():
		return ""
	return facts.get("sealed", "")


## A mirage a wizard has seen fade is no use to it (`WizardBrain.wise_to_mirages`).
func mirage() -> bool:
	return facts.get("mirage", false)


## The pages here that a ledger does not hold yet. A mirage is wanted by everyone, unless it was
## seen going.
func new_pages(ledger: Ledger) -> Array[String]:
	if mirage():
		var out: Array[String] = []
		if not facts.get("fading", false):
			out.append(page())
		return out
	if sealed() != "":
		return []  # a sealed page says nothing of what it holds (see BrainGoals._sealed_value)
	return PagePickup.new_in(ledger, page(), spoils())


## The game's rule (`PagePickup.gives`): a page is wanted unless the reader holds everything. A copy
## of a spell it knows is wanted too: it adds a level.
func gives(ledger: Ledger) -> bool:
	if facts.has("servings"):
		return servings() > 0  # (what it is worth to eat is weighed apart)
	if bottle() != "":
		return gives_bottle(ledger)
	if mirage():
		return not new_pages(ledger).is_empty()
	return not ledger.everything


func schools() -> Array[String]:
	return PagePickup.schools_of(page(), spoils())


## The spells this page holds.
func spells_on() -> Array[String]:
	return PagePickup.spells_of(page(), spoils())


## Whether a body whose middle is here would be under the page.
func reaches(at: Vector2) -> bool:
	if facts.has("reach"):
		var off: Vector2 = at - (global_position + Vector2(0.0, -float(facts["middle"])))
		var reach: Vector2 = facts["reach"]
		return absf(off.x) < reach.x and absf(off.y) < reach.y
	return PagePickup.reached_from(global_position, at)


func is_under(wizard: Node2D) -> bool:
	return reaches(SpellTargets.center_of(wizard))
