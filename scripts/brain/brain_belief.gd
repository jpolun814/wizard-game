class_name BrainBelief
extends RefCounted

## What an AI wizard believes of each rival, from what has been on its screen and nothing else,
## started from what is usual in recorded play (`BrainPriors`; but for which spells they hold, where
## it expects no spell over another) and moved by what it sees (docs/handoff/25_ai_decisions.md):
##   which spells they hold   Dirichlet-multinomial over every attacking spell, its own among them
##                            (a world lays copies of any page: see Pages.COPY_SHARE)
##   how often they cast      Gamma-Poisson
##   how easily they are hit  Gamma-Poisson on the ratio of hits seen to hits expected
##   stamina                  the game's own rule, run forward from the casts seen
##   strength                 a whole wizard's, less the harm seen done to them, plus the heals seen
## Nothing is read from a rival's book, bar or aim.


var brain: WizardBrain
var wizard: Wizard
var _rivals := {}   # rival instance id -> record
var _wired := false


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


func record(other: Wizard) -> Dictionary:
	var id := other.get_instance_id()
	if not _rivals.has(id):
		_rivals[id] = {
			"casts": {}, "total": 0, "holds": {}, "copies": {}, "familiar": "", "blows": 0,
			"at_me": 0, "seen_for": 0.0,
				"stamina": Wizard.MAX_STAMINA, "since_spent": 99.0, "strength": Wizard.MAX_STAMINA, "hits": 0.0,
				"expected": 0.0, "by": {},
			"dodged": {}, "cast_at": -99.0, "dear_at": -99.0, "pending": [],
		}
		other.damaged.connect(_hurt_seen.bind(other))
	return _rivals[id]


## Starts listening to the casting of the match.
func watch_all() -> void:
	if _wired:
		return
	var parent := wizard.get_parent()
	if parent == null or not ("casting" in parent) or parent.casting == null:
		return
	_wired = true
	parent.casting.cast_made.connect(_cast_by)
	parent.page_taken.connect(_page_taken_by)


func tick(delta: float) -> void:
	watch_all()
	for other: Wizard in SpellTargets.wizards(wizard.get_tree()):
		if other == wizard:
			continue
		var row := record(other)
		var seen := wizard.eyes.sees_wizard(other)
		if seen:
			row["seen_for"] += delta
			row["familiar"] = _seen_familiar(other)
		row["since_spent"] += delta
		if row["since_spent"] >= Wizard.REGEN_DELAY:
			row["stamina"] = minf(row["stamina"] + Wizard.STAMINA_REGEN * delta, row["strength"])
		if seen:
			_watch_dodging(other, row)
		for i in range(row["pending"].size() - 1, -1, -1):
			if brain.clock > float(row["pending"][i][0]):
				row["pending"].remove_at(i)


## Which way they step while a shot of its own comes at them, counted once for each shot.
func _watch_dodging(other: Wizard, row: Dictionary) -> void:
	var moving := brain.sight.seen_velocity(other)
	if absf(moving.x) < BrainPriors.MOVING or not wizard.eyes.sees_node(other):
		return
	for shot in wizard.get_tree().get_nodes_in_group("projectiles"):
		if (shot.caster != wizard or absf(shot.velocity().y) >= absf(shot.velocity().x)
				or row["dodged"].has(shot.get_instance_id())):
			continue
		if (other.center() - shot.global_position).dot(shot.velocity()) > 0.0:
			row["dodged"][shot.get_instance_id()] = signf(moving.x)


## From -1 (always left) to 1 (always right): the difference of the two ways' shares by the rule of
## succession, nothing seen being even.
func dodge_lean(other: Wizard) -> float:
	if not is_instance_valid(other):
		return 0.0
	var ways: Array = record(other)["dodged"].values()
	return (ways.count(1.0) - ways.count(-1.0)) / float(ways.size() + 2)


func _page_taken_by(reader: Wizard, names: Array) -> void:
	if not is_instance_valid(wizard) or reader == wizard or not wizard.eyes.sees_wizard(reader):
		return
	var row := record(reader)
	for name: String in names:
		if SpellData.spells.has(name):
			row["holds"][name] = true
			row["copies"][name] = int(row["copies"].get(name, 0)) + 1


## What level this rival is believed to hold `spell_name` at, from copies seen picked up and any
## familiar seen beside them (never by reading their ledger).
func spell_level(other: Wizard, spell_name: String) -> int:
	if not is_instance_valid(other) or not SpellData.spells.has(spell_name):
		return 1
	var row := record(other)
	var base := maxi(1, int(row["copies"].get(spell_name, 0)))
	var fam: String = row["familiar"]
	if fam != "" and SpellData.spells[spell_name].school == fam:
		return base + Ledger.FAMILIAR_LEVELS
	return base


func _seen_familiar(other: Wizard) -> String:
	for node in wizard.get_tree().get_nodes_in_group("familiars"):
		if node is Familiar and node.wizard == other:
			return node.school
	return ""


