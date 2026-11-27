class_name BrainCombat
extends RefCounted

## How an AI wizard fights: when and what it attacks with, the footwork around a rival, how it answers a shot (a dodge, a Barrier, a blink), where it stands and when it goes for a way up to a rival.

## How much each attack has come to for the AI in play (tools/ai_yield.py: the damage that followed a cast, per cast, over many duels), as a share of what
## a spell of its kind is worth: a person who has fought a lot knows which of their spells land and which are thrown away. Spells not named count for 1.
const WORTH := {
	"Scythe": 2.0, "Spark": 1.6, "Stonefall": 1.5, "Spore Puff": 1.5, "Fire Breath": 1.4, "Hemorrhage": 1.0, "Eldritch Blast": 1.0, "Ignite": 1.0, "Barbs": 1.0,
	"Stalagmite": 1.0, "Pebble": 0.55, "Frostbolt": 0.4, "Insect Plague": 0.45, "Ice Prison": 0.25, "Blizzard": 0.3, "Tornado": 0.3, "Firewall": 0.3,
}

## What a rival's drawn spell does, by where it lands: on the place that was drawn. (A bolt is not here: a flick is drawn too quickly to answer, and a spell at arm's length leaves no time.)
const PLACED := ["Stonefall", "Stalagmite", "Sinkhole", "Firewall", "Bramble", "Flytrap", "Ice Prison", "Black Hole", "Supernova", "Hailstorm", "Blizzard", "Tornado", "Spark", "Silence", "Thunderclap", "Hemorrhage", "Insect Plague", "Icicles", "Immortal Snail"]
## The spells a Barrier turns away (it takes only what is thrown): against a rival behind one, or who is known to raise one, the rest are used.
const SHOTS := ["Ignite", "Frostbolt", "Barbs", "Pebble"]
## The spells that land where they are drawn and catch whoever is near there, the caster too, with how near (px) the caster may be to the rival before casting one
## at them would catch the caster as well. A person learns this the first time their own swarm turns on them (owner's duel, 2026-11-21: an AI cast seven Insect
## Plagues at a rival a hundred pixels off and was stung by its own swarm).
const OWN_HARM := {"Insect Plague": 170.0, "Stonefall": 90.0, "Blizzard": 200.0, "Hailstorm": 140.0, "Supernova": 340.0, "Black Hole": 220.0, "Firewall": 90.0, "Tornado": 120.0, "Spark": 70.0, "Earthquake": 0.0}
const THRIFT_BITE := 6.0  # how hard what a spell costs weighs on the choice (1 was the first try; the cheap-shot bot tied the level-9 brain, so cost matters more)
const REVERSE_HOLD := 0.6  # seconds before it turns the other way after it has turned
var defend_cooldown := 0.0
const CHASE_STRAYS := 3.0   # tiles a rival may stray from where it thought of going before it thinks again
const CUT_DROP := 150.0
const CUT_WIDE := 330.0
const CHASE_LOST := 260.0   # pixels they may be from there before it gives the chase up
var _chase_to := WorldNav.NONE
var escape_commit := 0.0     # seconds it keeps the way it chose out of danger
var escape_dir := 0.0
var escape_time := 0.0
var strafe := 0.0
var strafe_timer := 0.0
var threat_dir := Vector2.ZERO
var numbered: Array[String] = []  # the spells whose worth this time was worked out from their own numbers (see SpellFacts), so the old table and the thrift do not count again
var recent: Array[String] = []  # its last two attacks, which it avoids repeating
var roof_dir := 0.0   # the way it chose to a roof, which it keeps for a moment (see roof_walk)
var roof_timer := 0.0
var step_last := 0.0   # the way it last walked, and when it took it (see footwork): a person does not turn on the spot every frame
var step_since := -10.0
var hop_timer := 1.5  # counting down to its next hop while it walks

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The weights the last choice of an attack was made from, spell by spell (what the drills read: the share a spell had of them is the exact chance it was cast with).
var last_scores := {}


