class_name ThrowPrice
extends RefCounted

## What a blow does to whoever takes it beyond its harm and states: where it throws them (into lava,
## farther off or nearer, into the air), what it breaks off and what it sets alight under them. One
## price, in points, for a cast (`AttackModel`), a rival's threat (`ThreatModel`), a place
## (`BrainPlaces`) and a page (`BrainWorth`), so that no two of them can disagree (#414).
## Nothing here knows one spell from another.

# how far under its feet a landing is looked for (tiles: a computing budget)
const DEEP := 16
# the places it looks over for a page at each look (a computing budget: one, as `sample_casting`
# takes one spell), and how far from each
const PLACES_A_LOOK := 1
const FARTHEST := 1000.0  # the longest carry of any throw, to a few tiles
# the ways of throwing that are priced
const PRICED := ["away", "toward", "up"]


## Who stands to lose what by a throw, each figure in the points of whoever throws unless said.
class Stakes:
	var ours: float     # the harm a second the thrower can do the thrown one
	var theirs: float   # the harm a second the thrown one can do the thrower from where it stands
	var back: Callable  # the same from other feet
	var w: float        # what a point of the thrown one's strength is worth

	func _init(by_thrower: float, by_thrown: float, from_there: Callable, point := 1.0) -> void:
		ours = by_thrower
		theirs = by_thrown
		back = from_there
		w = point


var brain: WizardBrain
var wizard: Wizard

# [cell of the feet, side] -> [how far it was looked, how far to lava], kept for one look
var _landings := {}
# for a page: a place it knows of -> [how far to lava on the left, on the right]
var _reaches := {}
var _queue: Array[Vector2] = []  # the places still to be looked over in this round
var _shares := {}  # carry -> lava_share, until another place is looked over


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The ground and what lies on it were seen for the last look only.
func forget() -> void:
	_landings.clear()


## Whether there is anything here to price for what this does to such a body.
static func matters(does: Dictionary, made_of: Array, body: Dictionary) -> bool:
	return (float(does.get("throw", 0.0)) > 0.0 and does.get("way", "") in PRICED or "fire" in made_of
		or (float(does.get("harm", 0.0)) >= Wizard.INTERRUPT_DAMAGE
		and (body["drawing"] or body["chanting"])))


## How far it carries a body: a shove dies away; a thing that lasts goes on shoving.
static func carry_of(does: Dictionary) -> float:
	var thrown: float = does.get("throw", 0.0)
	return maxf(thrown * thrown / (2.0 * Wizard.SHOVE_SHED), thrown * float(does.get("lasts", 0.0)))


## The stakes of throwing a rival (a row of the picture) from these feet.
func on_rival(foe: Dictionary, from: Vector2, ours: float, theirs: float, w: float) -> Stakes:
	return Stakes.new(ours, theirs,
		func(there: Vector2) -> float: return brain.threat.rate_from(foe, from, there), w)


## All of it, for a body standing at `feet`, thrown by a blow from `from` (feet).
func worth(does: Dictionary, made_of: Array, body: Dictionary, feet: Vector2, from: Vector2,
	stakes: Stakes) -> float:
	var lava := throws_into(does) and reach(feet, signf(feet.x - from.x),
		carry_of(does)) <= carry_of(does)
	return moved(does, body, feet, from, lava, stakes) + burned(made_of, body, feet, stakes)


## What it comes to wherever the body stands: `lava` says whether it is thrown into some.
func moved(does: Dictionary, body: Dictionary, feet: Vector2, from: Vector2, lava: bool,
	stakes: Stakes) -> float:
	var total := 0.0
	var thrown: float = does.get("throw", 0.0)
	var way: String = does.get("way", "")
	var carry := carry_of(does)
	if thrown > 0.0 and (way == "away" or way == "toward"):
		if lava:
			total += lava_worth(body, stakes.w)
		var along := carry if way == "away" else -minf(carry, from.distance_to(feet))
		var there := feet + Vector2(signf(feet.x - from.x) * along, 0.0)
		# what they cannot do while they walk back
		total += (stakes.theirs - float(stakes.back.call(there))) * (absf(along) / float(body["pace"]))
	if way == "up":  # in the air they can only nudge themselves about until they come down
		total += (2.0 * thrown / wizard.gravity * (1.0 - Wizard.AIR_STEER) * stakes.ours
				* (1.0 - float(BrainPriors.data()["hit"]["all"]["aim"])))
	# a hit this big breaks a stroke or a chant
	if float(does.get("harm", 0.0)) >= Wizard.INTERRUPT_DAMAGE:
		if body["drawing"]:
			total += BrainPriors.num("harm_per_cast")
		if body["chanting"]:
			# what the words would have given them is kept from them too
			var said := brain.belief.chant_of(body["w"])
			var gives: Dictionary = RitualInput.RITUALS[said].get("helps", {}) if said != "" else {}
			total += stakes.theirs / maxf(brain.belief.cast_rate(body["w"]),
				0.01) + float(gives.get("heal", gives.get("gives_back", 0.0))) * stakes.w
	return total


