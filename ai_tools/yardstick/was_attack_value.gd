class_name WasAttackValue
extends RefCounted

## What an attack is worth just now, worked out from what the spell does (`Spell.strikes`, the damage it takes and the states of `BodyStates`) against this rival, here: the harm it
## can be expected to do, with what the laws make of it, what its states take from them, where its throw puts them, what it does to the caster, and the chance it finds them at all.
## Everything is in one currency, points of maximum stamina. Nothing here knows one spell from another. The figures here are about bodies and fights, never about a spell.

const HALF_BODY := 24.0
const PACE := 300.0            # pixels a second a wizard walks
const SLOWEST := 30.0
const REACTION := WasSpellFacts.REACTION
const SURE := 0.95             # nothing is certain
const HELD_CHANCE := 0.95      # of one who cannot move
const BUSY := 2.5              # one in the middle of a stroke, a chant or just after a great spell is this many times slower to get out of the way
const READ_PLACED := 0.9       # a stroke drawn on a spot is set down where they were or were thought to be going: they have nearly all its drawing to be elsewhere
const READ_SHOT := 0.25        # and of one that sends something at them
const CYCLE := WasSpellFacts.CYCLE
const FREE_LANDING := WasSpellFacts.FREE_LANDING
const THEIR_RATE := 9.0        # points a second a rival of ordinary danger takes when left to cast
const SPEND_RATE := 8.0        # stamina a second a fighting wizard spends
const LANDED_RATE := 3.0       # points a second that are in fact landed over a long stretch of a fight (what a long curse makes more of)
const MOST_RATE := 20.0        # and the most that can be thrown at a body in a second
const FAINT_LEFT := 3.0        # seconds one who is down is taken to stay down
const STAYS := ["ground", "target", "spot", "sky", "roof"]  # ways of reaching someone that leave a thing where it was put
const LAVA_WORTH := 90.0       # a rival sent into lava (a drop by itself is worth nothing: no fall hurts anyone)
const SPILL_WORTH := 40.0      # what they stand on burnt from under them, over water
const THORN_WORTH := 24.0      # thorns set alight under them
const CUT_SHORT := 20.0        # their stroke or chant broken off
const BEAR_WORTH := 40.0       # a bear has one point: any blow turns it back
const ROOM := 12.0             # what it is worth to a worn wizard to have them farther off (or costs, brought nearer)
const SHOVE_GLIDE := 0.2       # seconds of its speed a thrown body covers
const JOLTED := 4.0           # what being thrown about is worth when it sends them nowhere that harms: their feet and their aim are gone for a moment
const QUICK := 0.8             # a blow that arrives within this many seconds gets in before one who has just spent a great spell can answer
const FALLS := 980.0          # how fast a body thrown up comes down again (the world's pull)
const NEAR_ONLY := 200.0       # what reaches no farther than this can only be cast from close by
const SPLASH_SHARE := 0.5      # how likely the caster is to be caught by its own spell, when it stands within it