## Picks an attack for the situation and starts drawing it. Returns false if nothing is worth casting now.
func attack(to_player: Vector2, sees: bool) -> bool:
	var foe: Wizard = brain.opponent
	if absf(to_player.x) > BrainProfile.knob("range", WizardBrain.ATTACK_RANGE):
		return false  # too far off to aim at you: it waits for you to come within reach
	var gap := absf(to_player.x)
	var still: bool = foe.velocity.length() < 30.0
	var stuck: bool = brain.held(foe)
	var grounded: bool = foe.stands()
	var closing: bool = signf(foe.velocity.x) == signf(-to_player.x) and absf(foe.velocity.x) > 60.0
	var aim_ok := absf(to_player.normalized().x) > 0.4  # a near-vertical stroke is a poor flick
	var brink: bool = sees and gap < 300.0 and not BrainProfile.off("terrain") and (edge_beyond(foe) or lava_beyond(foe))  # a rival at the edge of a drop or of lava
	var scores := {
		"Ignite": (2.0 if gap > 140.0 else 0.8) if sees and aim_ok else 0.0,
		"Frostbolt": (0.4 if foe.is_slowed() else 1.6) if sees else 0.0,
		"Spark": 2.2 if still or stuck else 1.0,
		"Stonefall": 3.0 if stuck else (1.8 if still else 0.5),
		"Icicles": 2.0 if ceiling_over(brain.sight.seen_center(foe)) else 0.0,  # they hang from a ceiling, wherever there is one over you
		"Spore Puff": 1.6 if gap < 240.0 else 0.0,
		"Stalagmite": (2.0 if still or stuck else 1.0) if grounded and gap < 360.0 else 0.0,
		"Bramble": (1.4 if closing else 0.7) if grounded and gap > 100.0 else 0.0,
		"Flytrap": 1.3 if grounded and (still or stuck) else 0.0,  # a trap snaps shut on whoever stands in it
		"Sinkhole": 1.5 if grounded and (still or stuck) and gap < 340.0 else 0.0,
		"Hex": 1.4 if Hex.multiplier(wizard.get_tree(), foe) <= 1.0 else 0.0,
		"Vacuum": 1.5 if not foe.lungs.smothered and gap < 400.0 else 0.0,
		"Faint": 1.6 if not foe.fainted and gap < 400.0 else 0.0,
		"Fight or Flight": 0.6 if foe.rage_time <= 0.0 and foe.fear_time <= 0.0 else 0.0,
		"Silence": (1.8 if foe.pen.active() else 0.6) if gap > Silence.RADIUS + 45.0 else 0.0,  # the ring is drawn round you, so well clear of it
		"Tide Surf": 1.0 if grounded and gap > 110.0 and gap < 320.0 else 0.0,
		"Thunderclap": 1.7 if gap < Thunderclap.RADIUS - 40.0 and foe.daze_time <= 0.0 else 0.0,
		"Tornado": (0.6 + brain.pressure * 0.5) if gap < 260.0 else 0.2,
		"Ice Prison": 1.3 if gap < 360.0 and not stuck else 0.0,
		"Mudslide": 1.1 if grounded and not stuck else 0.0,
		"Black Hole": (0.4 + brain.pressure * 0.4) if gap < 300.0 else 0.0,
		"Firewall": (1.6 if closing else 0.5) if gap < 280.0 and gap > 90.0 else 0.0,
		"Blizzard": 0.4 if grounded else 0.0,
		"Fire Breath": 1.8 if gap < 240.0 else 0.0,
		"Earthquake": 1.5 if grounded and gap < 300.0 and own_walkers_near(300.0) < 2 else 0.0,
		"Barbs": 1.7 if sees and aim_ok and gap < 300.0 else 0.0,
		"Pebble": (1.3 if gap < 460.0 else 0.0) if aim_ok else 0.0,  # lobbed, so it needs no clear line
		"Hailstorm": 1.5 if gap < 420.0 and not sheltered() else 0.0,
		"Thorn Whip": 1.3 if sees and aim_ok and gap > 110.0 and gap < 340.0 else 0.0,  # it drags you in
		"Insect Plague": 1.2 if gap < 480.0 else 0.0,
		"Flaming Sphere": 1.3 if grounded and aim_ok and gap > 120.0 and gap < 620.0 else 0.0,  # it rolls along the ground toward you
		"Mirage": 0.9 if gap > 250.0 and grounded and brain.real_page_near(500.0) and brain.mirages_set() < 2 else 0.0,  # a bait set among real pages, with the rival still some way off; nonsense at arm's length, or where no page lies
		"Golem": 1.3 if gap < 320.0 and grounded and wizard.stamina > 80.0 and wizard.max_stamina > 80.0 and not wizard.shifted() else 0.0,  # a rival close at hand: it goes in with stone fists
		"Raise Dead": 1.2 if gap < 560.0 and grounded and wizard.max_stamina > 120.0 and brain.own_raised() < 2 else 0.0,
		"Leech": 1.0 if sees and aim_ok and gap < Leech.REACH - 40.0 and Leech.held_by(wizard.get_tree(), wizard) == null else 0.0,
		"Eldritch Blast": 1.4 if sees and gap > 120.0 and gap < 560.0 else 0.0,  # slow, and it bends toward you
		"Jolt": (1.6 if foe.is_wet() else 1.2) if sees and absf(to_player.normalized().x) > 0.8 and gap > 80.0 and gap < 480.0 else 0.0,  # drawn across: a steep bolt would be read as a Spark  # it strikes at once, and a soaked rival takes it hard
		"Hemorrhage": 1.2 if sees and gap < 420.0 else 0.0,
		"Immortal Snail": 1.1 if gap > 260.0 and wizard.max_stamina > 150.0 and not wizard.get_tree().get_nodes_in_group("snails").any(func(n: Node) -> bool: return n.caster == wizard) else 0.0,  # slow: it wants a rival who is not about to be on top of you
		"Supernova": 1.4 if gap < 560.0 and wizard.max_stamina > 140.0 and not sheltered() else 0.0,  # a sun that hangs about: it likes a rival who stays near
		"Scythe": 2.0 if sees and gap < 110.0 else 0.0,  # only at arm's length
		"Water Jet": 0.9 if sees and gap < 240.0 and not foe.is_wet() else 0.0,  # it does no harm: it soaks, and a soaked wizard takes lightning hard
		"Oil Slick": 1.0 if grounded and gap > 110.0 and gap < 380.0 and not foe.is_oiled() else 0.0,  # and oil waits for a flame
	}
	if sheltered():
		# Under a platform: lightning from above cannot reach you.
		scores["Spark"] = 0.0
	if not sees:
		# Behind cover: only spells that come from above or along the ground reach you.
		for spell_name in ["Ignite", "Frostbolt", "Ice Prison", "Black Hole", "Firewall", "Fire Breath", "Barbs", "Thorn Whip", "Leech", "Eldritch Blast", "Hemorrhage", "Scythe"]:
			scores[spell_name] = 0.0
	if foe.has_shield() and not BrainProfile.off("shield"):
		for spell_name in SHOTS:  # nothing thrown gets through a Barrier: it uses what does not have to be thrown
			scores[spell_name] = 0.0
	if not BrainProfile.off("self"):
		for spell_name in OWN_HARM:
			if scores.has(spell_name) and gap < OWN_HARM[spell_name]:
				scores[spell_name] = 0.0  # it would be caught in it too
		if _own_harm_on(foe):  # a storm, a swarm or a fire of its own is on the rival already: a second is wasted (and the first already does the work)
			for spell_name in PLACED:
				if scores.has(spell_name):
					scores[spell_name] *= 0.2
	if BrainProfile.off("spamonly"):  # (a test opponent, never a way the game plays: a wizard that throws only the cheap shots, to see how the AI fares against one; tools/ai_ab.py spamonly N)
		for spell_name in scores.keys():
			if spell_name not in ["Barbs", "Frostbolt", "Ignite", "Pebble"]:
				scores[spell_name] = 0.0
		scores["Barbs"] = maxf(scores["Barbs"], 1.0) if sees else 0.0
		scores["Frostbolt"] = maxf(scores["Frostbolt"], 1.0) if sees else 0.0
	else:
		var plain := scores.duplicate()
		_cleverness(scores, foe, gap)
		var wise := scores.duplicate()  # (what it knows of this rival and the laws has been put on the scores: a flame against plants, ice against water)
		_thrift(scores, foe)
		if not BrainProfile.off("facts"):
			numbered = _by_numbers(scores, plain, wise, foe, gap, still, stuck)
	for spell_name in scores.keys():
		if not numbered.has(spell_name):
			scores[spell_name] *= WORTH.get(spell_name, 1.0)
		if not brain.ready_to_cast(spell_name):
			scores[spell_name] = 0.0
		elif spell_name in recent:
			scores[spell_name] *= BrainProfile.knob("repeat", 0.25)  # it does not keep repeating itself
	var shoves := brink and brain.ready_to_cast("Push")  # (it sees the kill, and may shove instead of what it chose: see below)
	var shove_odds := minf(brain.skill * 1.3, 1.0) if shoves else 0.0
	last_scores = _odds(scores, shove_odds)
	var choice := pick(scores)
	MatchRecorder.decision(wizard, choice, scores, gap, sees)
	if shoves and brain.rng.randf() < shove_odds:
		choice = "Push"  # it sees the kill: a shove sends the rival over, and nothing else it holds is worth as much just then
	if choice == "":
		return false
	brain.profile.note_try(choice, gap)
	recent.push_front(choice)
	if recent.size() > 2:
		recent.pop_back()
	brain.hand.begin_cast(choice, brain.hand.attack_stroke(choice), BrainStrokes.skilled_stroke(choice, WizardBrain.ATTACK_DRAW * 0.6, brain.skill, brain.slow), true)  # (as long as a person takes over it: a fireball is a flick)
	return true


