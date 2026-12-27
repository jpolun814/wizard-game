class_name WasBrainCombat
extends RefCounted

## How an AI wizard fights: when and what it attacks with, the footwork around a rival, how it answers a shot (a dodge, a Barrier, a blink), where it stands and when it goes for a way up to a rival.

# How far ahead it thinks a golem's fist and a bear's claws reach: the figures of the boxes those
# blows once were. The game now strikes with the drawn shape (#366), which meets a rival only up to
# about 76 (fist) and 77 (claws) off. These are kept so that it closes in and swings as it did: where
# it stops is near enough to hit, but a swing begun farther off than that now misses.
const SLAM_REACH := 90.0
const CLAW_REACH := 80.0
const REVERSE_HOLD := 0.6  # seconds before it turns the other way after it has turned
var defend_cooldown := 0.0
const CHASE_STRAYS := 3.0   # tiles a rival may stray from where it thought of going before it thinks again
const PAST_FOR := 1.4  # seconds it keeps running once it has turned to get past the rival who has it cornered
const SHUT_WITHIN := 40.0  # pixels: a face this close behind it, too tall to jump, shuts the way back
const SHUT_HIGHS := [20.0, 90.0]  # heights over the soles that must both be shut: lower than the higher one, a jump clears it
const CUT_DROP := 150.0
const CUT_WIDE := 330.0
const CHASE_LOST := 260.0   # pixels they may be from there before it gives the chase up
var _chase_to := WorldNav.NONE
var _flee_to := WorldNav.NONE
const FLEE_FAR := 450.0  # pixels away from the rival it looks for somewhere to be when cornered
const FLEE_LOOK := 10    # tiles round that place it takes any standing room
var escape_commit := 0.0     # seconds it keeps the way it chose out of danger
var escape_dir := 0.0
var escape_time := 0.0
var strafe := 0.0
var strafe_timer := 0.0
var threat_dir := Vector2.ZERO
var recent: Array[String] = []  # its last two attacks, which it avoids repeating
var roof_dir := 0.0   # the way it chose to a roof, which it keeps for a moment (see roof_walk)
var roof_timer := 0.0
var step_last := 0.0   # the way it last walked, and when it took it (see footwork): a person does not turn on the spot every frame
var step_since := -10.0
var hop_timer := 1.5  # counting down to its next hop while it walks
var past_time := 0.0  # cornered: seconds more it runs the way past its rival, and which way that is
var past_dir := 0.0
var _flee_thinking := false  # whether the way out flee() was last asked for is still being worked out

var brain: WasWizardBrain
var wizard: Wizard
var value: WasAttackValue


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body
	value = WasAttackValue.new(owner, body)


## The weights the last choice of an attack was made from, spell by spell (what the drills read: the share a spell had of them is the exact chance it was cast with).
var last_scores := {}


