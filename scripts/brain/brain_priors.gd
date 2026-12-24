class_name BrainPriors
extends RefCounted

## What an AI wizard believes before it has watched anyone: figures estimated from recorded matches
## by `tools/estimate_priors.py` (empirical Bayes), read from
## data/ai/priors.json. Nothing here is typed by hand; see docs/handoff/25_ai_decisions.md.

const FILE := "res://data/ai/priors.json"

# px/s: faster than this a body counts as moving, as when the odds of a hit were measured
# (tools/measure_people.py)
const MOVING := 40.0


static var _data := {}
static var _usual_share := -1.0  # see _mean_share: worked out once


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		assert(parsed is Dictionary, "the AI's priors are missing: run tools/estimate_priors.py")
		_data = parsed
	return _data


static func num(key: String) -> float:
	return float(data()[key])


## Casts a fight that one who holds a spell makes of it, in recorded play; one, a guess, for a spell
## with no record of that.
static func casts_per_fight(spell_name: String) -> float:
	return float(data().get("casts_per_fight", {}).get(spell_name, 1.0))


## The share of all casts that a spell has in recorded play. A spell newer than the record has none
## there, which does not mean that no one casts it: it is taken to have the mean share of the spells
## that were recorded (as an untimed stroke takes the mean time, `BrainStrokes.untimed_stroke`).
static func spell_share(spell_name: String) -> float:
	var shares: Dictionary = data()["spell_share"]
	return float(shares[spell_name]) if shares.has(spell_name) else _mean_share()


static func _mean_share() -> float:
	if _usual_share < 0.0:
		var shares: Dictionary = data()["spell_share"]
		var total := 0.0
		var recorded := 0
		for name: String in SpellData.spells:
			if shares.has(name):
				total += float(shares[name])
				recorded += 1
		_usual_share = total / maxi(recorded, 1)
	return _usual_share


## The chance that a thing which gives `warning` seconds of notice still finds a body: the share of
## casts on the mark, times the chance that a reaction time
## (lognormal) is longer than the warning less the time it takes to step out of the way. `kind` is
## the fit to use: "still", "moving", "busy", "person", "brain", "all".
static func lands(kind: String, warning: float, clear: float) -> float:
	var fit: Dictionary = data()["hit"].get(kind, data()["hit"]["all"])
	return float(fit["aim"]) * longer_than(warning - clear, float(fit["mu"]), float(fit["sigma"]))


## The chance that a lognormal time is longer than `t` seconds.
static func longer_than(t: float, mu: float, sigma: float) -> float:
	if t <= 0.0:
		return 1.0
	return 0.5 * erfc_of((log(t) - mu) / (sigma * sqrt(2.0)))


## The complementary error function (Abramowitz & Stegun 7.1.26; Godot has none).
static func erfc_of(x: float) -> float:
	var z := absf(x)
	var t := 1.0 / (1.0 + 0.47047 * z)
	var y := t * (0.3480242 + t * (-0.0958798 + t * 0.7478556)) * exp(-z * z)
	return y if x >= 0.0 else 2.0 - y


## The share of the time spent in a fight at each distance, as {pixels: share}.
static func distances() -> Dictionary:
	var out := {}
	for key: String in data()["distances"]:
		out[key.to_float()] = float(data()["distances"][key])
	return out
