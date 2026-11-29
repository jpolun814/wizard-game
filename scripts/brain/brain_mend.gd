class_name BrainMend
extends RefCounted

## How an AI wizard looks after itself: resting to get its strength back, camping at its spring, and the small things it tends to (a light in the dark, its health, the scent of whoever it has lost).

var camped := false             # it rests by its spring to mend
var camped_for := 0.0
var mend_wait := 0.0
var resting := false            # it has stopped to get its breath back
var sight_wait := 0.0              # seconds before it thinks again of saying the chant that sees in the dark
var brace_wait := 0.0              # seconds before it thinks again of saying the chant that fills its strength
var tend_cooldown := 3.0        # counting down to the next time it looks to its own needs

var brain: WizardBrain
var wizard: Wizard
var value: HelpValue


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body
	value = HelpValue.new(owner, body)


## Wounds: a wizard worn down to a small maximum, with no one at its heels, says a chant, or goes to its spring, and rests until it has
## mended, as a person does. Returns the speed to walk at, or NAN when it is not mending.
func mend(delta: float, fighting: bool) -> float:
	mend_wait -= delta
	brace_wait -= delta
	sight_wait -= delta
	if (brain.chant.is_typing() or camped or brain.settle > 0.0) and (brain.assailant() != null or brain.danger.scorched() or brain.danger.bitten()):  # it does not sit and chant with a blade or a flame on it
		brain.chant.typing = ""
		brain.settle = 0.0
		camped = false
		mend_wait = 3.0
		return NAN
	if (wizard.mending.is_on("rest") or wizard.mending.is_on("mud_mask") or wizard.mending.is_on("breathe")) and not fighting and wizard.max_stamina < Wizard.MAX_STAMINA * WizardBrain.MEND_UNTIL:
		return 0.0  # it sits still while a heal goes on (a Rest is ended by moving, and nothing else is worth walking off for)
	var fire := camp_near(wizard.global_position, 900.0)
	if camped:
		camped_for += delta
		var healed := wizard.max_stamina >= Wizard.MAX_STAMINA * WizardBrain.MEND_UNTIL
		if fighting or healed or camped_for > WizardBrain.MEND_MAX or fire == null or wizard.shifted():
			camped = false
			mend_wait = 12.0
			return NAN
		var off := fire.global_position.x - wizard.global_position.x
		if absf(off) > 50.0:
			return signf(off) * WizardBrain.WALK_SPEED * 0.8
		return 0.0
	if fighting or mend_wait > 0.0 or wizard.max_stamina >= Wizard.MAX_STAMINA * WizardBrain.MEND_BELOW or not wizard.is_on_floor() or wizard.pen.active() or wizard.shifted():
		return NAN
	if fire != null and absf(fire.global_position.y - wizard.global_position.y) < 120.0:
		camped = true
		camped_for = 0.0
		return 0.0
	var chant := heal_chant()
	if chant != "":
		if not brain.quiet_here():  # not here: it goes on a while, and tries again
			mend_wait = 5.0
			return NAN
		brain.chant.open(chant)
		return 0.0
	mend_wait = 30.0
	return NAN


## Looks to what it needs, and casts for it: a way up to a rival over its head, a light in the dark, its strength, and something between it and a rival who
## is hurting it. True when it has begun a cast.
## Whether the Chant of Darkvision is on it already (its light is a flare nobody sees).
func _sees_in_the_dark() -> bool:
	for flare: Flare in wizard.get_tree().get_nodes_in_group("flares"):
		if flare.unseen and flare.caster == wizard:
			return true
	return false


func tend(to_player: Vector2, sees: bool, fighting: bool) -> bool:
	if fighting and brain.combat.chase(to_player, sees):
		return true
	if not fighting and brace_wait <= 0.0 and brain.knows("chant:boundless") and wizard.infinite_time <= 0.0 and brain.quiet_here() and not BrainProfile.off("brace") and brain.pressure > 0.3:
		brace_wait = 50.0  # a rival it has seen shoot at it is somewhere near, and not yet on it: it says the words that fill the strength, as a person would before a fight
		brain.chant.open("boundless")
		return true
	if not fighting and sight_wait <= 0.0 and brain.in_dark() and brain.knows("chant:darkvision") and brain.quiet_here() and not _sees_in_the_dark():
		sight_wait = 60.0  # the dark has come down on it: it says the words that let it see, as a person would
		brain.chant.open("darkvision")
		return true
	if not fighting and brain.knows("chant:second_chance") and not wizard.mending.is_armed() and brain.quiet_here() and brace_wait <= 0.0:
		brace_wait = 50.0  # a second chance is said ahead of need, once, as a person would
		brain.chant.open("second_chance")
		return true
	# Each spell cast for one's own sake is weighed by what it does for the wizard just now (HelpValue).
	var weights := value.weigh(SpellData.that_help(), to_player, sees, fighting)
	if brain.recharging and fighting:  # nothing is cast while it gets its stamina back (each cast puts the return off), but what is for being worn out
		for spell_name: String in weights.keys():
			if not SpellData.SPELLS[spell_name].helps.has("haste"):
				weights[spell_name] = 0.0
	var choice := brain.combat.pick(weights)
	if choice == "":
		return false
	var helps: Dictionary = SpellData.SPELLS[choice].helps
	if not brain.hand.begin_cast(choice, brain.hand.tend_stroke(choice, to_player), float(helps.get("draw", WizardBrain.QUICK_DRAW))):
		return false
	brain.rest[choice] = float(helps["rest"])
	return true


## The chant it says to mend, or "": the greatest it holds first. A Recovery is said only after a wound it could bring back, a Long Rest only where no one is about to
## find it asleep, and a Stitch or a Gamble never (a person does not stake the little strength they have left on a throw).
func heal_chant() -> String:
	for id: String in ["restoration", "mending", "recovery", "long_rest", "rest"]:
		if not brain.knows("chant:" + id):
			continue
		if id == "recovery" and wizard.mending.recent_loss() < 12.0:
			continue
		if id == "long_rest" and (brain.pressure > 0.0 or wizard.max_stamina > Wizard.MAX_STAMINA * 0.35 or brain.assailant() != null):
			continue
		return id
	return ""


## The place it can mend by, within reach of a point (a spring it raised), or null.
func camp_near(point: Vector2, reach: float) -> Node2D:
	var best: Node2D = null
	var best_gap := reach
	var spring := HealingSpring.of(wizard.get_tree(), wizard)
	if spring != null and spring.global_position.distance_to(point) < best_gap:
		best = spring
	return best