## Picks an attack for the situation and starts drawing it. Returns false if nothing is worth casting now.
func attack(to_player: Vector2, sees: bool) -> bool:
	var foe: Wizard = brain.opponent
	if absf(to_player.x) > WasBrainProfile.knob("range", WasWizardBrain.ATTACK_RANGE):
		brain.recharging = _short_for_an_opening(foe, to_player, sees)
		return false  # too far off to aim at you: it waits for you to come within reach
	var gap := absf(to_player.x)
	# Each attack is weighed by what it does, against this rival, here (WasAttackValue).
	var ready := SpellData.that_strike().filter(brain.ready_to_cast)
	var scores := value.weigh(SpellData.that_strike(), ready, foe, to_player, sees)
	if WasBrainProfile.off("spamonly"):  # (a test opponent, never a way the game plays: a wizard that throws only the cheap shots, to see how the AI fares against one; tools/ai_ab.py spamonly N)
		for spell_name in scores.keys():
			scores[spell_name] = maxf(scores[spell_name], 1.0) if spell_name in ["Barbs", "Frostbolt", "Ignite", "Pebble"] and sees else 0.0
	var held_back := false  # something is worth casting, and the stamina for it is wanted more, or is not there
	for spell_name: String in scores.keys():
		var spell: Spell = SpellData.spells[spell_name]
		if scores[spell_name] > 0.0 and brain.knows(spell_name) and not spell.pays_max() and (spell.cost > wizard.stamina or value.last_worth[spell_name] <= brain.price.of(spell)):
			scores[spell_name] = 0.0
			held_back = true
	for spell_name in scores.keys():
		if scores[spell_name] <= 0.0 or not brain.ready_to_cast(spell_name) or not brain.hand.can_draw(spell_name):
			scores[spell_name] = 0.0
		elif spell_name in recent:
			scores[spell_name] *= WasBrainProfile.knob("repeat", 0.25)  # it does not keep repeating itself
	# A rival with a drop or lava close behind them: it may send them over with the cheapest thing that surely will, instead of what it chose.
	var shove := value.sure_shove(ready, value.last_look) if gap < 300.0 else ""
	var shove_odds := minf(brain.skill * 1.3, 1.0) if shove != "" else 0.0
	last_scores = _odds(scores, shove, shove_odds)
	var choice := pick(scores)
	brain.recharging = choice == "" and held_back
	MatchRecorder.decision(wizard, choice, scores, gap, sees)
	if shove != "" and brain.rng.randf() < shove_odds:
		choice = shove
	if choice == "":
		return false
	brain.profile.note_try(choice, gap)
	recent.push_front(choice)
	if recent.size() > 2:
		recent.pop_back()
	brain.hand.begin_cast(choice, brain.hand.attack_stroke(choice), WasBrainStrokes.skilled_stroke(choice, WasWizardBrain.ATTACK_DRAW * 0.6, brain.skill, brain.slow), true)  # (as long as a person takes over it: a fireball is a flick)
	return true


## Out of reach: whether even a rival caught open would find it with nothing it could pay for that is worth what it takes, so that going at them gets it nothing yet.
func _short_for_an_opening(foe: Wizard, to_player: Vector2, sees: bool) -> bool:
	value.weigh(SpellData.that_strike(), SpellData.that_strike().filter(brain.ready_to_cast), foe, to_player, sees)
	var wanted := false
	for spell_name: String in value.opened_worth:
		var spell: Spell = SpellData.spells[spell_name]
		var worth: float = value.opened_worth[spell_name]
		if worth <= 0.0:
			continue
		if spell.cost <= wizard.stamina and worth > brain.price.of(spell):
			return false
		wanted = true
	return wanted


## The chance each spell has of being the one cast: its share of the weights, less what a sure shove takes (`shove_odds`). What the drills read.
func _odds(scores: Dictionary, shove: String, shove_odds: float) -> Dictionary:
	var total := 0.0
	for spell_name: String in scores:
		total += maxf(scores[spell_name], 0.0)
	var odds := {}
	for spell_name: String in scores:
		odds[spell_name] = maxf(scores[spell_name], 0.0) / total * (1.0 - shove_odds) if total > 0.0 else 0.0
	if shove_odds > 0.0:
		odds[shove] = odds.get(shove, 0.0) + shove_odds
	return odds


## Whether something harmful it cast itself is about the rival now (it sees its own spells as anyone would).
func own_harm_on(foe: Wizard) -> bool:
	var at := brain.sight.seen_center(foe)
	for node in wizard.get_tree().get_nodes_in_group("danger"):
		if node is Node2D and is_instance_valid(node) and node.get("caster") == wizard and not node.is_in_group("shots") and (node as Node2D).global_position.distance_to(at) < 220.0:
			return true
	return false


## True when the rival stands on ice laid over water or on lily pads: what a flame takes from under them.
## A thicket of thorns grown along the ground the rival stands on.
func thicket_under(foe: Wizard) -> bool:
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