var brain: WasWizardBrain
var wizard: Wizard
var last_look := {}  # what the last weighing saw
var last_worth := {}  # spell -> points the last weighing expected of it
var opened_worth := {}  # what each attack it holds in stamina would be worth with the rival open


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## What it sees of the rival and of the fight, once for all the spells it weighs.
func look(foe: Wizard, to_player: Vector2, sees: bool) -> Dictionary:
	var prof := brain.profile
	var combat := brain.combat
	var held: bool = foe.is_frozen() or WizardStatus.is_rooted(foe) or foe.fainted
	var held_for := maxf(maxf(WizardBody.frozen_left(foe), foe.root_time), FAINT_LEFT if foe.fainted else 0.0) if held else 0.0
	var lost := 0.0
	if WizardStatus.is_slowed(foe):
		lost = BodyStates.TABLE["slowed"]["move_lost"]
	var busy: bool = foe.pen.active() or prof.chanting(foe) or foe.daze_time > 0.0 or (prof.recovering(foe) and not WasBrainProfile.off("recover"))
	return {
		"foe": foe, "sees": sees, "dist": to_player.length(), "gap": absf(to_player.x), "aim": absf(to_player.normalized().x), "side": signf(to_player.x),
		"held": held, "held_for": held_for, "still": foe.velocity.length() < 30.0, "pace": maxf(PACE * (1.0 - lost), SLOWEST), "busy": busy, "chanting": prof.chanting(foe),
		"interrupt": foe.pen.active() or prof.chanting(foe), "grounded": WizardNet.stands(foe), "closing": signf(foe.velocity.x) == signf(-to_player.x) and absf(foe.velocity.x) > 60.0,
		"wet": foe.is_wet(), "oiled": foe.is_oiled(), "burning": foe.is_burning(), "frozen": foe.is_frozen(), "hexed": Hex.multiplier(wizard.get_tree(), foe, wizard) > 1.0,
		"shield": WizardStatus.has_shield(foe) and not WasBrainProfile.off("shield"), "submerged": foe.lungs.submerged() and not WasBrainProfile.off("water"),
		"bear": foe.bear.on and not WasBrainProfile.off("bear"), "stone": foe.golem.on, "alone": false,
		"roofed": combat.sheltered(), "ceiling": combat.ceiling_over(brain.sight.seen_center(foe)),
		"lava": combat.lava_beyond(foe) if sees and not WasBrainProfile.off("terrain") else INF,
		"bridge": not WasBrainProfile.off("burn") and combat.on_a_bridge(foe), "thorns": not WasBrainProfile.off("thicket") and combat.thicket_under(foe),
		"their_rate": THEIR_RATE * (0.5 + brain.rival_threat()), "worn": wizard.max_stamina < Wizard.MAX_STAMINA * 0.5 and not WasBrainProfile.off("caution"),
	}


## Whether the spell can do anything at all as things stand.
func possible(spell_name: String, now: Dictionary) -> bool:
	var spell: Spell = SpellData.spells[spell_name]
	var does := spell.strikes
	var by: String = does["by"]
	var foe: Wizard = now["foe"]
	if not now["sees"] and (by in ["shot", "spray", "ray", "front"] or does.get("sight", false)):
		return false
	if now["shield"] and by in ["shot", "lob"]:
		return false  # nothing thrown gets through a Barrier
	if by in ["shot", "lob", "roll", "ray"] and now["aim"] < 0.4:
		return false  # a near-vertical stroke is a poor flick
	if does.get("level", false) and now["aim"] < 0.8:
		return false
	if does.has("reach") and now["dist"] > does["reach"]:
		return false
	match by:
		"dash":  # the caster goes through them: not into a drop or into harm
			var past := (now["dist"] as float + HALF_BODY * 2.0) * float(now["side"])
			return now["dist"] > HALF_BODY and wizard.is_on_floor() and brain.combat.over_ground(past).y - wizard.global_position.y < 150.0 and not brain.danger.in_danger(wizard.global_position + Vector2(past, -10.0))
		"front":
			return now["dist"] < float(does.get("reach", does["half"]))
		"around":
			return now["dist"] < float(does["half"]) - HALF_BODY
		"sky":
			return not now["roofed"]
		"roof":
			return now["ceiling"]
		"ground", "world", "roll":
			return now["grounded"]
		"body":
			return now["grounded"] and now["dist"] < float(does["speed"]) * 2.0 and not WizardShow.shifted(wizard) and wizard.stamina > 80.0 and wizard.max_stamina > 80.0
		"creature":
			if float(does["harm"]) >= Wizard.MAX_STAMINA:  # a hunter that kills at a touch: one at a time, and it wants room to set off
				return now["dist"] > 260.0 and not wizard.get_tree().get_nodes_in_group("snails").any(func(n: Node) -> bool: return n.caster == wizard)
			return now["grounded"] and brain.own_raised() < 2
		"bait":
			return now["grounded"] and now["dist"] > 250.0 and brain.real_page_near(500.0) and brain.mirages_set() < 2
	return not (does.has("shares_cost") and Leech.held_by(wizard.get_tree(), wizard) != null) and not foe.dead


