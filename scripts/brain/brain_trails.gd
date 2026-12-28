class_name BrainTrails
extends RefCounted

## What a brain makes of the trails it watches rivals draw: which spell a trail's shape looks to be.
## Reading a shape is dear, so what will be asked for at a slow turn is begun on a worker at the end
## of the tick before (see `look_ahead`).

var brain: WizardBrain
var wizard: Wizard

# stroke key -> {"points": PackedVector2Array, "mask": int, "spell": String once it was read}
var _glimpses := {}
# the trails whose reading was begun for the turn to come (stroke key -> points), and the tick of
# its own wizard they were seen in
var _begun := {}
var _begun_at := -1


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## One stroke of one rival's, told apart from every other.
static func key_of(foe: Wizard) -> int:
	return foe.get_instance_id() * 31 + foe.pen.number


## The spell a rival's trail of these points looks to be to it, or "" while too little of it is
## drawn, or for one it does not know: that is not known by its shape, only by where the stroke
## lies.
func spell_of(foe: Wizard, points: PackedVector2Array) -> String:
	var mask := _mask_of(foe)
	if mask == 0:
		return ""
	var spell := _shape_of(foe, key_of(foe), mask, points)
	return spell if spell != "" and _known_to_it(foe, spell) else ""


## At the end of the tick before its slow turn, when every pen has moved: the readings `spell_of` is
## going to ask for at that turn are begun on a worker, of the trails as drawn by now, so that the
## turn need not wait through them. It knows a stroke no sooner for it: the answer is only asked for
## at the turn, under the turn's own conditions.
func look_ahead(delta: float) -> void:
	if brain.dormant or wizard.dead or not brain.turns.comes_next():
		return
	var then := brain.clock + brain.turns.by_next(delta)  # what its clock will say at the turn
	_begun = {}
	_begun_at = wizard.input_tick
	if wizard.caster != null:
		wizard.caster.reap_glimpses()
	for entry: Dictionary in brain.picture.foes:
		if not is_instance_valid(entry["w"]):
			continue
		var foe: Wizard = entry["w"]
		if not foe.pen.active() or not wizard.eyes.sees_node(foe):
			continue
		var key := key_of(foe)
		var mask := _mask_of(foe)
		var points := foe.pen.so_far()
		if (mask == 0 or points.size() < Caster.MIN_POINTS
				or not brain.picture.taken_in_by(key, then)):
			continue
		var seen: Dictionary = _glimpses.get(key, {})
		if not seen.is_empty() and points.size() <= seen["points"].size():
			continue  # (no more of it shows than was last read)
		if not _knows_one(foe, mask):
			continue
		_begun[key] = points.duplicate()
		wizard.caster.begin_glimpse(mask, _begun[key])


## The buttons a rival's trail shows it is drawn with, once enough of it is drawn to be read.
func _mask_of(foe: Wizard) -> int:
	return (SpellData.buttons_of_color(foe.cast_color)
		if foe.pen.drawn_share() >= BrainSight.READ_SHARE else 0)


## The spell a trail's shape looks to be, from its points as they were when it was last looked at
## closely: once for every four points it grows by. They are read only if it knows a spell of these
## buttons, since a shape names no other to it, and reading is the dear part. A trail whose reading
## was begun last tick is looked at as it was then.
func _shape_of(foe: Wizard, key: int, mask: int, points: PackedVector2Array) -> String:
	var seen: Dictionary = _glimpses.get(key, {})
	if seen.is_empty() or points.size() - seen["points"].size() >= 4:
		var ahead: bool = _begun_at == wizard.input_tick - 1 and _begun.has(key)
		seen = {"points": _begun[key] if ahead else points.duplicate(), "mask": mask}
		if _glimpses.size() > 64:
			_glimpses.clear()
		_glimpses[key] = seen
	if not seen.has("spell"):
		if not _knows_one(foe, seen["mask"]):
			return ""
		seen["spell"] = wizard.caster.glimpse(seen["mask"], seen["points"]).get("spell", "")
	return seen["spell"]


## Whether it knows any spell of this rival's that these buttons have a shape for.
func _knows_one(foe: Wizard, mask: int) -> bool:
	return wizard.caster.spells_on(mask).any(
		func(spell: String) -> bool: return _known_to_it(foe, spell))


## Whether it knows this spell of this rival's: from its own book, or from having seen it cast.
func _known_to_it(foe: Wizard, spell: String) -> bool:
	return wizard.ledger.knows_spell(spell) or brain.belief.seen_casting(foe, spell)