## How far past the rival, on the side away from here, lava or burning ground lies (INF when none is within a shove).
func lava_beyond(foe: Wizard) -> float:
	var feet: Vector2 = brain.sight.seen_feet(foe)
	var away := signf(feet.x - wizard.global_position.x)
	if away == 0.0:
		return INF
	for dx in [70.0, 130.0, 190.0]:
		if brain.danger.lethal_at(Vector2(feet.x + away * dx, feet.y - 6.0)):
			return dx
	return INF


## How near it lets a rival come: farther from one it has seen cast things for close range (a scythe, a breath of fire), who is only dangerous near.
func near_limit() -> float:
	var close := brain.profile.closeness(brain.opponent)
	var style_shift := -50.0 if brain.style == "aggressive" else (40.0 if brain.style == "sniper" else 0.0)
	var press := 0.0 if WasBrainProfile.off("press") else 60.0 * brain.aggression * WasBrainProfile.knob("aggr", 1.0) * (1.0 - brain.caution())  # a bold wizard stays close, while it is whole enough
	return WasWizardBrain.NEAR + style_shift - press + 90.0 * maxf(close, 0.0) * minf(brain.skill / 0.65, 1.0) + 80.0 * brain.caution()  # (and a wounded one keeps farther off)


## How far it lets a rival get before it closes in: a sniper keeps its distance, an aggressive wizard does not.
func far_limit() -> float:
	var press := 0.0 if WasBrainProfile.off("press") else 90.0 * brain.aggression * WasBrainProfile.knob("aggr", 1.0) * (1.0 - brain.caution())
	return WasWizardBrain.FAR + (-60.0 if brain.style == "aggressive" else (70.0 if brain.style == "sniper" else 0.0)) - press + 80.0 * brain.caution()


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


## Away from a crowd of wizards, a few steps at a time, unless harm is that way. 0 when it cannot.
func keep_clear(crowd_x: float) -> float:
	var dir := -signf(crowd_x - wizard.global_position.x)
	if dir == 0.0:
		dir = 1.0
	var x: float = wizard.global_position.x
	if (dir < 0.0 and x < ArenaGen.of(wizard).left_edge() + 80.0) or (dir > 0.0 and x > ArenaGen.of(wizard).right_edge() - 80.0):
		return 0.0
	if bad_drop(dir * 50.0) or brain.danger.in_danger(wizard.global_position + Vector2(dir * 34.0, -10.0)):
		return 0.0
	return dir