## Seconds from when the stroke is begun, as the rival has to reckon with them, to when it strikes.
func arrives(spell_name: String, now: Dictionary) -> float:
	var does: Dictionary = SpellData.spells[spell_name].strikes
	var drawn := WasBrainStrokes.skilled_stroke(spell_name, WasWizardBrain.ATTACK_DRAW * 0.6, brain.skill, brain.slow)
	var out_of_hand: bool = does["by"] in ["shot", "lob", "roll", "spray", "ray", "front", "around", "dash"]
	var seconds: float = does.get("after", 0.0) + drawn * (READ_SHOT if out_of_hand else READ_PLACED)
	if does.has("speed"):
		seconds += now["dist"] / float(does["speed"])
	return seconds


## The chance that it finds them.
func chance(spell_name: String, now: Dictionary) -> float:
	var does: Dictionary = SpellData.spells[spell_name].strikes
	var by: String = does["by"]
	if by == "world" or by == "bait" or does.has("shares_cost"):
		return 1.0
	if by == "creature" or by == "body":  # what walks after them is shaken off the more easily the slower it is
		var keeps_up := minf(float(does["speed"]) / PACE, 1.0)
		return keeps_up * keeps_up * (1.0 if by == "creature" else exp(-now["dist"] / 300.0))  # (a hold is over long before such a thing has done its work)
	var warned := arrives(spell_name, now)
	if now["held"] and warned <= now["held_for"]:
		return HELD_CHANCE  # it is there before they can move
	var clear: float = (float(does.get("half", HALF_BODY)) + HALF_BODY) / float(now["pace"])  # seconds it takes them to be out of its way once they move
	var late := maxf(warned - clear, 0.0)
	var odds := exp(-late / (REACTION * (BUSY if now["busy"] else 1.0)))
	if now["still"]:
		odds = maxf(odds, WasSpellFacts.STANDING_FLOOR)
	if now["chanting"]:
		odds = maxf(odds, 0.9)
	if does.get("steps", false) and now["still"]:
		odds *= 0.3
	if does.has("waits"):  # it lies in wait: one who is coming this way may walk into it
		odds = maxf(odds, 0.45 if now["closing"] else 0.15)
	return minf(odds, SURE)


## Seconds a free rival stays in a thing that goes on.
func _time_in(does: Dictionary, now: Dictionary) -> float:
	var lasts: float = does.get("lasts", 0.0)
	if does.get("follows", false) or does.has("pull") or does.get("kept_up", false) or does["by"] in ["creature", "body"]:
		return lasts
	if does.get("steps", false):  # it strikes a footfall: one who cannot step, or does not, is not struck
		if now["held"]:
			return 0.0
		return float(does["every"]) if now["still"] else minf(lasts, 2.0 * float(does["half"]) / float(now["pace"]))  # (one standing in it must step sooner or later)
	return minf(lasts, float(now["held_for"]) + (float(does.get("half", HALF_BODY)) + HALF_BODY) / float(now["pace"]) + REACTION)


