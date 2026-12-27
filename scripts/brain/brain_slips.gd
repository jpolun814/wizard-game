class_name BrainSlips
extends RefCounted

## How an AI wizard's hand slips, and what that does to a stroke it means to draw: its aiming error,
## and the chance that what it draws is read as the spell it means (#439). The chance is looked up
## in `BrainReads` for the wander `BrainShapes.wandered` gives this hand, and taken over the aiming
## error, which is the one drawn: both from here.

var brain: WizardBrain
# chances already worked out, by spell, way, size, spread and wander (one wizard's own)
var _chances := {}


func _init(owner: WizardBrain) -> void:
	brain = owner


## The spread (the standard deviation, in radians) of the error in the way it points a stroke at a
## rival: none for what is put down where it is drawn, or only turned to a side.
func aim_spread(spell: Spell) -> float:
	var most := 0.0
	if spell.drawn.has("at") or spell.targeting in ["angled", "raised"]:
		return most
	if spell.targeting == "cone":
		most = 0.2
	elif spell.targeting == "pointed":
		most = 0.1 if spell.gesture == "arrow" else 0.0
	elif spell.gesture != "swell":  # a flick (a lob is aimed with more care)
		var does := spell.strikes_at(brain.wizard.ledger.level(spell.spell_name))
		most = 0.1 if float(does.get("fall", 0.0)) > 0.0 else 0.16
	return most * (1.0 - brain.skill) * brain.clumsy


## One such error, from its dice.
func aim_error(spell: Spell) -> float:
	var spread := aim_spread(spell)
	return brain.rng.randfn(0.0, spread) if spread > 0.0 else 0.0


## The chance that a stroke meant as `meant` is read as the spell, drawn by this hand: aimed with an
## error of this `spread`, and wandering unless drawn with `care` (see `BrainHand.begin_cast`).
func chance_read(spell: Spell, meant: PackedVector2Array, spread: float, care := false) -> float:
	return chance(spell, _way_of(spell, meant), BrainReads.size_of(meant), spread, care)


## The same of a stroke this long drawn `way` (an angle).
func chance(spell: Spell, way: float, size: float, spread: float, care := false) -> float:
	var wander := -1.0 if care else BrainShapes.wander_of(brain.skill, brain.clumsy)
	if spread <= 0.0 or not BrainReads.aimed(spell):
		return BrainReads.share(spell.spell_name, way, size, wander)
	var key := [spell.spell_name, roundi(rad_to_deg(way)), roundi(size / 16.0), spread, wander]
	if not _chances.has(key):
		# the normal error, summed in steps no wider than the table's finest
		var step := minf(spread * 0.5, deg_to_rad(2.0))
		var steps := ceili(spread * 3.0 / step)
		var total := 0.0
		var weights := 0.0
		for k in range(-steps, steps + 1):
			var off := k * step
			var weight := exp(-0.5 * (off / spread) * (off / spread))
			total += weight * BrainReads.share(spell.spell_name, way + off, size, wander)
			weights += weight
		_chances[key] = total / weights
	return _chances[key]


## The chance for a spell not yet drawn at anyone: at a rival level with it, to either side, the
## size of its own picture. (What a page or a level of it is worth is judged by it.)
func chance_at_level(spell: Spell) -> float:
	var total := 0.0
	for way: float in [0.0, PI]:
		var meant := BrainReads.meant(spell, way)
		total += chance(spell, way, BrainReads.size_of(meant), aim_spread(spell))
	return total * 0.5


## The way a meant stroke is drawn, as the table has it: the angle of an aimed one, and for one
## with two sides, which of them.
func _way_of(spell: Spell, meant: PackedVector2Array) -> float:
	var way := BrainShapes.way_of(spell, meant)
	if BrainReads.aimed(spell):
		return way.angle()
	var rightward := BrainShapes.way_of(spell, BrainReads.meant(spell, 0.0))
	return PI if way.x * rightward.x < 0.0 else 0.0