func footwork(delta: float, to_player: Vector2, sees: bool) -> float:
	if wizard.pen.active():
		return 0.0
	var speed := WasWizardBrain.WALK_SPEED
	if escape_time > 0.0:
		return escape_dir * speed * 1.3
	var gap := absf(to_player.x)
	var toward := signf(to_player.x)
	var dir := 0.0
	if brain.hiding():
		dir = -toward  # slipping away unseen
	elif not sees:
		dir = toward  # get a clear line
	elif brain.go.thinking() and to_player.y < -WasWizardBrain.CHASE_ABOVE and gap < near_limit():
		dir = 0.0  # (a rival high over it is not backed away from while it thinks of a way up to them)
	elif gap < near_limit():
		dir = -toward
	elif gap > far_limit() and not brain.recharging:
		dir = toward
	elif brain.recharging and not WasBrainProfile.off("still"):
		dir = 0.0  # it stands to get its strength back: stamina returns only to one who is still
		if not WasBrainProfile.off("rest") and gap > WasWizardBrain.TOO_CLOSE and not covered_at(wizard.center() - Vector2(0, 50)):
			dir = roof_walk(delta)  # (it rests under a roof if one is a few steps off: nothing falls on a wizard getting their breath back)
	else:
		strafe_timer -= delta
		if strafe_timer <= 0.0:
			strafe_timer = brain.rng.randf_range(1.3, 3.2)  # (a person holds a direction, or stands, for a while: they do not change their mind every second)
			strafe = [-1.0, -1.0, 0.0, 0.0, 0.0, 1.0, 1.0][brain.rng.randi() % 7]  # (a recorded person stood still 47% of a fight and went each way about a quarter)
		dir = strafe
	# A rival who has dropped lightning or stones on it: it stands under a roof, if there is one a few steps off.
	if not WasBrainProfile.off("roof") and sees and gap > WasWizardBrain.TOO_CLOSE and brain.profile.shown_any(brain.opponent, ["Spark", "Stonefall", "Hailstorm"]) and not covered_at(wizard.center() - Vector2(0, 50)):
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
	var backing := dir != 0.0 and dir == -toward
	# Never back into the edge of the map; it would rather stand its ground there.
	var x: float = wizard.global_position.x
	if (dir < 0.0 and x < ArenaGen.of(wizard).left_edge() + 60.0) or (dir > 0.0 and x > ArenaGen.of(wizard).right_edge() - 60.0):
		dir = 0.0
	# A wall too tall to jump, or a drop, lies between it and the rival: it thinks of a way to them by its spells, and neither hops at the one nor stands at the other.
	if not WasBrainProfile.off("movement") and wizard.is_on_floor() and cut_off(toward, to_player):
		if chase(to_player, false) or brain.go.thinking():
			return 0.0
	# A drop is nothing to a wizard (no fall hurts), unless what lies at the bottom does, or there is no way back up from there.
	if dir != 0.0 and wizard.is_on_floor() and bad_drop(dir * 50.0):
		dir = 0.0
	# Never walk into something burning.
	if dir != 0.0 and brain.danger.in_danger(wizard.global_position + Vector2(dir * 34.0, -10.0)):
		dir = 0.0
	# Backing off, too hurt to want to be there, and up against a drop or a wall: it thinks of a way out by its spells.
	var wants_out := brain.caution() >= 1.0 or brain.strength < WasWizardBrain.TIMID_BELOW
	if backing and wizard.is_on_floor() and (dir == 0.0 or _too_tall(-toward)) and wants_out:
		if flee(-toward):
			return 0.0
		if _flee_thinking:
			return 0.0  # it stands to work out a way out by its spells before it gives that up
	# Cornered, and it does not want to be here: the way out is past the rival, not into the wall.
	if backing and wants_out and wizard.is_on_floor() and shut_behind(-toward):
		past_time = PAST_FOR
		past_dir = toward
	if past_time > 0.0:
		past_time -= delta
		dir = past_dir if not shut_behind(past_dir) else 0.0
		if dir != 0.0 and brain.danger.in_danger(wizard.global_position + Vector2(dir * 34.0, -10.0)):
			dir = 0.0
		step_last = dir
	# Stopped by a wall too tall to jump, with the rival out of sight behind it: it does not go on hopping at it; it raises itself over with a spell, if it holds one.
	if dir != 0.0 and not sees and wizard.is_on_wall() and wizard.is_on_floor():
		var top := wall_top(int(signf(dir)))
		if top != INF and wizard.global_position.y - top >= WasWizardBrain.CHASE_ABOVE + 50.0:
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
			wizard.pad.jump()
			brain.jump_cooldown = 0.9
	return dir * speed