## The chance each spell has of being the one cast: its share of the weights, less the part that a shove takes when it sees the kill (`shove_odds`). What the drills read.
func _odds(scores: Dictionary, shove_odds: float) -> Dictionary:
	var total := 0.0
	for spell_name: String in scores:
		total += maxf(scores[spell_name], 0.0)
	var odds := {}
	for spell_name: String in scores:
		odds[spell_name] = maxf(scores[spell_name], 0.0) / total * (1.0 - shove_odds) if total > 0.0 else 0.0
	if shove_odds > 0.0:
		odds["Push"] = odds.get("Push", 0.0) + shove_odds
	return odds


## What a spell costs weighs on the choice, and more the less it has in hand: a person who spams a cheap shot keeps their stamina for the moment it counts, and one who throws
## a dear spell every time is dry when the fight is decided (owner's duels, 2026-11-21: the owner kept 62% of their stamina in hand, the AI 29%, and the owner's cheap
## shots landed more often). A spell paid in blood is judged elsewhere.
func _thrift(scores: Dictionary, foe: Wizard) -> void:
	var prof := brain.profile
	if BrainProfile.off("thrift") or foe.is_frozen() or foe.daze_time > 0.0 or foe.fainted or foe.is_rooted() or prof.chanting(foe) or prof.cast_age(foe) < 1.0:
		return  # (a rival who cannot answer is the time for the dear spell: see the `window` idea in _cleverness)
	var bite := (0.35 + 0.65 * clampf(1.0 - wizard.stamina / 120.0, 0.0, 1.0)) * BrainProfile.knob("thrift", THRIFT_BITE)
	for spell_name in scores.keys():
		if scores[spell_name] > 0.0 and SpellData.SPELLS.has(spell_name) and not SpellData.SPELLS[spell_name].pays_max():
			scores[spell_name] *= clampf(pow(16.0 / maxf(SpellData.SPELLS[spell_name].cost, 6.0), bite), 0.2, 3.0)


## Gives each attack that has damage figures the worth its own numbers give it (`SpellFacts.worth`) in place of the old hand-set weight, for the ones the situation allows
## (the scores so far say which those are: zero is out; what the wizard knows of this rival and of the world's laws, which `_cleverness` put on the scores, is kept as a multiplier on the worth). The weights are then scaled so that together they weigh what the old ones did against the other spells (a golem, a snail, a trap),
## which have no figures yet: this chooses between the attacks, not between attacking and the rest. Returns the spells it worked out.
func _by_numbers(scores: Dictionary, plain: Dictionary, wise: Dictionary, foe: Wizard, gap: float, still: bool, stuck: bool) -> Array[String]:
	var done: Array[String] = []
	var fresh := {}
	var old_sum := 0.0
	var new_sum := 0.0
	var scarcity := 0.35 + 0.65 * clampf(1.0 - wizard.stamina / 120.0, 0.0, 1.0)
	var minding := BrainProfile.knob("minding", 1.0)
	var open: Array = scores.keys().filter(func(n: String) -> bool: return scores[n] > 0.0)
	var rate := SpellFacts.damage_rate(open, gap)  # what a rival held down could be made to take, a second at a time
	var touch: bool = foe.wolf.on and not BrainProfile.off("wolf")  # (a werewolf has one point of strength: any blow that lands turns it back)
	var hopeless: Array[String] = []
	for spell_name: String in scores.keys():
		if scores[spell_name] > 0.0 and SpellFacts.known(spell_name):
			if BrainProfile.off("nb_control") if SpellFacts.controls(spell_name) else BrainProfile.off("nb_attack"):
				continue  # (this kind of spell is weighed the old way for a seat that has its switch off: it is not worked out here, so its old weight stands)
			var knowing: float = float(wise[spell_name]) / float(plain[spell_name]) if float(plain.get(spell_name, 0.0)) > 0.0 else 1.0  # what knowing the rival and the laws made of it
			var held_for := rate
			if SpellFacts.controls(spell_name) and not BrainProfile.off("affordable"):  # the attacks it would follow a hold with are paid for from what it has left after this spell
				held_for = SpellFacts.damage_rate(open, gap, maxf(wizard.stamina - SpellData.SPELLS[spell_name].cost, 0.0), SpellData.SPELLS[spell_name].hold)
			if not touch and not BrainProfile.off("floor") and SpellFacts.expected_harm(spell_name, gap, stuck, still, false, held_for) < SpellFacts.MIN_EXPECTED:
				hopeless.append(spell_name)  # (it could do next to nothing: it is not cast, and not left to the old weight either)
				continue
			var worth := SpellFacts.worth(spell_name, gap, stuck, still, scarcity, minding, touch, held_for) * knowing
			if worth > 0.0:
				fresh[spell_name] = worth
				old_sum += float(scores[spell_name]) * WORTH.get(spell_name, 1.0)  # what the old weight (and thrift) made of it
				new_sum += worth
	for spell_name in hopeless:
		scores[spell_name] = 0.0
		done.append(spell_name)
	if new_sum <= 0.0:
		return done
	var scale := old_sum / new_sum
	for spell_name: String in fresh.keys():
		scores[spell_name] = fresh[spell_name] * scale
		done.append(spell_name)
	return done


## Whether something harmful it cast itself is about the rival now (it sees its own spells as anyone would).
func _own_harm_on(foe: Wizard) -> bool:
	var at := brain.sight.seen_center(foe)
	for node in wizard.get_tree().get_nodes_in_group("danger"):
		if node is Node2D and is_instance_valid(node) and node.get("caster") == wizard and not node.is_in_group("shots") and (node as Node2D).global_position.distance_to(at) < 220.0:
			return true
	return false


