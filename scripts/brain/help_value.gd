class_name HelpValue
extends RefCounted

## What a spell cast for oneself is worth just now, worked out from what it does (`Spell.helps`, `heal`, `lasts`, `absorbs`, `blows`) and the state the wizard is in. The currency is
## the attacks' own: points of maximum stamina saved, given back or (for what neither heals nor shields) judged worth as much. Nothing here knows one spell from another; the figures
## here are about bodies and fights, never about a spell.

const HORIZON := 8.0        # seconds of a fight it reckons on: what a defense would save after that is not counted
const LIGHT_WORTH := 25.0   # to see again in the dark
const SEEN_FULL := 30.0     # a light lasting this long is as good as any
const HASTE_WORTH := 15.0   # to be quick and to have its strength back
const AMBUSH_WORTH := 30.0  # to strike first from out of sight
const FIND_WORTH := 25.0    # to know where a rival it has lost is
const CLAW_BLOWS := 3.0     # swipes a shape of claws lands before it is struck
const COVERED := 0.35       # the share of what is coming that a cloud or a darkness keeps off (they cannot aim)
const WALLED := 0.6         # and a wall, of what comes straight along the ground
const WALL_STANDS := 6.0
const KEPT := 0.6           # a spring is left behind when it is walked away from, so only this much of what is missing is counted on
const SNAIL_WORTH := 150.0  # a snail on its heels is death
const SMALL_BLOWS := 0.3    # what is left of a shield of a few blows against a rival who deals many small ones
const HEAVY := 30.0         # a blow this big is a heavy one
const LEAST := 3.0          # less than this is not worth casting

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## What it sees of itself and of the fight.
func look(to_player: Vector2, sees: bool, fighting: bool) -> Dictionary:
	var gap := absf(to_player.x)
	var low := wizard.max_stamina < Wizard.MAX_STAMINA * 0.45
	return {
		"sees": sees, "fighting": fighting, "gap": gap, "low": low,
		"deficit": Wizard.MAX_STAMINA - wizard.max_stamina,
		"worn": wizard.max_stamina < Wizard.MAX_STAMINA * WizardBrain.MEND_BELOW and not wizard.shifted() and wizard.is_on_floor() and wizard.mending.kind == "",
		"incoming": maxf(brain.pressure, 0.3) * SpellFacts.TYPICAL_BLOW / SpellFacts.BLOW_GAP + wizard.mending.recent_loss() / 10.0,  # points a second coming at it, from what has lately
		"hurting": fighting and (brain.pressure > 0.5 or wizard.mending.recent_loss() > 5.0),
		"dark": brain.in_dark(),
		"tired": brain.mend.resting or wizard.stamina < 35.0,
		"lost": brain.goal != "page" and brain.scent <= 0.0 and brain.opponent == null,  # (it has lost track of everyone; it cannot know whether anyone is left)
		"ambush": not fighting and gap > 360.0 and gap < 900.0 and brain.skill >= 0.4 and wizard.fade_time <= 0.0 and not BrainProfile.off("ambush"),
	}


## What one cast is worth, in points. `known` is every such spell it holds.
func worth(spell_name: String, now: Dictionary) -> float:
	var spell: Spell = SpellData.SPELLS[spell_name]
	var helps := spell.helps
	var total := 0.0
	if spell.heals():
		total += _heal(spell, now)
	if helps.has("light"):
		total += _light(helps, now)
	if helps.get("washes", false):
		total += _wash()
	if helps.has("haste") and (now["tired"] or (now["fighting"] and now["gap"] > WizardBrain.FAR)) and wizard.adrenaline_time <= 0.0:
		total += HASTE_WORTH
	if helps.has("finds") and now["lost"]:
		total += FIND_WORTH
	if helps.has("hides") and wizard.fade_time <= 0.0:
		if now["ambush"]:
			total += AMBUSH_WORTH
		if now["fighting"] and now["low"] and now["gap"] > 140.0:
			total += float(now["incoming"]) * HORIZON
	if helps.has("claws") and now["fighting"] and now["sees"] and now["gap"] < 260.0 and wizard.max_stamina > 90.0 and not wizard.shifted():
		total += float(helps["claws"]) * CLAW_BLOWS / (1.0 + brain.pressure) + SpellFacts.TYPICAL_BLOW  # (one blow ends the shape, so under fire few swipes land; that blow does not hurt them)
	if helps.has("slows_near") and now["sees"] and now["gap"] < 260.0 and wizard.max_stamina > 60.0:
		total += float(now["incoming"]) * HORIZON * spell.absorbs
	elif spell.covers == "lure" and now["fighting"] and not BrainProfile.off("decoy"):
		total += _lure(spell, now)
	elif spell.absorbs > 0.0 and not helps.has("slows_near") and now["hurting"]:
		total += _shield(spell, now)
	if spell.covers == "screen" and now["hurting"] and now["gap"] > 150.0:
		total += float(now["incoming"]) * minf(spell.cover_lasts, HORIZON) * COVERED
	if helps.has("wall"):
		total += _wall(now)
	return total if total >= LEAST else 0.0