func act(reaction: String) -> void:
	var foe: Wizard = brain.opponent
	var kind := reaction.get_slice(":", 0)
	var spell_name := reaction.get_slice(":", 1) if ":" in reaction else ""
	if (not is_instance_valid(foe)) and kind in ["repel", "blink_side", "blink_away"]:
		return  # (a reaction planned against a rival who is gone from its mind by the time it comes)
	match kind:
		"jump":
			if wizard.is_on_floor():
				wizard.pad.jump(0.8)
			defend_cooldown = 0.6
		"turn":  # blown toward where the shot came from: it turns the shot round and sends it back
			var start: Vector2 = wizard.center() - threat_dir * 20.0
			brain.hand.begin_cast(spell_name, WasBrainStrokes.line(start, start - threat_dir * 90.0), WasWizardBrain.QUICK_DRAW)
			defend_cooldown = 1.4
		"cover":
			var watchers := brain.watchers()
			if not watchers.is_empty():
				brain.gates.cover(watchers[0])
			defend_cooldown = 4.0
		"shield":
			brain.hand.begin_cast(spell_name, brain.hand.stroke_for(spell_name, 1.0), WasWizardBrain.QUICK_DRAW)
			defend_cooldown = 2.5
		"blink_side", "blink_away":
			blink_away(foe, spell_name)
			defend_cooldown = 1.6
		"escape":
			if escape_commit <= 0.0 or escape_dir == 0.0:
				escape_dir = safe_side()  # (once it has chosen a way out, it keeps to it for a while rather than turning back at every lick of flame)
				escape_commit = 1.8
			escape_time = 0.6
			var carrier := first_ready(SpellData.that_carry())
			if carrier != "" and brain.rng.randf() < brain.skill * 0.6:
				var from: Vector2 = wizard.center()
				brain.hand.begin_cast(carrier, WasBrainStrokes.line(from, from + Vector2(escape_dir * 240.0, -12.0)), WasWizardBrain.QUICK_DRAW)  # (to the safe side, not away from the rival)
			defend_cooldown = 0.6
		"repel":
			if spell_name in SpellData.that_carry():
				blink_away(foe, spell_name)
				defend_cooldown = 1.6
				return
			var lifts: bool = spell_name in SpellData.that_lift_caster()
			var stroke := brain.hand.stroke_for(spell_name, 1.0) if lifts else brain.hand.attack_stroke(spell_name)
			brain.hand.begin_cast(spell_name, stroke, WasWizardBrain.QUICK_DRAW + (0.1 if SpellData.spells[spell_name].targeting == "cone" else 0.0))
			defend_cooldown = 2.5 if lifts else 1.8


## The cheapest of these it holds and can pay for, or "".
func first_ready(names: Array) -> String:
	for spell_name: String in WasSpellFacts.cheapest_first(names):
		if _in_hand(spell_name):
			return spell_name
	return ""


func _in_hand(spell_name: String) -> bool:
	return brain.knows(spell_name) and wizard.stamina >= SpellData.spells[spell_name].cost


## Attacks that strike where they are drawn (or set off from there), which one who reads the stroke can step out of.
const LANDS_THERE := ["target", "spot", "sky", "roof", "ground", "around", "creature"]


## What it does about a spell it has read from a rival's trail before the spell goes off, or "" when it is no threat to where it stands. A spell that lands on the place
## drawn is stepped out of.
func answer_stroke(drawn: Dictionary) -> String:
	var spell_name: String = drawn["spell"]
	var rect: Rect2 = drawn["rect"]
	var me := wizard.center()
	if SpellData.spells[spell_name].strikes.get("by", "") in LANDS_THERE:
		if me.x < rect.position.x - 70.0 or me.x > rect.end.x + 70.0:
			return ""  # (it falls, rises or burns where it was drawn, whatever the height: only how far across it lies matters)
		escape_dir = signf(me.x - rect.get_center().x)
		if escape_dir == 0.0:
			escape_dir = 1.0
		escape_commit = 1.2
		return "escape"
	return ""


## What it does about a shot coming at it: a jump, or one of the spells it holds that turns it, shields from it or takes the caster out of its way.
func choose_defence(eta: float, speed := 0.0) -> String:
	var options := {"jump": 1.0 + (1.0 if speed > 0.0 and speed < 450.0 else 0.0)}  # a slow shot can be jumped; a quick one wants a shield or a turn
	var in_time := eta > WasWizardBrain.QUICK_DRAW + 0.05
	for spell_name: String in SpellData.that_turn_shots():
		if in_time and _in_hand(spell_name):
			options["turn:" + spell_name] = 0.6 + 1.6 * brain.skill  # a skilled wizard sends your spells back at you
	for spell_name: String in SpellData.that_shield():
		if in_time and _in_hand(spell_name):
			options["shield:" + spell_name] = 0.5 + (0.7 if speed >= 450.0 else 0.0)
	for spell_name: String in SpellData.that_carry():
		if _in_hand(spell_name):
			options["blink_side:" + spell_name] = 0.7
	if not wizard.is_on_floor():
		options.erase("jump")
	return pick(options) if not options.is_empty() else ""