## Raises or lowers what a spell is worth for what it knows of this rival and of its own state: a person does not only ask what is strongest but what suits
## the rival (a flame is answered with water), what sets up the next blow (a slowing bolt before a heavy one) and what it can afford (blood is a wound).
## A less skilled wizard thinks of less of this.
func _cleverness(scores: Dictionary, foe: Wizard, gap: float) -> void:
	if BrainProfile.off("clever"):
		return
	var prof := brain.profile
	var k := clampf(brain.skill / 0.65, 0.0, 1.3)
	if foe.is_wet():  # the bubble shows it: lightning strikes hard, and frost holds long, but flame will not take
		_boost(scores, "Spark", 1.8, k)
		_boost(scores, "Ice Prison", 1.5, k)
		for spell_name in ["Ignite", "Fire Breath", "Flaming Sphere"]:
			_boost(scores, spell_name, 0.35, k)
	if foe.is_oiled() or foe.is_burning():
		for spell_name in ["Ignite", "Fire Breath", "Firewall", "Flaming Sphere"]:
			_boost(scores, spell_name, 2.0 if foe.is_oiled() else 1.0, k)
	if not BrainProfile.off("combo"):
		_combos(scores, foe, gap, k)
	if not BrainProfile.off("laws"):
		_laws(scores, foe, gap, k)
	match brain.style:  # each wizard has a way of fighting, so no two matches go alike
		"trapper":
			for spell_name in ["Bramble", "Flytrap", "Firewall", "Stalagmite", "Mudslide", "Sinkhole", "Ice Prison", "Insect Plague"]:
				_boost(scores, spell_name, 1.6, k)
		"sniper":
			for spell_name in ["Ignite", "Frostbolt", "Eldritch Blast", "Spark", "Barbs", "Pebble"]:
				_boost(scores, spell_name, 1.4, k)
		"aggressive":
			for spell_name in ["Scythe", "Fire Breath", "Spore Puff", "Thunderclap", "Barbs", "Hemorrhage"]:
				_boost(scores, spell_name, 1.4, k)
	if prof.shown(foe, "Barrier") and not BrainProfile.off("shield"):  # a rival who has been seen to raise a Barrier is not hit by what is thrown, but by what comes from above or by the ground
		for spell_name in SHOTS:
			_boost(scores, spell_name, 0.4, k)
		for spell_name in ["Stonefall", "Spark", "Stalagmite", "Earthquake", "Sinkhole", "Hailstorm"]:
			_boost(scores, spell_name, 2.2, k)
	if prof.shown_school(foe, "Fire"):  # a rival who throws flame is answered with water, which puts it out
		for spell_name in ["Tide Surf", "Blizzard", "Hailstorm", "Frostbolt"]:
			_boost(scores, spell_name, 1.7, k)
	if prof.shown_school(foe, "Water"):  # and one who throws ice, with fire, which melts it
		for spell_name in ["Ignite", "Fire Breath", "Firewall"]:
			_boost(scores, spell_name, 1.3, k)
	if not brain.held(foe) and gap > 150.0:  # a bolt that slows, then the blow that needs the rival still
		for heavy in ["Stonefall", "Spark", "Stalagmite", "Sinkhole", "Flytrap"]:
			if brain.ready_to_cast(heavy):
				_boost(scores, "Frostbolt", 2.8, k)
				_boost(scores, "Mudslide", 1.6, k)
				_boost(scores, "Bramble", 1.4, k)
				break
	if foe.is_frozen() and not BrainProfile.off("shatter"):  # a rival in a block of ice cannot move, and a hard blow breaks the block and them
		for heavy in ["Stonefall", "Earthquake", "Scythe", "Supernova", "Spark"]:
			_boost(scores, heavy, 3.5, k)
	if not BrainProfile.off("window"):  # the dear spells wait for a rival who cannot answer them: frozen, dazed, down, rooted, typing a chant, or just spent on a spell of its own
		var window: bool = foe.is_frozen() or foe.daze_time > 0.0 or foe.fainted or foe.is_rooted() or prof.chanting(foe) or prof.cast_age(foe) < 1.0
		for spell_name in scores.keys():
			if SpellData.SPELLS.has(spell_name) and SpellData.SPELLS[spell_name].cost >= 50.0 and not SpellData.SPELLS[spell_name].pays_max():
				_boost(scores, spell_name, 1.8 if window else 0.75, k)
	if on_a_bridge(foe) and not BrainProfile.off("burn"):  # a rival crossing on ice or on leaves is dropped by fire: it melts the ice and burns the leaves
		for spell_name in ["Ignite", "Fire Breath", "Firewall", "Flaming Sphere"]:
			_boost(scores, spell_name, 4.0, k)
	if not BrainProfile.off("caution"):  # a wizard worn down to a small maximum keeps its distance, and one who is whole while the rival is hurt closes in for the blow
		var worn: bool = wizard.max_stamina < Wizard.MAX_STAMINA * 0.5
		var whole: bool = wizard.max_stamina > Wizard.MAX_STAMINA * 0.8 and prof.hurt(foe)
		if worn or whole:
			for spell_name in BrainProfile.CLOSE:
				_boost(scores, spell_name, 0.55 if worn else 1.4, k)
	if wizard.stamina < 75.0 and not prof.chanting(foe) and not foe.is_frozen() and not BrainProfile.off("reserve"):  # a person running low keeps something back to get away with: the dear spells wait
		for spell_name in scores.keys():
			if SpellData.SPELLS.has(spell_name) and not SpellData.SPELLS[spell_name].pays_max() and SpellData.SPELLS[spell_name].cost > wizard.stamina - 25.0:
				_boost(scores, spell_name, 0.5, k)
	if prof.recovering(foe) and not BrainProfile.off("recover"):  # a rival who has just spent a dear spell is slow to answer: a quick shot gets in
		for spell_name in SHOTS:
			_boost(scores, spell_name, 1.5, k)
	if _thicket_under(foe) and not BrainProfile.off("thicket"):  # a rival standing in a thicket of thorns: it is set alight
		for spell_name in ["Ignite", "Fire Breath", "Firewall", "Flaming Sphere"]:
			_boost(scores, spell_name, 2.5, k)
	if wizard.stamina < 50.0:  # worn out: the cheap stone, not the dear spell
		_boost(scores, "Pebble", 2.2, k)
	for spell_name in scores.keys():  # what has landed this match is cast more, what keeps missing less
		_boost(scores, spell_name, prof.form(spell_name, gap), k)
	if prof.chanting(foe):  # a rival typing a chant stands still and cannot answer: it is hit
		for spell_name in ["Stonefall", "Spark", "Ignite", "Frostbolt", "Fire Breath", "Scythe", "Barbs", "Eldritch Blast", "Hemorrhage"]:
			_boost(scores, spell_name, 1.8, k)
		_boost(scores, "Vacuum", 2.5, k)  # the breath is taken from one who cannot stop to answer
	elif prof.winded(foe):  # one that has just thrown its dear spells has little left: it presses
		for spell_name in scores.keys():
			_boost(scores, spell_name, 1.35, k)
	if foe.pen.active():  # a rival drawing a stroke can be broken by a blow that lands now: a quick bolt, not a slow spell
		for spell_name in ["Ignite", "Frostbolt", "Barbs", "Pebble", "Eldritch Blast"]:
			_boost(scores, spell_name, 1.6, k)
	if foe.lungs.submerged():  # a rival in the water is frozen in it, and a bolt of lightning runs through the whole pool
		_boost(scores, "Ice Prison", 2.5, k)
		if not BrainProfile.off("water"):
			_boost(scores, "Spark", 2.5, k)
	if prof.cast_age(foe) < 15.0:  # a rival who has been casting at it lately is shut up
		_boost(scores, "Silence", 1.5, k)
	if prof.hurt(foe):
		_boost(scores, "Hex", 1.5, k)
	if Hex.multiplier(wizard.get_tree(), foe) > 1.0:  # a curse is on them: the heavy blows are worth more now
		for spell_name in ["Stonefall", "Spark", "Scythe", "Fire Breath", "Supernova", "Earthquake"]:
			_boost(scores, spell_name, 1.4, k)
	var share := wizard.max_stamina / Wizard.MAX_STAMINA  # a spell paid in blood leaves the wizard weaker for the rest of the match
	for spell_name in scores.keys():
		if SpellData.SPELLS.has(spell_name) and SpellData.SPELLS[spell_name].pays_max():
			_boost(scores, spell_name, 0.25 if share < 0.45 else (0.6 if share < 0.7 else 1.0), k)