## What being thrown into lava costs a body.
func lava_worth(body: Dictionary, w: float) -> float:
	return minf(float(Pond.LAVA_DAMAGE) * (1.0 + AttackModel.reaction_median() / Pond.TICK),
		float(body["strength"])) * w


## Whether what it does throws a body where lava would count.
static func throws_into(does: Dictionary) -> bool:
	return does.get("way", "") == "away" and float(does.get("throw", 0.0)) > 0.0


## Fire takes what they stand on, or sets what stands round them alight.
func burned(made_of: Array, body: Dictionary, feet: Vector2, stakes: Stakes) -> float:
	var total := 0.0
	if not "fire" in made_of:
		return total
	if brain.ground.thicket_at(feet + WizardShow.center_offset()):
		total += float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS * stakes.w
	# (what holds them up is known only where they are)
	if feet == body["feet"] and brain.ground.on_a_bridge(body["w"]):
		# in the water, where they swim and cannot fight well
		total += (stakes.theirs * BrainPriors.num("fight_seconds")
				* (1.0 - float(BrainPriors.data()["hit"]["all"]["aim"])))
	return total


## How far a body thrown from these feet to a side (-1 or 1) goes before it is over lava, level with
## it or somewhere under it; INF where there is none within `far`, or rock stops it first, or the
## ground there was never seen. Worked out once a place and kept for the look.
func reach(feet: Vector2, side: float, far: float) -> float:
	var key := [Vector2i((feet / 24.0).floor()), int(side)]
	var kept: Array = _landings.get(key, [0.0, INF])
	if kept[1] == INF and kept[0] < far:
		kept = [far, _landing(feet, side, far)]
		_landings[key] = kept
	return kept[1]


func _landing(feet: Vector2, side: float, far: float) -> float:
	# (one landing worked out)
	if side == 0.0:
		return INF
	# (in a room with no map of its ground only a step under the feet is looked at, where a pit lies)
	var deep := DEEP if wizard.nav != null and wizard.nav.has_ground() else 2
	for k in range(1, int(far / ArenaGen.TILE) + 1):
		var there := Vector2(feet.x + side * k * ArenaGen.TILE, feet.y - 6.0)
		if not _open(there):
			break
		for down in deep:
			var point := there + Vector2(0.0, down * ArenaGen.TILE)
			if down > 0 and not _open(point):
				break
			if _lava(point):
				return k * ArenaGen.TILE
	return INF


## Whether it has seen that there is no rock at a point: as it is on its screen, and off it as it
## was when last looked at.
func _open(point: Vector2) -> bool:
	var tile := Vector2i((point / float(ArenaGen.TILE)).floor())
	if wizard.eyes.on_screen(point):
		return wizard.nav == null or not wizard.nav.has_ground() or not wizard.nav.ground().solid(tile)
	return not brain.explore.rock.get(tile, true)


func _lava(point: Vector2) -> bool:
	if brain.danger.lethal_at(point):
		return true
	for does: Dictionary in brain.notice.perils_at(point):
		if does.get("kind", "") == Damage.HEAT and float(does.get("harm", 0.0)) > 0.0:
			return true
	return false


## Looks over another of the places it knows of, round and round, so that no look holds them all.
func look_over_places() -> void:
	if _queue.is_empty():
		_queue = brain.explore.stands()
	for k in mini(PLACES_A_LOOK, _queue.size()):
		var feet: Vector2 = _queue.pop_back()
		_reaches[feet] = [reach(feet, -1.0, FARTHEST), reach(feet, 1.0, FARTHEST)]
		_shares.clear()


## For a page, where no place is known: the share of the places it knows of in this world, each way,
## from which a body carried `far` comes to lava.
func lava_share(far: float) -> float:
	if _reaches.is_empty():
		look_over_places()
	if not _shares.has(far):
		var into := 0
		for both: Array in _reaches.values():
			into += int(both[0] <= far) + int(both[1] <= far)
		_shares[far] = float(into) / maxf(_reaches.size() * 2.0, 1.0)
	return _shares[far]
