class_name SkyPlaces
extends BrainPlaces

## Places in the open air: where it is, and every way from it, near and far, scored as places on the
## ground are.

const WAYS := 8                   # directions tried
const OUT := [110.0, 260.0]       # how far (a resolution)


func choose() -> void:
	brain.threat.refresh()
	_note_blows()
	scored = []
	var here := wizard.global_position
	var horizon := 1.0 / BrainPriors.num("cast_rate")
	_add_air(here, horizon, 0.0)
	var target: Vector2 = brain.goals.next_point()
	if target != Vector2.INF:
		_add_air(here + (target - here).limit_length(OUT[1]), horizon, WizardMotion.flying_speed(wizard))
	for k in WAYS:
		var way := Vector2.RIGHT.rotated(TAU * k / WAYS)
		for far: float in OUT:
			var there := here + way * far
			if not (brain as SkyBrain).air_box().has_point(there):
				continue
			_add_air(there, horizon, WizardMotion.flying_speed(wizard))
	var best: Dictionary = scored[0]
	for place: Dictionary in scored:
		if place["score"] > best["score"]:
			best = place
	choice = best


func _add_air(there: Vector2, horizon: float, pace: float) -> void:
	var here := wizard.global_position
	var travel := minf(here.distance_to(there) / WizardMotion.flying_speed(wizard), horizon)
	var stay := horizon - travel
	var dest_rate := brain.threat.rate_at(there, pace)
	var harm := (dest_rate + _storm(there)) * horizon + brain.threat.hazard_at(there) * stay
	harm += brain.threat.still_hit(there, travel, false)
	var score: float = offense_from(there) * stay - harm + _toward_goal(there)
	# (there is no water up here, and so no breath to reckon)
	scored.append({"kind": "air", "there": there, "score": score, "breath": 0.0})


## A thundercloud stings and strikes whoever is in it.
func _storm(feet: Vector2) -> float:
	var stood := SupposedWizard.wizard_at(feet, FormBody.of(wizard))
	for cloud: Sighting in brain.notice.known(&"thunderclouds"):
		if (SkyCloud.shape_of(cloud.facts["kind"], true).meets(stood,
				Transform2D(0.0, cloud.facts["at"])) and wizard.eyes.on_screen(feet)):
			return SkyCloud.CRACKLE / SkyCloud.CRACKLE_EVERY
	return 0.0


## Which way, and how hard, to fly for the place chosen.
func heading() -> Vector2:
	if choice.get("kind", "") != "air":
		return Vector2.ZERO
	var off: Vector2 = (choice["there"] as Vector2) - wizard.global_position
	return Vector2.ZERO if off.length() < 20.0 else off.normalized()


func _carry_out(_delta: float) -> float:
	return 0.0
