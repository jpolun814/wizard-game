class_name ThrowPrice
extends RefCounted

## What a blow does to whoever takes it beyond its harm and states: where it throws them (into lava,
## farther off or nearer, into the air), what it breaks off and what it sets alight under them. One
## price, in points, for a cast (`AttackModel`), a rival's threat (`ThreatModel`), a place
## (`BrainPlaces`) and a page (`BrainWorth`), so that no two of them can disagree (#414).
## Nothing here knows one spell from another.

# how far under its feet a landing is looked for (tiles: a computing budget)
const DEEP := 16
# the ways of throwing that are priced
const PRICED := ["away", "toward", "up", "aside"]

static var _does := {}  # spell -> {level -> what it does as a blow} (see does_of)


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
var _squares: Array = []          # the squares still to be looked over in this round
var _places: Array[Vector2] = []  # and the places of the one it is at
var _shares := {}                 # [carry, aside] -> page_odds, until another place is looked over
var _far := 0.0                   # how far a place is looked over: the longest carry asked of yet


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body
	_far = _longest()


## The ground and what lies on it were seen for the last look only.
func forget() -> void:
	_landings.clear()


## Whether there is anything here to price for what this does to such a body.
static func matters(does: Dictionary, made_of: Array, body: Dictionary) -> bool:
	return (float(does.get("throw", 0.0)) > 0.0 and does.get("way", "") in PRICED or "fire" in made_of
		or (float(does.get("harm", 0.0)) >= Wizard.INTERRUPT_DAMAGE
		and (body["drawing"] or body["chanting"])))


## What a spell does as a blow (`Spell.strikes`), with how hard it may also throw aside, to either
## side by chance, which only its parts say. Asked many times a tick for facts that do not change,
## so each level is worked out once and shared, closed against writing as `Spell.strikes_at` is.
static func does_of(spell: Spell, level: int) -> Dictionary:
	if not _does.has(spell):
		_does[spell] = {}
	var kept: Dictionary = _does[spell]
	if not kept.has(level):
		kept[level] = _work_does(spell, level)
	return kept[level]


static func _work_does(spell: Spell, level: int) -> Dictionary:
	var does := spell.strikes_at(level)
	if not Spell.among(spell.parts, "throw").has("aside"):
		return does
	var fling := Spell.among(spell.parts_at(level), "throw")
	does = does.duplicate()
	does["aside"] = fling["aside"]
	does["least"] = fling.get("least", 1.0)
	does.make_read_only()
	return does


## Seconds a body flung aside is in the air: up at a speed between `least` of the throw and all of
## it, and down again.
static func _aloft(does: Dictionary) -> float:
	var up: float = float(does["throw"]) * (1.0 + float(does["least"])) * 0.5
	return 2.0 * up / float(ProjectSettings.get_setting("physics/2d/default_gravity"))


## What a throw aside loses before the body has left the ground: one step of the ground's shedding
## (`Motion.shed`). From then on only the air's.
static func _grip() -> float:
	return Wizard.SHOVE_SHED / Engine.physics_ticks_per_second


## The farthest a throw aside takes a body: at all its speed.
static func aside_far(does: Dictionary) -> float:
	if does.get("way", "") == "aside":
		return carry_of(does)
	if not does.has("aside"):
		return 0.0
	var speed := maxf(float(does["aside"]) - _grip(), 0.0)
	var time := minf(_aloft(does), speed / Wizard.AIR_DRAG)
	return speed * time - Wizard.AIR_DRAG * time * time * 0.5


## The chance that a throw aside takes a body `at` pixels or more to one side: its speed to a side
## is any up to `aside`, each as likely, so it is the share of them that goes that far.
static func aside_odds(does: Dictionary, at: float) -> float:
	if at == INF:
		return 0.0
	if does.get("way", "") == "aside":
		return 0.5 if at <= carry_of(does) else 0.0
	if not does.has("aside"):
		return 0.0
	var time := _aloft(does)
	var drag := Wizard.AIR_DRAG
	# the speed that just reaches: still moving as it lands, or, for a short way, stopped in the air
	var need := (at / time + drag * time * 0.5 if at >= drag * time * time * 0.5
		else sqrt(2.0 * drag * at))
	return 0.5 * maxf(1.0 - (need + _grip()) / float(does["aside"]), 0.0)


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
	return (moved(does, body, feet, from, lava_odds(does, feet, from), stakes)
			+ burned(made_of, body, feet, stakes))


## The chance that a throw from `from` takes a body at `feet` into lava.
func lava_odds(does: Dictionary, feet: Vector2, from: Vector2) -> float:
	var odds := 0.0
	if throws_into(does) and reach(feet, signf(feet.x - from.x), carry_of(does)) <= carry_of(does):
		odds = 1.0
	var far := aside_far(does)
	if far > 0.0:
		for side: float in [-1.0, 1.0]:
			odds += aside_odds(does, reach(feet, side, far))
	return odds


## What it comes to wherever the body stands: `lava` is the chance that it is thrown into some.
func moved(does: Dictionary, body: Dictionary, feet: Vector2, from: Vector2, lava: float,
	stakes: Stakes) -> float:
	var total := lava_worth(body, stakes.w) * lava if lava > 0.0 else 0.0
	var thrown: float = does.get("throw", 0.0)
	var way: String = does.get("way", "")
	var carry := carry_of(does)
	if thrown > 0.0 and (way == "away" or way == "toward"):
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