## A blow set up on purpose: a wizard who holds the follow-up (lightning, a flame, a heavy stone) and can afford both makes the setup first (a soaking, an oil slick,
## a hold), since the rival's state, once made, makes the next spell worth far more. A person who knows the game does this whether or not it wins any given fight.
func _combos(scores: Dictionary, foe: Wizard, gap: float, k: float) -> void:
	var afford := wizard.stamina
	if brain.ready_to_cast("Spark") and not sheltered() and not foe.is_wet() and afford > 70.0:
		_boost(scores, "Water Jet", 3.5, k)
		_boost(scores, "Tide Surf", 2.0, k)
	var fire := false
	for spell_name in ["Ignite", "Fire Breath", "Flaming Sphere", "Firewall"]:
		fire = fire or brain.ready_to_cast(spell_name)
	if fire and not foe.is_oiled() and not foe.is_wet() and afford > 60.0:
		_boost(scores, "Oil Slick", 3.0, k)
	var heavy: bool = brain.ready_to_cast("Stonefall") or brain.ready_to_cast("Earthquake") or brain.ready_to_cast("Scythe")
	if heavy and not foe.is_frozen() and not brain.held(foe) and afford > 90.0 and gap > 120.0:
		_boost(scores, "Ice Prison", 2.2, k)
		_boost(scores, "Mudslide", 1.8, k)


## What the world's laws say about the two bodies in the fight: the states each of them is in change what each spell is worth.
func _laws(scores: Dictionary, foe: Wizard, gap: float, k: float) -> void:
	if foe.is_wet():  # a soaked body freezes in half the time, and oil will not lie on it
		_boost(scores, "Blizzard", 2.5, k)
		_boost(scores, "Hailstorm", 1.4, k)
		_boost(scores, "Oil Slick", 0.2, k)
		_boost(scores, "Water Jet", 0.2, k)
	if foe.is_burning():  # water would put it out: it is left to burn, and what feeds a fire is added
		_boost(scores, "Water Jet", 0.1, k)
		_boost(scores, "Tide Surf", 0.2, k)
		_boost(scores, "Oil Slick", 2.0, k)
	if foe.is_slowed() or foe.silenced():  # one who cannot get away, or cannot cast, is closed on
		for spell_name in BrainProfile.CLOSE:
			_boost(scores, spell_name, 1.5, k)
	if wizard.is_oiled() and gap < 200.0:  # its own flame would light it too
		for spell_name in ["Fire Breath", "Firewall", "Flaming Sphere", "Supernova"]:
			_boost(scores, spell_name, 0.2, k)
	if wizard.is_burning():  # already alight: nothing that burns near it is cast
		for spell_name in ["Fire Breath", "Firewall", "Oil Slick"]:
			_boost(scores, spell_name, 0.3, k)


func _boost(scores: Dictionary, spell_name: String, factor: float, k: float) -> void:
	if scores.has(spell_name):
		scores[spell_name] *= lerpf(1.0, factor, minf(k, 1.0))


## True when the rival stands on ice laid over water or on lily pads: what a flame takes from under them.
## A thicket of thorns grown along the ground the rival stands on.
func _thicket_under(foe: Wizard) -> bool:
	var at := brain.sight.seen_center(foe)
	for node in wizard.get_tree().get_nodes_in_group("danger"):
		if node is Bramble and not node.line.is_empty() and GestureTemplates.bounds(node.line).grow(40.0).has_point(at):
			return true
	return false


func on_a_bridge(foe: Wizard) -> bool:
	for pond: Pond in wizard.get_tree().get_nodes_in_group("ponds"):
		if pond.carries(foe):
			return true
	for pads: LilyPads in wizard.get_tree().get_nodes_in_group("lily_pads"):
		if pads.carries(foe):
			return true
	return false


## True when the ground gives way past the rival on the side away from here: a drop of several body heights a step or two beyond it. A person sees the ledge a rival stands at.
func edge_beyond(foe: Wizard) -> bool:
	var feet: Vector2 = brain.sight.seen_feet(foe)
	var away := signf(feet.x - wizard.global_position.x)
	if away == 0.0:
		return false
	for dx in [70.0, 130.0, 190.0]:
		var ground := SpellTargets.ground_below(wizard.get_world_2d(), Vector2(feet.x + away * dx, feet.y - 40.0), 700.0)
		if ground.y - feet.y > 300.0:
			return true
	return false


## True when lava or burning ground lies on the side of the rival away from here, within a shove.
func lava_beyond(foe: Wizard) -> bool:
	var feet: Vector2 = brain.sight.seen_feet(foe)
	var away := signf(feet.x - wizard.global_position.x)
	if away == 0.0:
		return false
	for dx in [70.0, 130.0, 190.0]:
		if brain.danger.lethal_at(Vector2(feet.x + away * dx, feet.y - 6.0)):
			return true
	return false


## How near it lets a rival come: farther from one it has seen cast things for close range (a scythe, a breath of fire), who is only dangerous near.
func near_limit() -> float:
	var close := brain.profile.closeness(brain.opponent)
	var style_shift := -50.0 if brain.style == "aggressive" else (40.0 if brain.style == "sniper" else 0.0)
	var press := 0.0 if BrainProfile.off("press") else 60.0 * brain.aggression * BrainProfile.knob("aggr", 1.0) * (1.0 - brain.caution())  # a bold wizard stays close, while it is whole enough
	return WizardBrain.NEAR + style_shift - press + 90.0 * maxf(close, 0.0) * minf(brain.skill / 0.65, 1.0) + 80.0 * brain.caution()  # (and a wounded one keeps farther off)


## How far it lets a rival get before it closes in: a sniper keeps its distance, an aggressive wizard does not.
func far_limit() -> float:
	var press := 0.0 if BrainProfile.off("press") else 90.0 * brain.aggression * BrainProfile.knob("aggr", 1.0) * (1.0 - brain.caution())
	return WizardBrain.FAR + (-60.0 if brain.style == "aggressive" else (70.0 if brain.style == "sniper" else 0.0)) - press + 80.0 * brain.caution()


## Which way to a spot within a few steps that has a roof over it (-1, 1), or 0 when there is none, or the way is a pit.
func roof_side() -> float:
	for dx in [40.0, 90.0, 150.0, 220.0]:
		for side in [-1.0, 1.0]:
			var point: Vector2 = wizard.center() + Vector2(side * dx, 0.0)
			if covered_at(point - Vector2(0, 0)) and over_ground(side * dx).y - wizard.global_position.y < 150.0 and not brain.danger.in_danger(point):
				return side
	return 0.0


## The way to a roof, held for a moment once chosen: asked afresh every frame, two roofs the same distance off made it step left, then right, on the same
## spot (a person picks a way and goes).
func roof_walk(delta: float) -> float:
	roof_timer -= delta
	if roof_timer > 0.0 and roof_dir != 0.0:
		return roof_dir
	roof_dir = roof_side()
	roof_timer = 1.2 if roof_dir != 0.0 else 0.0
	return roof_dir