## The harm one cast does to a rival it finds, with what the laws make of it for the state they are in.
func harm(spell_name: String, now: Dictionary) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	var does := spell.strikes
	var kind := Damage.LIGHTNING if "lightning" in spell.made_of else String(Damage.OF_SCHOOL.get(spell.school, ""))
	var total: float = does.get("harm", 0.0)
	if total <= 0.0:
		return 0.0
	if does.has("every"):
		var moving := now
		if now["frozen"] and Damage.shatters(kind):  # the first blow breaks the ice: they are not held for the rest of them
			moving = now.duplicate()
			moving.merge({"held": false, "held_for": 0.0}, true)
		var time := _time_in(does, moving)
		if does.get("kept_up", false) and not now["alone"]:  # it goes on only while the caster casts nothing else
			time = CYCLE
		if time <= 0.0:
			return 0.0
		total *= maxf(time / float(does["every"]), 1.0)
	if spell.pellets > 1 and spell.spread > 0.0:  # as many pieces as a body at this distance is wide enough to catch
		var arc := maxf(now["dist"], 60.0) * spell.spread
		total *= clampf(WasSpellFacts.BODY / (arc / float(spell.pellets - 1)), 1.0, float(spell.pellets))
	if not WasBrainProfile.off("laws"):
		if kind == Damage.LIGHTNING:
			total *= Substances.SHOCK if now["wet"] else 1.0
			total += SparkStrike.SHOCK if now["submerged"] else 0.0
		if Damage.shatters(kind) and now["frozen"] and not WasBrainProfile.off("shatter"):
			total *= Damage.SHATTER
		if kind == Damage.HEAT and not now["wet"]:  # it sets them alight, twice as long over oil; a burn already on them is not had twice
			var burn := Substances.BURN_DAMAGE / Substances.BURN_GAP * Substances.BURN_SECONDS * (Substances.OILED_BURN if now["oiled"] else 1.0)
			var burning: float = (now["foe"] as Wizard).burning_time * Substances.BURN_DAMAGE / Substances.BURN_GAP
			total += maxf(burn - burning, 0.0)
	if now["hexed"]:
		total *= Hex.BONUS
	if now["stone"]:
		total *= 0.5
	return minf(total, Wizard.MAX_STAMINA)


## What the states it puts on them take away: what they would have cast, and their getting out of the way of what comes next. `rate` is the harm a second this wizard could do.
func states_worth(spell_name: String, now: Dictionary, rate: float) -> float:
	var does: Dictionary = SpellData.spells[spell_name].strikes
	var foe: Wizard = now["foe"]
	var worth := 0.0
	var states: Dictionary = does.get("states", {})
	for state: String in states:
		var seconds: float = states[state]
		if does.has("lasts") and does["by"] in ["spot", "sky", "ground", "spray", "world"]:  # a state a place gives is had while they are in it, and a little after
			seconds = minf(seconds, _time_in(does, now) + 1.0)
		seconds -= _already(foe, state)
		if seconds <= 0.0:
			continue
		var row: Dictionary = BodyStates.TABLE.get(state, {})
		var fresh := maxf(seconds - float(now["held_for"]), 0.0)  # while they are held already there is nothing more of theirs to take
		worth += fresh * float(row.get("cast_lost", 0.0)) * float(now["their_rate"]) * FREE_LANDING
		worth += fresh * float(row.get("move_lost", 0.0)) * rate * (1.0 - FREE_LANDING)
		worth += seconds * (float(row.get("takes", 1.0)) - 1.0) * LANDED_RATE
	if does.has("freezes_after") and (now["held"] or now["still"]) and not now["frozen"]:
		worth += float(BodyStates.TABLE["frozen"]["cast_lost"]) * float(now["their_rate"])
	if does.has("shares_cost"):
		worth += float(does["shares_cost"]) * SPEND_RATE * minf(does["lasts"], 15.0) * 0.4
	if does["by"] == "bait":
		worth += float(does["lasts"]) * rate * (1.0 - FREE_LANDING)
	return worth


## Seconds of a state they have on them already.
func _already(foe: Wizard, state: String) -> float:
	match state:
		"slowed":
			return foe.slow_time
		"wet":
			return foe.wet_time
		"oiled":
			return foe.oiled_time
		"dazed":
			return foe.daze_time
		"mired":
			return foe.sink_time
		"tangled":
			return foe.tangle_time
		"frozen":
			return WizardBody.frozen_left(foe)
		"hexed":
			var curse := Hex.on(wizard.get_tree(), foe)
			return curse.left() if curse != null else 0.0
		"unconscious":
			return 99.0 if foe.fainted else 0.0
		"confused":
			return foe.rage_time
		"fleeing":
			return foe.fear_time
		"silenced":
			return 99.0 if foe.silenced() else 0.0
		"smothered":
			return 99.0 if foe.lungs.smothered else 0.0
		"drained":
			var bleed := Hemorrhage.on(wizard.get_tree(), foe)  # bleeding is the drain now (scripts/spells/hemorrhage.gd)
			return bleed.left() if bleed != null else 0.0
	return 0.0