const LIFTED := 1.7         # a drive into the air keeps the caster out of reach this many times as long as it lasts (there is the way down too)
const SLOWED_FOR := 3.0     # seconds of a slowing it counts on


## What it does about a rival too close, from what each spell it holds does: how many seconds it buys before they are on it again (a throw of them, a slowing, being carried or
## lifted away), counted as what they would have done in them, with what it does to them besides (`WasAttackValue`), against what it costs. `moving_them` leaves out what only moves the caster.
func choose_repel(moving_them := false) -> String:
	var foe: Wizard = brain.opponent
	var to_player := brain.sight.seen_center(foe) - wizard.center()
	var clear: bool = brain.danger.clear_line(wizard.center(), brain.sight.seen_center(foe))
	var ready := SpellData.that_strike().filter(brain.ready_to_cast)
	var now := value.look(foe, to_player, clear)
	var rate := value.rate_of(ready, now)
	var options := {}
	for spell_name: String in ready:
		var does: Dictionary = SpellData.spells[spell_name].strikes
		var close: bool = does["by"] in ["spray", "front", "around"]
		var shoving: bool = does.get("way", "") in ["away", "up"] and float(does.get("throw", 0.0)) >= 600.0
		if not (close or shoving and does["by"] in ["ground", "target"]) or not value.possible(spell_name, now):
			continue
		var seconds := 0.0  # before they are back
		if does.get("way", "") == "away":
			var carry := float(does.get("throw", 0.0)) * maxf(WasAttackValue.SHOVE_GLIDE, float(does.get("lasts", 0.0)))
			seconds = minf(carry, float(does.get("reach", carry))) / WasAttackValue.PACE  # (a stream pushes them no farther than it reaches)
		elif does.get("way", "") == "up":
			seconds = 2.0 * float(does.get("throw", 0.0)) / WasAttackValue.FALLS
		for state: String in does.get("states", {}):
			seconds = maxf(seconds, float(BodyStates.TABLE.get(state, {}).get("move_lost", 0.0)) * minf(does["states"][state], SLOWED_FOR))
		_option(options, "repel:" + spell_name, float(now["their_rate"]) * seconds + value.expected(spell_name, now, ready, rate), spell_name)
	if not moving_them:
		for spell_name: String in SpellData.that_carry():
			if _in_hand(spell_name):
				var far: float = SpellData.spells[spell_name].effect_of("carry")["most"]
				_option(options, "repel:" + spell_name, float(now["their_rate"]) * far / WasAttackValue.PACE, spell_name)
		if not ceiling_over(wizard.center()) and not WasBrainProfile.off("rocket"):
			for spell_name: String in SpellData.that_lift_caster():
				if brain.ready_to_cast(spell_name):
					var up: float = SpellData.spells[spell_name].effect_of("drive")["for"]
					_option(options, "repel:" + spell_name, float(now["their_rate"]) * up * LIFTED, spell_name)  # lifted clear of whoever is on it
	return pick(options) if not options.is_empty() else "escape"


func _option(options: Dictionary, reaction: String, worth: float, spell_name: String) -> void:
	if worth > 0.0:
		options[reaction] = worth * worth / sqrt(maxf(SpellData.spells[spell_name].cost, 1.0))


## Slips along the ground away from the rival, or past them if its back is to a wall.
func blink_away(foe: Wizard, spell_name := "") -> void:
	var carrier := spell_name if spell_name != "" else first_ready(SpellData.that_carry())
	if carrier == "":
		return
	var away := -signf(brain.sight.seen_feet(foe).x - wizard.global_position.x)
	if away == 0.0:
		away = 1.0
	var room := (ArenaGen.of(wizard).right_edge() - wizard.global_position.x) if away > 0.0 else (wizard.global_position.x - ArenaGen.of(wizard).left_edge())
	if room < 120.0:
		away = -away  # cornered: go past the player instead
	var start: Vector2 = wizard.center()
	brain.hand.begin_cast(carrier, WasBrainStrokes.line(start, start + Vector2(away * 240.0, -12.0)), WasWizardBrain.QUICK_DRAW)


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