## Away from a crowd of wizards, a few steps at a time, unless a pit or a flame is that way. 0 when it cannot.
func keep_clear(crowd_x: float) -> float:
	var dir := -signf(crowd_x - wizard.global_position.x)
	if dir == 0.0:
		dir = 1.0
	var x: float = wizard.global_position.x
	if (dir < 0.0 and x < ArenaGen.left_edge() + 80.0) or (dir > 0.0 and x > ArenaGen.right_edge() - 80.0):
		return 0.0
	if over_ground(dir * 50.0).y - wizard.global_position.y > 150.0 or brain.danger.in_danger(wizard.global_position + Vector2(dir * 34.0, -10.0)):
		return 0.0
	return dir


func footwork(delta: float, to_player: Vector2, sees: bool) -> float:
	if wizard.pen.active():
		return 0.0
	var speed := WizardBrain.WALK_SPEED
	if escape_time > 0.0:
		return escape_dir * speed * 1.3
	var gap := absf(to_player.x)
	var toward := signf(to_player.x)
	var dir := 0.0
	if brain.hiding():
		dir = -toward  # slipping away unseen
	elif not sees:
		dir = toward  # get a clear line
	elif brain.go.thinking() and to_player.y < -WizardBrain.CHASE_ABOVE and gap < near_limit():
		dir = 0.0  # (a rival high over it is not backed away from while it thinks of a way up to them)
	elif gap < near_limit():
		dir = -toward
	elif gap > far_limit():
		dir = toward
	elif (wizard.stamina < brain.reserve() * 1.3 or brain.recharging) and not BrainProfile.off("still"):
		dir = 0.0  # it stands to get its strength back: stamina returns only to one who is still
		if not BrainProfile.off("rest") and gap > WizardBrain.TOO_CLOSE and not covered_at(wizard.center() - Vector2(0, 50)):
			dir = roof_walk(delta)  # (it rests under a roof if one is a few steps off: nothing falls on a wizard getting their breath back)
	else:
		strafe_timer -= delta
		if strafe_timer <= 0.0:
			strafe_timer = brain.rng.randf_range(1.3, 3.2)  # (a person holds a direction, or stands, for a while: they do not change their mind every second)
			strafe = [-1.0, -1.0, 0.0, 0.0, 0.0, 1.0, 1.0][brain.rng.randi() % 7]  # (a recorded person stood still 47% of a fight and went each way about a quarter)
		dir = strafe
	# A rival who has dropped lightning or stones on it: it stands under a roof, if there is one a few steps off.
	if not BrainProfile.off("roof") and sees and gap > WizardBrain.TOO_CLOSE and brain.profile.shown_any(brain.opponent, ["Spark", "Stonefall", "Hailstorm"]) and not covered_at(wizard.center() - Vector2(0, 50)):
		var roof := roof_walk(delta)
		if roof != 0.0:
			dir = roof
	# Two wishes at once (to keep its range, and to get under a roof) once made it step left, right, left, on the same spot: a person who turns round
	# keeps to the new way for a moment.
	if dir != 0.0 and step_last != 0.0 and dir == -step_last and brain.clock - step_since < REVERSE_HOLD:
		dir = step_last
	if dir != step_last:
		step_last = dir
		step_since = brain.clock
	# Never back into the edge of the map; it would rather stand its ground there.
	var x: float = wizard.global_position.x
	if (dir < 0.0 and x < ArenaGen.left_edge() + 60.0) or (dir > 0.0 and x > ArenaGen.right_edge() - 60.0):
		dir = 0.0
	# A wall too tall to jump, or a drop, lies between it and the rival: it thinks of a way to them by its spells, and neither hops at the one nor stands at the other.
	if not BrainProfile.off("movement") and wizard.is_on_floor() and cut_off(toward, to_player):
		if chase(to_player, false) or brain.go.thinking():
			return 0.0
	# Never back or sidestep off a ledge into a pit.
	if dir != 0.0 and over_ground(dir * 50.0).y - wizard.global_position.y > 150.0 and wizard.is_on_floor():
		dir = 0.0
	# Never walk into something burning.
	if dir != 0.0 and brain.danger.in_danger(wizard.global_position + Vector2(dir * 34.0, -10.0)):
		dir = 0.0
	# Stopped by a wall too tall to jump, with the rival out of sight behind it: it does not go on hopping at it; it raises itself over with a spell, if it holds one.
	if dir != 0.0 and not sees and wizard.is_on_wall() and wizard.is_on_floor():
		var top := wall_top(int(signf(dir)))
		if top != INF and wizard.global_position.y - top >= WizardBrain.CHASE_ABOVE + 50.0:
			if chase(to_player, sees):
				return 0.0
			dir = 0.0
	if wizard.is_on_floor() and brain.jump_cooldown <= 0.0:
		var blocked: bool = dir != 0.0 and wizard.is_on_wall()
		# Up onto a ledge you are standing on, whether or not it can see you, or when it is blocked.
		var above: bool = to_player.y < -50.0 and absf(to_player.x) < 260.0 and not brain.go.thinking()  # (with a way up to cast, it does not hop at the ledge)
		# Now and then, while it moves, it hops: a person does, but not every second.
		hop_timer -= delta
		var hop: bool = dir != 0.0 and hop_timer <= 0.0
		if hop:
			hop_timer = brain.rng.randf_range(2.0, 5.0)  # (a recorded person hops about every three seconds in a fight)
		if blocked or above or hop:
			wizard.request_jump()
			brain.jump_cooldown = 0.9
	return dir * speed