## What a state that waits for another blow (a soaking, an oil slick) adds to the best blow this wizard holds that follows it.
func setup_worth(spell_name: String, now: Dictionary, ready: Array) -> float:
	var states: Dictionary = SpellData.spells[spell_name].strikes.get("states", {})
	var best := 0.0
	for state: String in ["wet", "oiled"]:
		if not states.has(state) or now[state] or (state == "oiled" and now["wet"]) or WasBrainProfile.off("combo"):
			continue
		var then := now.duplicate()
		then[state] = true
		for follow: String in ready:
			if follow != spell_name and possible(follow, now):
				best = maxf(best, (harm(follow, then) - harm(follow, now)) * chance(follow, then) * 0.7)
	if states.has("wet") and now["burning"] and not WasBrainProfile.off("laws"):  # water puts out the fire on them
		best -= (now["foe"] as Wizard).burning_time * Substances.BURN_DAMAGE / Substances.BURN_GAP
	return best


## The cheapest of these that will surely carry the rival into lava or fire behind them, or "" when there is none, or nothing to carry them there.
func sure_shove(ready: Array, now: Dictionary) -> String:
	var edge: float = now["lava"]
	var best := ""
	for spell_name: String in ready:
		var spell: Spell = SpellData.spells[spell_name]
		if spell.strikes.get("way", "") != "away" or not possible(spell_name, now) or _reaching(_carry(spell.strikes), edge) < 1.0:
			continue
		if best == "" or spell.cost < SpellData.spells[best].cost:
			best = spell_name
	return best


## How far a throw takes a body (a wind goes on pushing while it lasts).
func _carry(does: Dictionary) -> float:
	return float(does.get("throw", 0.0)) * maxf(SHOVE_GLIDE, float(does.get("lasts", 0.0)))


## How surely a throw that carries a body this far takes it to an edge this far off: not at all short of it, wholly at twice it.
func _reaching(carry: float, edge: float) -> float:
	return 0.0 if is_inf(edge) else clampf((carry - edge) / maxf(edge, 1.0), 0.0, 1.0)


## Where it sends them, and what that is worth: into lava, off their stroke, or farther from a worn wizard.
func throw_worth(spell_name: String, now: Dictionary, rate: float) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	var does := spell.strikes
	var worth := 0.0
	var thrown: float = does.get("throw", 0.0)
	var way: String = does.get("way", "")
	if way == "away":  # lava behind them: how surely the throw carries them that far (a wind goes on pushing while it lasts)
		var over := LAVA_WORTH * _reaching(_carry(does), now["lava"])
		worth += over * clampf(brain.skill / 0.65, 0.0, 1.0)  # (it takes some wit to see the kill)
	if way == "away":
		worth += ROOM if now["worn"] and now["dist"] < 250.0 and thrown * SHOVE_GLIDE >= 70.0 else 0.0
	if way == "toward":
		worth -= ROOM if now["worn"] else 0.0
	if thrown >= 300.0 and way != "toward":
		worth += JOLTED
	if way == "up":  # thrown into the air they can only nudge themselves about until they come down
		worth += 2.0 * thrown / FALLS * (1.0 - Wizard.AIR_STEER) * rate * (1.0 - FREE_LANDING)
	if does["by"] == "dash":  # the caster ends up beyond them, close
		worth -= ROOM if now["worn"] else 0.0
	if now["interrupt"] and float(does.get("harm", 0.0)) >= WasWizardBrain.INTERRUPT_DAMAGE:  # only a hit this big breaks a stroke: a shove does not
		worth += CUT_SHORT
	if "fire" in spell.made_of:  # fire takes what they stand on, or what stands round them
		worth += SPILL_WORTH if now["bridge"] else 0.0
		worth += THORN_WORTH if now["thorns"] else 0.0
	return worth


