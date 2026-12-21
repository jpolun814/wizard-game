class_name StaminaValue
extends RefCounted

## What stamina is worth: the textbook single-resource dynamic program of revenue management
## (Talluri & van Ryzin), worked by value iteration. A "stage" is one
## chance to cast (the hands are free again once a cast has been seen to and drawn); what is on
## offer at a stage is drawn from the chances this wizard has itself had of late (each a set of
## {cost, worth}); between stages stamina
## comes back by the game's rule. V(s) is what s stamina can be expected to bring before the fight
## ends, and the price of a cast is V(s) - V(s - cost).
## Nothing is held back by rule: a cast is made when its worth is more than its price.

const STEP := 10.0       # the grid of stamina the program is worked on (a resolution, not a weight)
const KEPT_OFFERS := 24  # how many recent chances are remembered (warm-started value iteration)
const SWEEPS := 4        # sweeps of value iteration at the most each time it is brought up to date
# and none after one that moved no value by more than this many points (the usual stopping rule; a
# computing budget)
const SETTLED := 0.5

var wizard: Object  # the body (its stamina, max_stamina and infinite_time are all that is read)
var _offers: Array = []  # each: Array of [cost, worth]
var _next := 0
var _v := PackedFloat32Array()


func _init(body: Object) -> void:
	wizard = body
	_v.resize(int(Wizard.MAX_STAMINA / STEP) + 1)
	_v.fill(0.0)


## Remembers one chance: what was on offer at it.
func note(offer: Array) -> void:
	if _offers.size() < KEPT_OFFERS:
		_offers.append(offer)
	else:
		_offers[_next] = offer
		_next = (_next + 1) % KEPT_OFFERS


func has_offers() -> bool:
	return not _offers.is_empty()


## Value iteration, warm-started from what it held. `ceiling` is all there is to be had (points): no
## store of stamina brings more than that.
func update(stage: float, ceiling := INF) -> void:
	if _offers.is_empty():
		return
	# the chance the fight goes on to the next
	var keeps := exp(-stage / BrainPriors.num("fight_seconds"))
	var back_idle := Wizard.STAMINA_REGEN * stage
	var back_spent := Wizard.STAMINA_REGEN * maxf(stage - Wizard.REGEN_DELAY, 0.0)
	var most: float = wizard.max_stamina
	var offers := _offers
	if wizard.infinite_time > 0.0:
		_v.fill(0.0)
		return
	var size := _v.size()
	var top := size - 1.0
	for sweep in SWEEPS:
		var next := _v.duplicate()
		var moved := 0.0
		for i in size:
			var s := minf(i * STEP, most)
			var wait := keeps * value(minf(s + back_idle, most))
			var total := 0.0
			for offer: Array in offers:
				var best := wait
				for pair: Array in offer:
					var cost: float = pair[0]
					if cost <= s:
						var at := clampf(minf(s - cost + back_spent, most) / STEP, 0.0, top)
						var low := int(at)
						var v_low := _v[low]
						var worth: float = float(pair[1]) + keeps * (v_low + (_v[mini(low + 1,
							size - 1)] - v_low) * (at - low))
						if worth > best:
							best = worth
				total += best
			next[i] = minf(total / offers.size(), ceiling)
			moved = maxf(moved, absf(next[i] - _v[i]))
		_v = next
		if moved <= SETTLED:
			return


## V at any amount of stamina, between the grid's points.
func value(stamina: float) -> float:
	var at := clampf(stamina / STEP, 0.0, _v.size() - 1.0)
	var low := int(floor(at))
	var high := mini(low + 1, _v.size() - 1)
	return lerpf(_v[low], _v[high], at - low)


## The price of spending this much now: what the stamina left would have brought less.
func price(cost: float) -> float:
	return price_from(_v, wizard.stamina, wizard.infinite_time > 0.0, cost)


## Snapshot copy of the value-iteration table for thread-safe planning.
func snapshot_v() -> PackedFloat32Array:
	return _v.duplicate()


## Pure-data price calculation from a snapshotted value table (safe on WorkerThreadPool).
static func price_from(v: PackedFloat32Array, cur_stamina: float, infinite: bool,
		cost: float) -> float:
	if cost <= 0.0 or infinite or v.is_empty():
		return 0.0
	var top := v.size() - 1.0
	var a := clampf(cur_stamina / STEP, 0.0, top)
	var al := int(floor(a))
	var v_now := lerpf(v[al], v[mini(al + 1, v.size() - 1)], a - al)
	var b := clampf(maxf(cur_stamina - cost, 0.0) / STEP, 0.0, top)
	var bl := int(floor(b))
	var v_after := lerpf(v[bl], v[mini(bl + 1, v.size() - 1)], b - bl)
	return maxf(v_now - v_after, 0.0)