func act(reaction: String) -> void:
	var foe: Wizard = brain.opponent
	if (not is_instance_valid(foe)) and reaction in ["push", "breath", "spores", "geyser", "surf", "rocket", "blink_side", "blink_away"]:
		return  # (a reaction planned against a rival who is gone from its mind by the time it comes)
	match reaction:
		"jump":
			if wizard.is_on_floor():
				wizard.request_jump(0.8)
			defend_cooldown = 0.6
		"reflect":
			# A Gust blown toward where the shot came from: it turns the shot round and sends it back.
			var start: Vector2 = wizard.center() - threat_dir * 20.0
			brain.hand.begin_cast("Gust", BrainStrokes.line(start, start - threat_dir * 90.0), WizardBrain.QUICK_DRAW)
			defend_cooldown = 1.4
		"cover":
			var watchers := brain.watchers()
			if not watchers.is_empty():
				brain.gates.cover(watchers[0])
			defend_cooldown = 4.0
		"shield":
			brain.hand.begin_cast("Barrier", BrainStrokes.offset(GestureTemplates.preview_points("circle"), wizard.center(), 0.8), WizardBrain.QUICK_DRAW)
			defend_cooldown = 2.5
		"blink_side", "blink_away":
			blink_away(foe)
			defend_cooldown = 1.6
		"escape":
			if escape_commit <= 0.0 or escape_dir == 0.0:
				escape_dir = safe_side()  # (once it has chosen a way out, it keeps to it for a while rather than turning back at every lick of flame)
				escape_commit = 1.8
			escape_time = 0.6
			if brain.knows("Shadow Step") and wizard.stamina >= 12.0 and brain.rng.randf() < brain.skill * 0.6:
				var from: Vector2 = wizard.center()
				brain.hand.begin_cast("Shadow Step", BrainStrokes.line(from, from + Vector2(escape_dir * 240.0, -12.0)), WizardBrain.QUICK_DRAW)  # (to the safe side, not away from the rival)
			defend_cooldown = 0.6
		"push":
			var away: Vector2 = (brain.sight.seen_center(foe) - wizard.center()).normalized()
			brain.hand.begin_cast("Push", brain.hand.push_stroke(brain.sight.seen_center(foe), away), WizardBrain.QUICK_DRAW)
			defend_cooldown = 1.5
		"breath":
			brain.hand.begin_cast("Fire Breath", brain.hand.breath_stroke(brain.sight.seen_center(foe)), WizardBrain.QUICK_DRAW + 0.1)
			defend_cooldown = 1.8
		"spores":
			brain.hand.begin_cast("Spore Puff", brain.hand.breath_stroke(brain.sight.seen_center(foe)), WizardBrain.QUICK_DRAW + 0.1)
			defend_cooldown = 1.8
		"geyser":  # the ground bubbles under its feet and throws it off
			brain.hand.begin_cast("Geyser", BrainStrokes.offset(GestureTemplates.preview_points("geyser"), brain.sight.seen_feet(foe) + Vector2(0.0, -24.0), 0.6), WizardBrain.QUICK_DRAW)
			defend_cooldown = 1.8
		"rocket":
			brain.hand.begin_cast("Rocket Jump", BrainStrokes.offset(GestureTemplates.preview_points("rocket"), wizard.center() + Vector2(0.0, 10.0), 0.6), WizardBrain.QUICK_DRAW)
			defend_cooldown = 2.5
		"surf":
			brain.hand.begin_cast("Tide Surf", brain.hand.surf_stroke(signf(brain.sight.seen_feet(foe).x - wizard.global_position.x)), WizardBrain.QUICK_DRAW)
			defend_cooldown = 1.8


## What it does about a spell it has read from a rival's trail before the spell goes off, or "" when it is no threat to where it stands. A spell that lands on the place
## drawn is stepped out of.
func answer_stroke(drawn: Dictionary) -> String:
	var spell_name: String = drawn["spell"]
	var rect: Rect2 = drawn["rect"]
	var me := wizard.center()
	if spell_name in PLACED:
		if me.x < rect.position.x - 70.0 or me.x > rect.end.x + 70.0:
			return ""  # (it falls, rises or burns where it was drawn, whatever the height: only how far across it lies matters)
		escape_dir = signf(me.x - rect.get_center().x)
		if escape_dir == 0.0:
			escape_dir = 1.0
		escape_commit = 1.2
		return "escape"
	return ""


func choose_defence(eta: float, speed := 0.0) -> String:
	var options := {"jump": 1.0 + (1.0 if speed > 0.0 and speed < 450.0 else 0.0)}  # a slow shot can be jumped; a quick one wants a shield or a turn
	if brain.knows("Gust") and wizard.stamina >= 15.0 and eta > WizardBrain.QUICK_DRAW + 0.05:
		options["reflect"] = 0.6 + 1.6 * brain.skill  # a skilled wizard sends your spells back at you
	if brain.knows("Barrier") and wizard.stamina >= 35.0 and eta > WizardBrain.QUICK_DRAW + 0.05:
		options["shield"] = 0.5 + (0.7 if speed >= 450.0 else 0.0)
	if brain.knows("Shadow Step") and wizard.stamina >= 10.0:
		options["blink_side"] = 0.7
	if not wizard.is_on_floor():
		options.erase("jump")
	return pick(options) if not options.is_empty() else ""


func choose_repel() -> String:
	var options := {}
	if brain.ready_to_cast("Geyser") and brain.opponent.stands():
		options["geyser"] = 1.0
	if brain.ready_to_cast("Tide Surf"):
		options["surf"] = 0.9
	if brain.ready_to_cast("Spore Puff") and brain.danger.clear_line(wizard.center(), brain.sight.seen_center(brain.opponent)):
		options["spores"] = 1.1
	if brain.ready_to_cast("Rocket Jump") and not ceiling_over(wizard.center()) and not BrainProfile.off("rocket"):
		options["rocket"] = 1.2  # a flame from the feet lifts it clear of whoever is on it
	if brain.knows("Push") and wizard.stamina >= 10.0:
		options["push"] = 1.5
	if brain.knows("Shadow Step") and wizard.stamina >= 10.0:
		options["blink_away"] = 1.0
	if brain.knows("Fire Breath") and wizard.stamina >= 16.0 and brain.danger.clear_line(wizard.center(), brain.sight.seen_center(brain.opponent)):
		options["breath"] = 1.3
	return pick(options) if not options.is_empty() else "escape"


## Steps away from the player along the ground, or past them if its back is to a wall.
func blink_away(foe: Wizard) -> void:
	var away := -signf(brain.sight.seen_feet(foe).x - wizard.global_position.x)
	if away == 0.0:
		away = 1.0
	var room := (ArenaGen.right_edge() - wizard.global_position.x) if away > 0.0 else (wizard.global_position.x - ArenaGen.left_edge())
	if room < 120.0:
		away = -away  # cornered: go past the player instead
	var start: Vector2 = wizard.center()
	brain.hand.begin_cast("Shadow Step", BrainStrokes.line(start, start + Vector2(away * 240.0, -12.0)), WizardBrain.QUICK_DRAW)


## Which way is away from danger: the way to the nearest ground that is not burning or dangerous. It looks as far as a few hundred pixels,
## because a flow of lava down a slope is wider than a step.
func safe_side() -> float:
	var volcano := brain.danger.volcano_near(wizard.global_position, 900.0)  # lava from a volcano pours down its flanks: running up toward it is running into more of it
	if volcano != Vector2.INF and absf(wizard.global_position.x - volcano.x) > 40.0:
		return signf(wizard.global_position.x - volcano.x)
	var reach := [INF, INF]
	for k in 2:
		var dir := -1.0 if k == 0 else 1.0
		for step in range(30, 811, 30):
			var spot := over_ground(dir * step)
			if not brain.danger.in_danger(spot) and not brain.danger.in_danger(spot + Vector2(0.0, 12.0)) and not brain.danger.in_shoal(spot):
				reach[k] = float(step)
				break
	if reach[0] == reach[1]:
		if escape_dir != 0.0:
			return escape_dir
		return -signf(brain.sight.seen_feet(brain.opponent).x - wizard.global_position.x) if brain.opponent != null else 1.0
	var best := -1.0 if reach[0] < reach[1] else 1.0
	if escape_dir != 0.0 and reach[0 if escape_dir < 0.0 else 1] <= reach[0 if best < 0.0 else 1] * 1.6 + 60.0:
		return escape_dir  # the way it was already running is nearly as good: it does not turn back and forth in the flow
	return best