## Whether stepping off that way would be a mistake. The fall itself is not: no fall hurts anyone. What is at the bottom may, and a hole with no way out holds whoever drops in.
func bad_drop(dx: float) -> bool:
	var ground := over_ground(dx)
	if ground.y - wizard.global_position.y <= CUT_DROP:
		return false
	return brain.danger.hurts_at(ground) or (wizard.nav != null and not wizard.nav.can_stand(brain.tile_of(ground)))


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


## A long fall onto something that hurts (no fall hurts by itself): a Featherfall is drawn the moment it begins, to have the time to drift clear, while the view still keeps up with the stroke. Once the wizard is falling
## fast the screen drags the stroke out of shape, as it would a person's, and it is too late. Walking on as it drops would drag the stroke
## sideways too: it lets go of the keys, as a person does to draw on the way down, and draws as soon as the view keeps up.
func catch_fall() -> void:
	if wizard.is_on_floor() or wizard.velocity.y <= 0.0 or wizard.feather_time > 0.0 or wizard.pen.active() or brain.chant.is_typing():
		return
	var slowing := SpellData.that_slow_a_fall().filter(brain.ready_to_cast)
	if slowing.is_empty():
		return
	var soft: String = slowing[0]
	var drop := drop_below()
	if drop <= WasWizardBrain.LONG_FALL or not brain.danger.hurts_at(wizard.global_position + Vector2(0.0, drop - 6.0)):
		return
	if not brain.hand.drag_ok(soft, WasWizardBrain.QUICK_DRAW):
		brain.hand.stand_still()
		return
	brain.hand.begin_cast(soft, brain.hand.tend_stroke(soft, Vector2.ZERO), WasWizardBrain.QUICK_DRAW)


## A rival standing over its head, on a ledge, or on the far side of a wall too tall to jump (it has run at it and is stopped, and cannot see them): it raises
## itself up to them, or over, with the first spell it holds that does it. True when it has begun.
func chase(to_player: Vector2, sees := true) -> bool:
	if WasBrainProfile.off("movement"):
		return false
	if not wizard.is_on_floor() or brain.rest.has("chase") or brain.go.committed() or brain.go.active() or wizard.nav == null:
		return false
	var rise := wizard.global_position.y - brain.sight.seen_feet(brain.opponent).y
	if rise < WasWizardBrain.CHASE_ABOVE and not cut_off(signf(to_player.x), to_player):
		return false
	var there := brain.go.stand_near(brain.sight.seen_feet(brain.opponent), 2)
	if there == WorldNav.NONE:
		return false
	if _chase_to == WorldNav.NONE or Vector2(there - _chase_to).length() > CHASE_STRAYS:  # (it does not begin thinking again for every step they take)
		_chase_to = there
	match brain.go.ask(_chase_to):
		"found":
			brain.rest["chase"] = WasWizardBrain.CHASE_REST
			if brain.go.by_spells():
				brain.go.set_out()
				brain.go.chasing = true
				return true
		"none":
			brain.rest["chase"] = WasWizardBrain.CHASE_REST
	return false