## What it would do to the caster, standing where it does.
func self_cost(spell_name: String, now: Dictionary) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	var does := spell.strikes
	if WasBrainProfile.off("self"):
		return 0.0
	var cost := 0.0
	if does.get("hits_caster", false) and now["dist"] < float(does["half"]) + HALF_BODY:
		var mine := now.duplicate()
		mine.merge({"wet": wizard.is_wet(), "oiled": wizard.is_oiled(), "frozen": wizard.is_frozen(), "hexed": false, "stone": false, "submerged": false, "foe": wizard, "held": false, "still": false, "pace": PACE}, true)
		cost += harm(spell_name, mine)
		for state: String in does.get("states", {}):
			var row: Dictionary = BodyStates.TABLE.get(state, {})
			cost += minf(does["states"][state], 4.0) * (float(row.get("cast_lost", 0.0)) + 0.3 * float(row.get("move_lost", 0.0))) * float(now["their_rate"])
		cost *= SPLASH_SHARE * (1.0 + brain.caution())
	if "fire" in spell.made_of and wizard.is_oiled() and now["dist"] < 200.0:
		cost += Substances.BURN_DAMAGE / Substances.BURN_GAP * Substances.BURN_SECONDS
	return cost


## The harm a second this wizard could do with what it holds ready, which is what a held rival has to fear.
func rate_of(ready: Array, now: Dictionary) -> float:
	var best := 0.0
	for spell_name: String in ready:
		if possible(spell_name, now):
			best = maxf(best, harm(spell_name, now) * chance(spell_name, now) / CYCLE)
	return clampf(best, LANDED_RATE * 2.0, MOST_RATE)  # (there is always something to do to one who is held)


## What one cast is expected to be worth, in points of maximum stamina.
func expected(spell_name: String, now: Dictionary, ready: Array, rate: float) -> float:
	if not possible(spell_name, now):
		return 0.0
	var odds := chance(spell_name, now)
	var hurts := harm(spell_name, now)
	if now["bear"] and hurts > 0.0:
		hurts = BEAR_WORTH
	var gain := hurts + states_worth(spell_name, now, rate) + setup_worth(spell_name, now, ready) + throw_worth(spell_name, now, rate)
	return clampf(gain * odds - self_cost(spell_name, now), 0.0, Wizard.MAX_STAMINA)


## Whether the thing its last cast of an attack left in the world is still there, between it and its rival, so that another would add nothing: looked for, not timed
## (as `WasHelpValue.still_stands` does for what is cast for oneself). Only for attacks that put down something that stays.
func still_between(spell: Spell, foe: Wizard) -> bool:
	if float(spell.strikes.get("lasts", 0.0)) <= 0.0 or not spell.strikes["by"] in STAYS:
		return false
	var half := float(spell.strikes.get("half", 0.0))
	var mine := wizard.global_position.x
	var theirs := brain.sight.seen_center(foe).x
	for thing: Variant in wizard.made.get(spell.spell_name, []):
		if not is_instance_valid(thing) or (thing as Node).is_queued_for_deletion() or not thing is Node2D:
			continue
		var at: Vector2 = (thing as Node2D).global_position
		if at.x >= minf(mine, theirs) - half and at.x <= maxf(mine, theirs) + half and wizard.eyes.on_screen(at):
			return true
	return false