## The point just over the ground at a distance sideways: on a slope, the ground there is higher or lower than where it stands.
func over_ground(dx: float) -> Vector2:
	var from := Vector2(wizard.global_position.x + dx, wizard.global_position.y - 140.0)
	var ground := SpellTargets.ground_below(wizard.get_world_2d(), from, 420.0)
	return Vector2(from.x, ground.y - 10.0)


## True when something solid (a platform or the ground) is above you, so nothing from the sky can reach you.
func sheltered() -> bool:
	return covered_at(brain.sight.seen_center(brain.opponent))


## True when something solid stands over a point, so lightning and falling stones from the sky stop short of it.
func covered_at(middle: Vector2) -> bool:
	var top: Vector2 = middle + Vector2(0, -50)
	# Cast from the sky down, the way lightning comes: a one-way platform only stops things from above.
	var query := PhysicsRayQueryParameters2D.create(top + Vector2(0, -240), top)
	query.collision_mask = 1 | 16
	return not wizard.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## How far it would fall from here before it met ground or a platform (a long way, when there is nothing under it).
func drop_below() -> float:
	var from := wizard.global_position
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 2000.0), 1 | 16)
	query.exclude = [wizard.get_rid()]
	var hit := wizard.get_world_2d().direct_space_state.intersect_ray(query)
	return 2000.0 if hit.is_empty() else from.distance_to(hit["position"])


## A long fall ahead: a Featherfall is drawn the moment it begins, while the view still keeps up with the stroke. Once the wizard is falling
## fast the screen drags the stroke out of shape, as it would a person's, and it is too late. Walking on as it drops would drag the stroke
## sideways too: it lets go of the keys, as a person does to draw on the way down, and draws as soon as the view keeps up.
func catch_fall() -> void:
	if wizard.is_on_floor() or wizard.velocity.y <= 0.0 or wizard.feather_time > 0.0 or wizard.pen.active() or brain.chant.is_typing() or not brain.ready_to_cast("Featherfall"):
		return
	if drop_below() <= WizardBrain.LONG_FALL:
		return
	if not brain.hand.drag_ok("Featherfall", WizardBrain.QUICK_DRAW):
		brain.hand.stand_still()
		return
	brain.hand.begin_cast("Featherfall", brain.hand.tend_stroke("Featherfall", Vector2.ZERO), WizardBrain.QUICK_DRAW)


## A rival standing over its head, on a ledge, or on the far side of a wall too tall to jump (it has run at it and is stopped, and cannot see them): it raises
## itself up to them, or over, with the first spell it holds that does it. True when it has begun.
func chase(to_player: Vector2, sees := true) -> bool:
	if BrainProfile.off("movement"):
		return false
	if not wizard.is_on_floor() or brain.rest.has("chase") or brain.go.committed() or brain.go.active() or wizard.nav == null:
		return false
	var rise := wizard.global_position.y - brain.sight.seen_feet(brain.opponent).y
	if rise < WizardBrain.CHASE_ABOVE and not cut_off(signf(to_player.x), to_player):
		return false
	var there := brain.go.stand_near(brain.sight.seen_feet(brain.opponent), 2)
	if there == WorldNav.NONE:
		return false
	if _chase_to == WorldNav.NONE or Vector2(there - _chase_to).length() > CHASE_STRAYS:  # (it does not begin thinking again for every step they take)
		_chase_to = there
	match brain.go.ask(_chase_to):
		"found":
			brain.rest["chase"] = WizardBrain.CHASE_REST
			if brain.go.by_spells():
				brain.go.set_out()
				brain.go.chasing = true
				return true
		"none":
			brain.rest["chase"] = WizardBrain.CHASE_REST
	return false


## The ground between it and the rival cannot be walked or jumped: a wall too tall, or a drop too deep and wide, close in front of it.
func cut_off(toward: float, to_player: Vector2) -> bool:
	if toward == 0.0 or absf(to_player.x) < 24.0:
		return to_player.y < -WizardBrain.CHASE_ABOVE
	for off: float in [40.0, 80.0]:
		if off > absf(to_player.x):
			break
		var ground := over_ground(toward * off).y - wizard.global_position.y
		if ground > CUT_DROP and over_ground(toward * minf(absf(to_player.x), CUT_WIDE)).y - wizard.global_position.y > CUT_DROP:
			return true
	var top := wall_top(int(toward))
	return top != INF and wizard.global_position.y - top > WizardBrain.CHASE_ABOVE and absf(to_player.x) > 60.0 and (to_player.y < -WizardBrain.CHASE_ABOVE * 0.5 or wizard.is_on_wall())


## It is on its way to a rival by its spells, and they are no longer anywhere near where it is going.
func chase_is_over() -> bool:
	return brain.go.committed() == false and not brain.go.braving and (brain.opponent == null or brain.sight.seen_feet(brain.opponent).distance_to(MoveMap.feet(brain.go.goal)) > CHASE_LOST)


## The height (y) of the top of the wall right in front of it, looking down from well above it, or INF when it is not a wall it can see the top of.
func wall_top(dir: int) -> float:
	var x := wizard.global_position.x + dir * 40.0
	var query := PhysicsRayQueryParameters2D.create(Vector2(x, wizard.global_position.y - 420.0), Vector2(x, wizard.global_position.y - 10.0), 1)
	var hit := wizard.get_world_2d().direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else hit["position"].y


## Picks a key at random, weighted by its value. Returns "" when every weight is zero.
func pick(weights: Dictionary) -> String:
	var total := 0.0
	for key in weights:
		total += maxf(weights[key], 0.0)
	if total <= 0.0:
		return ""
	var roll := brain.rng.randf() * total
	for key in weights:
		roll -= maxf(weights[key], 0.0)
		if roll <= 0.0 and weights[key] > 0.0:
			return key
	return ""


## How many of the wizard's own walkers stand within reach of the player: an earthquake would shake them too.
func own_walkers_near(reach: float) -> int:
	var count := 0
	var target: Wizard = brain.opponent
	for other in wizard.get_tree().get_nodes_in_group("mobs"):
		if other.is_dead():
			continue
		if other.center().distance_to(target.center()) < reach:
			count += 1
	return count



## A werewolf's or a golem's turn: straight at the rival, and a blow once they are in reach.
func wolf(to_player: Vector2, sees: bool) -> void:
	var stone := wizard.golem.on
	var reach := GolemForm.SLAM_REACH if stone else WildShape.CLAW_REACH
	var near := absf(to_player.x) < reach * 0.8
	wizard.walk(0.0 if near else signf(to_player.x) * Wizard.SPEED * (GolemForm.SPEED if stone else WildShape.SPEED))
	wizard.facing = signf(to_player.x) if to_player.x != 0.0 else wizard.facing
	if sees and absf(to_player.x) < reach and absf(to_player.y) < 60.0:
		if stone:
			wizard.golem.slam()
		else:
			wizard.wolf.claw()


## Whether there is a ceiling over a point that an icicle could hang from.
func ceiling_over(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(point, point + Vector2(0.0, -ShapeSpells.ICICLE_REACH))
	query.collision_mask = 1
	var hit := wizard.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["normal"].y > 0.3