## Cornered: it asks for a way, by its spells, to a place well off on the side away from the rival. True when it has set out.
func flee(away: float) -> bool:
	_flee_thinking = false
	if WasBrainProfile.off("movement") or WasBrainProfile.off("flee") or not wizard.is_on_floor() or brain.rest.has("flee") or brain.go.committed() or brain.go.active() or wizard.nav == null:
		return false
	var there := brain.go.stand_near(wizard.global_position + Vector2(away * FLEE_FAR, 0.0), FLEE_LOOK)
	if there == WorldNav.NONE or signf(MoveMap.feet(there).x - wizard.global_position.x) != away:
		return false
	if _flee_to == WorldNav.NONE or Vector2(there - _flee_to).length() > CHASE_STRAYS:
		_flee_to = there
	brain.go.fleeing = true  # (to get away is worth what a fight is, in the planner's reckoning)
	var said := brain.go.ask(_flee_to)
	brain.go.fleeing = false
	_flee_thinking = said == "thinking"
	match said:
		"found":
			brain.rest["flee"] = WasWizardBrain.CHASE_REST
			if brain.go.by_spells():
				brain.go.set_out()
				brain.go.fleeing = true
				return true
		"none":
			brain.rest["flee"] = WasWizardBrain.CHASE_REST
	return false


func _too_tall(side: float) -> bool:
	var top := wall_top(int(signf(side)))
	return top != INF and wizard.global_position.y - top > WasWizardBrain.CHASE_ABOVE


## The ground between it and the rival cannot be walked or jumped: a wall too tall, or a drop too deep and wide, close in front of it.
func cut_off(toward: float, to_player: Vector2) -> bool:
	if toward == 0.0 or absf(to_player.x) < 24.0:
		return to_player.y < -WasWizardBrain.CHASE_ABOVE
	for off: float in [40.0, 80.0]:
		if off > absf(to_player.x):
			break
		var ground := over_ground(toward * off).y - wizard.global_position.y
		if ground > CUT_DROP and over_ground(toward * minf(absf(to_player.x), CUT_WIDE)).y - wizard.global_position.y > CUT_DROP:
			return true
	var top := wall_top(int(toward))
	return top != INF and wizard.global_position.y - top > WasWizardBrain.CHASE_ABOVE and absf(to_player.x) > 60.0 and (to_player.y < -WasWizardBrain.CHASE_ABOVE * 0.5 or wizard.is_on_wall())


## It is on its way to a rival by its spells, and they are no longer anywhere near where it is going.
func chase_is_over() -> bool:
	return brain.go.committed() == false and not brain.go.braving and (brain.opponent == null or brain.sight.seen_feet(brain.opponent).distance_to(MoveMap.feet(brain.go.goal)) > CHASE_LOST)


## The height (y) of the top of the wall right in front of it, looking down from well above it, or INF when it is not a wall it can see the top of.
## Whether the way is shut just to a side (-1 or 1): a face too tall to jump, or the world's edge.
func shut_behind(side: float) -> bool:
	var x: float = wizard.global_position.x
	if (side < 0.0 and x < ArenaGen.of(wizard).left_edge() + 60.0) or (side > 0.0 and x > ArenaGen.of(wizard).right_edge() - 60.0):
		return true
	var space := wizard.get_world_2d().direct_space_state
	for high: float in SHUT_HIGHS:
		var from := wizard.global_position + Vector2(0.0, -high)
		if space.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + Vector2(side * SHUT_WITHIN, 0.0), 1)).is_empty():
			return false
	return true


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



## A werebear's or a golem's turn: straight at the rival, and a blow once they are in reach.
func beast(to_player: Vector2, sees: bool) -> void:
	if wizard.bear.reared():
		return  # up for a swipe: it can neither walk nor turn
	var stone := wizard.golem.on
	var reach := SLAM_REACH if stone else CLAW_REACH
	var near := absf(to_player.x) < reach * 0.8
	WizardMotion.walk(wizard, 0.0 if near else signf(to_player.x) * Wizard.SPEED * (GolemForm.speed if stone else WildShape.speed))
	wizard.facing = signf(to_player.x) if to_player.x != 0.0 else wizard.facing
	if sees and absf(to_player.x) < reach and absf(to_player.y) < 60.0:
		if stone:
			wizard.golem.slam()
		else:
			wizard.bear.claw()


## Whether there is a ceiling over a point that an icicle could hang from.
func ceiling_over(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(point, point + Vector2(0.0, -ShapeSpells.ICICLE_REACH))
	query.collision_mask = 1
	var hit := wizard.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["normal"].y > 0.3