## How much each of these attacks is wanted: what it can be expected to do, weighed against what it costs the more the less there is in hand.
func weigh(names: Array, ready: Array, foe: Wizard, to_player: Vector2, sees: bool) -> Dictionary:
	var now := look(foe, to_player, sees)
	last_look = now
	now["alone"] = ready.size() == 1
	var prof := brain.profile
	var rate := rate_of(ready, now)
	var scarcity := 0.35 + 0.65 * clampf(1.0 - wizard.stamina / 120.0, 0.0, 1.0)
	var skill := clampf(brain.skill / 0.65, 0.0, 1.0)
	var own_there := brain.combat.own_harm_on(foe)
	var share := wizard.max_stamina / Wizard.MAX_STAMINA
	var answerless: bool = now["held"] or foe.daze_time > 0.0 or now["chanting"] or prof.cast_age(foe) < 1.0
	var scores := {}
	last_worth = {}
	var opened := now.duplicate()  # what each would be worth with the rival open: what stamina is kept for
	opened.merge({"held": true, "held_for": FAINT_LEFT, "still": true, "busy": true}, true)
	brain.price.openings = []
	brain.price.chances = []
	opened_worth = {}
	for spell_name: String in names:
		var spell: Spell = SpellData.spells[spell_name]
		if brain.knows(spell_name) and not spell.pays_max():
			opened_worth[spell_name] = expected(spell_name, opened, ready, rate)
			brain.price.openings.append([spell.cost, opened_worth[spell_name]])
		var worth := 0.0 if still_between(spell, foe) else expected(spell_name, now, ready, rate)
		last_worth[spell_name] = worth
		if brain.knows(spell_name) and not spell.pays_max():
			brain.price.chances.append([spell.cost, worth])
		if worth <= 0.0:
			scores[spell_name] = 0.0
			continue
		var by: String = spell.strikes["by"]
		var price := maxf(spell.cost, 1.0)
		if spell.size_from == Spell.Size.STEP_LENGTH:  # it costs by how far it carries
			price = maxf(spell.cost_for({"length": now["dist"] + HALF_BODY * 2.0}), 1.0)
		var k := clampf(scarcity * WasBrainProfile.knob("minding", 1.0), 0.0, 1.0)
		if spell.pays_max():  # what is paid in blood is a wound
			price *= 2.5
			k = maxf(k, 0.5)
		var score := pow(worth, 1.0 + k) / pow(price, k)
		score = pow(score, WasBrainProfile.knob("sharp", 2.0))  # (the best is taken more often than the rest, and not always: a person varies)
		if spell.pays_max():
			score *= 0.25 if share < 0.45 else (0.6 if share < 0.7 else 1.0)
		if own_there and by in ["target", "spot", "sky", "roof", "ground", "around"]:
			score *= 0.2  # its own is on them already
		if not WasBrainProfile.off("clever"):
			if brain.style == "sniper" and by in ["shot", "lob", "ray", "sky"] or brain.style == "aggressive" and by in ["spray", "front", "around", "body"] or brain.style == "trapper" and by in ["ground", "spot", "roof"]:
				score *= lerpf(1.0, 1.4, skill)  # each wizard has a way of fighting, so no two matches go alike
			if SpellData.spells.keys().any(func(n: String) -> bool: return SpellData.spells[n].covers == "shield" and prof.shown(foe, n)) and not WasBrainProfile.off("shield"):  # they have been seen to raise one: what it turns is wanted less, and what it cannot touch more
				score *= lerpf(1.0, 0.3 if by in ["shot", "lob"] else (1.8 if by in ["sky", "ground", "roof", "world"] else 1.0), skill)
			score *= prof.form(spell_name, now["gap"])  # what has landed this match is cast more, what keeps missing less
		var far: float = spell.strikes.get("reach", spell.strikes.get("half", 0.0) if by in ["front", "around"] else INF)
		if far <= NEAR_ONLY + 40.0 and not WasBrainProfile.off("caution"):  # worn down, it will not go in close; whole, against one who is hurt, it does
			score *= 0.4 if now["worn"] else (1.4 if wizard.max_stamina > Wizard.MAX_STAMINA * 0.8 and prof.hurt(foe) else 1.0)
		if prof.recovering(foe) and not WasBrainProfile.off("recover") and arrives(spell_name, now) < QUICK:  # one who has just spent a great spell is slow to answer a quick one
			score *= 2.0
		if spell.cost >= 50.0 and not spell.pays_max() and not WasBrainProfile.off("window"):  # the dear spells wait for a rival who cannot answer them
			score *= 1.8 if answerless else 0.5
		scores[spell_name] = score
	return scores