func _heal(spell: Spell, now: Dictionary) -> float:
	var helps := spell.helps
	if not now["worn"]:
		return 0.0
	var wet := wizard.is_wet()
	if "burning" in spell.applies and (wet or wizard.oiled_time > 0.0 or wizard.max_stamina >= Wizard.MAX_STAMINA * 0.4):
		return 0.0  # a sear does nothing on a wet body, burns twice as long on an oiled one, and is only for the badly worn
	var busy: bool = now["fighting"] and now["sees"] and now["gap"] <= 500.0
	if helps.get("hit_ends", false) and busy:
		return 0.0
	if helps.get("stays", false):  # a thing in the world, which anyone may use: not with a rival close, and one is enough
		if (now["fighting"] and now["sees"] and now["gap"] <= 600.0) or HealingSpring.of(wizard.get_tree(), wizard) != null:
			return 0.0
		return float(now["deficit"]) * KEPT
	return minf(SpellFacts.net_heal(spell.spell_name, wet), now["deficit"])


func _light(helps: Dictionary, now: Dictionary) -> float:
	if not now["dark"] or (helps.get("at_them", false) and not now["fighting"]):
		return 0.0
	return LIGHT_WORTH * minf(float(helps["light"]), SEEN_FULL) / SEEN_FULL * (1.0 if helps.get("follows", false) else 0.5)


## What is on it that water takes off, in what it would otherwise cost.
func _wash() -> float:
	var total := wizard.burning_time * Substances.BURN_DAMAGE / Substances.BURN_GAP
	var curse := Hex.on(wizard.get_tree(), wizard)
	if curse != null:
		total += curse.left() * AttackValue.LANDED_RATE
	if Hemorrhage.on(wizard.get_tree(), wizard) != null:
		total += Hemorrhage.SECONDS * 0.5 * Hemorrhage.HARM / Hemorrhage.TICK
	for snail: InvincibleSnail in wizard.get_tree().get_nodes_in_group("snails"):
		if snail.target == wizard:
			total += SNAIL_WORTH
	return total


## A shadow to throw blows at: worth the more against a rival seen to have heavy ones.
func _lure(spell: Spell, now: Dictionary) -> float:
	var heaviest := 0.0  # the heaviest blow they have been seen to have
	for seen: String in SpellData.that_strike():
		if brain.profile.shown(brain.opponent, seen):
			heaviest = maxf(heaviest, float(SpellData.SPELLS[seen].strikes.get("harm", 0.0)))
	if brain.pressure <= 0.3 or (brain.pressure <= 1.2 and heaviest < HEAVY):
		return 0.0
	return (float(now["incoming"]) * minf(spell.lasts, HORIZON) + heaviest) * spell.absorbs


## A shield: the harm it takes away before it is spent.
func _shield(spell: Spell, now: Dictionary) -> float:
	if spell.blows > 0:
		if wizard.veil > 0 or (spell.pays_max() and brain.caution() > 0.0 and not BrainProfile.off("veil")):
			return 0.0  # one is enough, and what is paid in blood is not paid when wounded
		var saved := float(spell.blows) * SpellFacts.TYPICAL_BLOW * spell.absorbs * clampf(brain.pressure, 0.0, 1.5)
		var small: Array = SpellData.that_strike().filter(func(n: String) -> bool: return SpellData.SPELLS[n].pellets > 1 or SpellData.SPELLS[n].strikes.has("every"))
		if not BrainProfile.off("veil") and brain.profile.shown_any(brain.opponent, small):
			saved *= SMALL_BLOWS  # many small blows strip it at once
		return saved
	if "sturdy" in spell.applies and wizard.obsidian_time > 0.0:
		return 0.0
	return float(now["incoming"]) * minf(spell.lasts, HORIZON) * spell.absorbs


## A wall between them stops what comes straight along the ground.
func _wall(now: Dictionary) -> float:
	if not now["sees"] or now["gap"] <= 110.0 or now["gap"] >= 380.0:
		return 0.0
	var after_it: bool = not BrainProfile.off("wall") and brain.profile.after_me(brain.opponent) and brain.profile.shown_any(brain.opponent, SpellData.that_come("straight"))
	if not after_it and brain.pressure <= 0.8:
		return 0.0
	return float(now["incoming"]) * WALL_STANDS * WALLED * (1.4 if after_it else 1.0)


## How much each of these is wanted: its worth against what it costs, the more so the less there is in hand.
func weigh(names: Array, to_player: Vector2, sees: bool, fighting: bool) -> Dictionary:
	var now := look(to_player, sees, fighting)
	var scarcity := 0.35 + 0.65 * clampf(1.0 - wizard.stamina / 120.0, 0.0, 1.0)
	var k := clampf(scarcity * BrainProfile.knob("minding", 1.0), 0.0, 1.0)
	var scores := {}
	for spell_name: String in names:
		if not brain.ready_to_cast(spell_name):
			continue
		var value := worth(spell_name, now)
		if value <= 0.0:
			continue
		var spell: Spell = SpellData.SPELLS[spell_name]
		var price := maxf(spell.cost, 1.0) * (2.5 if spell.pays_max() else 1.0)
		scores[spell_name] = pow(pow(value, 1.0 + k) / pow(price, k), BrainProfile.knob("sharp", 2.0))
	return scores