## What being thrown into lava costs a body (nothing, to its own while it is proof against it).
## Water (non-lava) is priced separately by `water_worth` using `BrainBreath.lost`: a shallow pool
## costs no breath when lungs are full, so only deep/long submersion (or putting out a burn) moves
## the score.
func lava_worth(body: Dictionary, w: float) -> float:
	if body["w"] == wizard and WizardStatus.proof_against(wizard, Damage.HEAT):
		return 0.0
	return minf(float(Pond.LAVA_DAMAGE) * (1.0 + AttackModel.reaction_median() / Pond.TICK),
		float(body["strength"])) * w


## What being thrown into water at `there` costs this body (via BrainBreath.lost, less any burning
## it puts out).
func water_worth(body: Dictionary, there: Vector2, w: float) -> float:
	var cost := 0.0
	if body["w"] == wizard:
		cost += brain.breath.lost(there, 0.0) * w
	if float(body.get("burn_left", 0.0)) > 0.0:
		cost -= float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * float(body["burn_left"]) * w
	return cost


## Whether what it does throws a body the one way, away, to whatever lies there.
static func throws_into(does: Dictionary) -> bool:
	return does.get("way", "") == "away" and float(does.get("throw", 0.0)) > 0.0


## Whether fire could take anything from a body at these feet: there are thorns there, or it is
## held up where it stands. Where not, `burned` comes to nothing, whatever the stakes.
func catches(body: Dictionary, feet: Vector2) -> bool:
	return _in_thicket(body, feet) or feet == body["feet"] and brain.ground.on_a_bridge(body["w"])


## Whether there are thorns where this body would be with its feet there, all of a bear or a golem.
func _in_thicket(body: Dictionary, feet: Vector2) -> bool:
	var form := FormBody.shown(body)
	return brain.ground.thicket_at(feet + Vector2(0.0, -FormBody.height(form) * 0.5),
		FormBody.wider(form))


## Fire takes what they stand on, or sets what stands round them alight.
func burned(made_of: Array, body: Dictionary, feet: Vector2, stakes: Stakes) -> float:
	var total := 0.0
	if not "fire" in made_of:
		return total
	if (_in_thicket(body, feet)
			and not (body["w"] == wizard and WizardStatus.proof_against(wizard, Damage.HEAT))):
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
	# (most places have nothing that burns or kills within a throw of them: asked first)
	var swept := Rect2(minf(feet.x, feet.x + side * far), feet.y - 6.0, far, deep * ArenaGen.TILE)
	var near := brain.danger.burning_in(swept.grow(ArenaGen.TILE))
	if near.is_empty():
		return INF
	for k in range(1, int(far / ArenaGen.TILE) + 1):
		var there := Vector2(feet.x + side * k * ArenaGen.TILE, feet.y - 6.0)
		if not _open(there):
			break
		# (below the boxes that reach a column, or with none, there is no lava: only whether rock
		# closes the column at all matters there)
		var bottom := _bottom(near, there.x)
		for down in deep:
			var point := there + Vector2(0.0, down * ArenaGen.TILE)
			if point.y >= bottom or down > 0 and not _open(point):
				break
			if _within(near, point) and _lava(point):
				return k * ArenaGen.TILE
	return INF


## How far down the boxes that reach a column go (as `_within` takes them); -INF where none does.
static func _bottom(boxes: Array[Rect2], x: float) -> float:
	var bottom := -INF
	for box in boxes:
		var grown := box.grow(1.0)
		if x >= grown.position.x and x < grown.end.x:
			bottom = maxf(bottom, grown.end.y)
	return bottom


static func _within(boxes: Array[Rect2], point: Vector2) -> bool:
	for box in boxes:
		if box.grow(1.0).has_point(point):
			return true
	return false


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


## Looks over one more of the places it knows of, round and round, so that no look holds them all
## (a computing budget, as `sample_casting` takes one spell).
func look_over_places() -> void:
	if _places.is_empty():
		if _squares.is_empty():
			_squares = brain.explore.seen.keys()
		if _squares.is_empty():
			return
		_places = brain.explore.places_in(_squares.pop_back())
		if _places.is_empty():
			return
	var feet: Vector2 = _places.pop_back()
	_reaches[feet] = [reach(feet, -1.0, _far), reach(feet, 1.0, _far)]
	_shares.clear()


## The longest that any spell there is carries a body, at its first level.
static func _longest() -> float:
	var far := 0.0
	for spell: Spell in SpellData.spells.values():
		var does := does_of(spell, 1)
		if throws_into(does):
			far = maxf(far, carry_of(does))
		far = maxf(far, aside_far(does))
	return far


## For a page, where no place is known: [the share of casts, at the places it knows of in this
## world, that have a chance of taking a body into lava, the chance in those]. A throw away is one
## way or the other by where it is cast from; a throw aside is either, by chance.
func page_odds(does: Dictionary) -> Array:
	if _reaches.is_empty():
		look_over_places()
	var away := throws_into(does)
	var carry := carry_of(does)
	# (a higher level carries farther: the places are looked over that far from here on)
	_far = maxf(_far, maxf(carry if away else 0.0, aside_far(does)))
	var key := [carry if away else -1.0, does.get("aside", 0.0), does.get("throw", 0.0)]
	if not _shares.has(key):
		var casts := 0
		var into := 0
		var sum := 0.0
		for both: Array in _reaches.values():
			var chances: Array = ([float(both[0] <= carry), float(both[1] <= carry)] if away
				else [aside_odds(does, both[0]) + aside_odds(does, both[1])])
			for chance: float in chances:
				casts += 1
				into += int(chance > 0.0)
				sum += chance
		_shares[key] = [float(into) / maxf(casts, 1.0), sum / maxf(into, 1.0)]
	return _shares[key]