func _cast_by(spell_name: String, origin: Vector2, aim: float, other: Wizard) -> void:
	if (not is_instance_valid(wizard) or other == wizard or not is_instance_valid(other)
			or not wizard.eyes.sees_wizard(other)):
		return
	var spell: Spell = SpellData.spells.get(spell_name)
	if spell == null:
		return
	var row := record(other)
	row["casts"][spell_name] = int(row["casts"].get(spell_name, 0)) + 1
	row["total"] += 1
	row["cast_at"] = brain.clock
	row["since_spent"] = 0.0
	if spell.pays_max():
		row["strength"] = maxf(row["strength"] - spell.cost, 1.0)
	else:
		row["stamina"] = maxf(row["stamina"] - spell.cost, 0.0)
	if spell.heals():
		var parts := SpellFacts.parse_heal(spell.heal)
		row["strength"] = minf(row["strength"] + parts["at_once"] + parts["per_sec"] * spell.span,
			Wizard.MAX_STAMINA)
	# whom it was meant for: whichever body it knows of lies nearest the way it was aimed
	if not spell.strikes.is_empty():
		row["blows"] += 1
		# (an aimed one is judged from where it left them, not from where its stroke was drawn)
		var spell_from := (SpellCast.start_ahead(spell, other, aim, [], origin)
			if spell.leaves != "body" or Spell.DIRECTIONAL.has(spell.targeting) else origin)
		if _meant_for_me(spell_from, aim, other):
			row["at_me"] += 1


func _meant_for_me(origin: Vector2, aim: float, caster: Wizard) -> bool:
	var mine := absf(angle_difference(aim, (wizard.center() - origin).angle()))
	for foe: Dictionary in brain.picture.foes:
		if foe["w"] != caster and absf(angle_difference(aim,
			((foe["center"] as Vector2) - origin).angle())) < mine:
			return false
	return true


## The chance a rival's next blow is meant for it, by the rule of succession over the bodies there
## are to aim at: all of it when it knows of no one else.
func aimed_share(other: Wizard) -> float:
	var row := record(other)
	# itself and the others: every rival it knows of but this one
	var bodies := maxi(brain.picture.foes.size(), 1)
	return (float(row["at_me"]) + 1.0) / (float(row["blows"]) + float(bodies)) if bodies > 1 else 1.0


func _hurt_seen(amount: int, other: Wizard) -> void:
	if (not is_instance_valid(wizard) or not is_instance_valid(other)
			or not wizard.eyes.sees_wizard(other)):
		return
	var row := record(other)
	row["strength"] = maxf(row["strength"] - amount, 1.0)
	if not row["pending"].is_empty():
		var cast: Array = row["pending"].pop_front()
		row["hits"] += 1.0
		row["by"][cast[1]][0] += 1.0


## It has cast at them, with this chance (by the usual figures) that the cast finds them; a hurt
## seen on them within these seconds is counted as its doing.
func note_my_cast(other: Wizard, chance: float, seconds: float, by: String) -> void:
	var row := record(other)
	row["expected"] += chance
	row["pending"].append([brain.clock + seconds, by])
	var kind: Array = row["by"].get(by, [0.0, 0.0])  # [hits, expected]
	kind[1] += chance
	row["by"][by] = kind


## How much more (or less) easily than the usual they are hit: the mean of the Gamma posterior,
## whose prior mean is 1. For one way a blow reaches them (a shot,
## the sky...) the prior mean is that figure for all ways together, so what is seen of one way tells
## most about that way (a hierarchical, empirical Bayes estimate).
func hit_factor(other: Wizard, by := "") -> float:
	var strength := 1.0 / BrainPriors.num("hit_spread")
	var row := record(other)
	var all := (strength + float(row["hits"])) / (strength + float(row["expected"]))
	if by == "":
		return all
	var kind: Array = row["by"].get(by, [0.0, 0.0])
	return (strength * all + float(kind[0])) / (strength + float(kind[1]))


## Casts a second they are expected to make in a fight: the mean of the Gamma posterior.
func cast_rate(other: Wizard) -> float:
	var mean := BrainPriors.num("cast_rate")
	var variance := BrainPriors.num("cast_rate_var")
	var row := record(other)
	return (mean * mean / variance + float(row["total"])) / (mean / variance + float(row["seen_for"]))


## The chance that their next cast is each attacking spell: {name: probability}. (The rest of the
## probability is casts that are not attacks.)
func spells_of(other: Wizard) -> Dictionary:
	var row := record(other)
	return chances(row["casts"], row["total"], row["holds"])


## The Dirichlet-multinomial estimate behind it: every spell as likely as any other to begin with
## (owner, 2026-12-24, #354), corrected by what this rival has been seen to cast and the pages they
## were seen to take (`theirs`).
static func chances(seen: Dictionary, total: int, theirs := {}) -> Dictionary:
	var base := {}
	var all := 0.0
	for name: String in SpellData.spells:
		if SpellData.spells[name].strikes.is_empty():
			all += 1.0
			continue
		base[name] = 1.0
		# known to be in their book: P(cast | held) = P(cast) / P(held), with P(held) the share of all
		# spells a book is dealt
		if theirs.has(name):
			base[name] = float(SpellData.spells.size()) / float(Pages.EACH.size() + 1)
		all += base[name]
	var concentration := BrainPriors.num("concentration")
	var out := {}
	for name: String in base:
		out[name] = (float(seen.get(name,
			0)) + concentration * float(base[name]) / all) / (float(total) + concentration)
	return out


func stamina(other: Wizard) -> float:
	return float(record(other)["stamina"])


func strength(other: Wizard) -> float:
	return float(record(other)["strength"])


func seen_casting(other: Wizard, spell_name: String) -> bool:
	return record(other)["casts"].has(spell_name)


## The chant a rival is typing, once the words over their head can only be one: its id, or "".
func chant_of(other: Wizard) -> String:
	if not chanting(other):
		return ""
	var words := other.shown_words.to_lower().strip_edges()
	var found := ""
	for id: String in RitualInput.RITUALS:
		if (RitualInput.RITUALS[id]["text"] as String).begins_with(words):
			if found != "":
				return ""
			found = id
	return found


## A rival typing a chant: the words are over their head.
func chanting(other: Wizard) -> bool:
	return is_instance_valid(other) and brain.eyes_see(other) and other.shown_words != ""
