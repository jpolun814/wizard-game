class_name Punch
extends RefCounted

## A punch (the P key): a blow with the bare fist, the weapon put away, for no stamina. It is weak
## on purpose: it does a little harm when nothing else can be done, and
## it is held back by a cooldown of its own. It is not a spell, so it does not use the safety that
## follows a hit (a punch starts none, and one is not stopped
## by it), which is how a punch and a spell can both land together. Reached as `wizard.punch`.

const DAMAGE := 1
const COOLDOWN := 0.25
const DELAY := 0.08       # the blow lands this long after the swing begins
# the layers of a wizard's picture that are the arm that punches
const ARM := ["near_sleeve", "near_cuff", "near_hand"]

# [look, side] -> the shape of its blow (asked for every rival an AI weighs)
static var _blows := {}

var wizard: Wizard
var _cool := 0.0
var _land_in := -1.0   # time until a swing that has begun lands


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## What the punch of a wizard who wears this look strikes with: their arm and fist as the frame it
## lands in draws them.
static func blow(look: String, facing: float) -> Drawn:
	var key := [look, signf(facing)]
	if not _blows.has(key):
		_blows[key] = _arm_of(look, facing)
	return _blows[key]


static func _arm_of(look: String, facing: float) -> Drawn:
	var config := PartsLook.decode(look)
	if config.is_empty():
		config = PartsLook.default_config()  # (as `WizardShow.dress` has it)
	var frame := floori(DELAY * float(PartFrames.manifest()["animations"]["punch"]["fps"]))
	var pictures: Array[Texture2D] = []
	for slot: Dictionary in PartFrames.manifest()["slots"]:
		if slot["name"] in ARM:
			var path := PartFrames.layer_path(slot, config)
			if path != "":
				pictures.append((load(path) as SpriteFrames).get_frame_texture("punch", frame))
	if pictures.is_empty():
		return Drawn.new()  # (a look with no arm drawn meets nothing)
	return Drawn.of(pictures, PartFrames.OFFSET - pictures[0].get_size() * 0.5, facing)


## The punch's timers, as plain values for a snapshot (WizardState).
func timers() -> Dictionary:
	return {
		"cool": _cool,
		"land_in": _land_in
	}


## Sets the timers back to what timers() gave.
func set_timers(t: Dictionary) -> void:
	_cool = t["cool"]
	_land_in = t["land_in"]


## What a frame does: a press of the punch key (the record's punch edge, whoever's hand it is)
## swings, and a swing lands a moment after it begins.
func tick(delta: float) -> void:
	_cool -= delta
	if wizard.dead or WizardStatus.stops_swing(wizard):
		_land_in = -1.0  # what had been begun does not land
	if _land_in >= 0.0:
		_land_in -= delta
		if _land_in < 0.0:
			_land()
	if wizard.pad.punches():
		swing()


## Whether another swing may begin.
func rested() -> bool:
	return _cool <= 0.0


## A swing, which is asked for on the pad (a person's P, a brain within reach of a rival).
func swing() -> bool:
	if (wizard.dead or wizard.fainted or wizard.asleep or wizard.is_frozen() or wizard.bear.on
			or wizard.golem.on or wizard.casting or _cool > 0.0):
		return false
	_cool = COOLDOWN
	_land_in = DELAY
	WizardShow.show_punch(wizard)
	if not wizard.replaying:
		Sfx.cue("punch", "swing", wizard.global_position, -8.0)
	return true


## The blow reaches whoever is in front of the wizard and close enough, seen or not: a fist that
## meets a body has hit it.
func _land() -> void:
	if wizard.replaying:
		return  # (a replay plays no sound or particles, and nothing but the server deals the blow)
	var tree := wizard.get_tree()
	var doll := VoodooDoll.held_by(tree, wizard)
	if doll != null:
		# the blow goes into what is held: only the one it is of takes it, wherever they are
		doll.jolt()
		_hit(doll.punched())
		return
	for body in Fist.struck(wizard, blow(wizard.look, WizardStance.turned(wizard))):
		_hit(body)


## One blow on one body: a real hit, so it uses up what a blow uses up.
func _hit(body: Node2D) -> void:
	if not SpellTargets.affects(body):
		return
	var at := SpellTargets.center_of(body)
	MatchStats.of(wizard).strike(wizard)
	var harm := Damage.from_the_striker(DAMAGE, wizard)
	if body.is_in_group("wizards"):
		var target := body as Wizard
		if not target.is_likeness():
			# (false: no safety follows it, and none stops it)
			target.take_damage(harm, false, false, null, wizard)
		# played between friends, the one who is hit decides: their machine is told of the punch
		# (under a server, this machine's prediction swings too, and replays: the server strikes)
		elif SpellTargets.decides():
			Net.send(target, &"_struck_by_a_punch", [String(wizard.name)])
	elif body.get(&"puppet") == true:
		# (the same for a creature: the host's, or one that a wizard called and their machine drives)
		if SpellTargets.decides():
			Net.send(body, &"_struck_by_a_punch", [String(wizard.name)])
	else:
		body.take_damage(harm, "", false, wizard)
	MatchStats.of(wizard).strike(null)
	Sfx.cue("punch", "hit", at, -4.0)
	Fx.burst(wizard.get_parent(), at, Color(0.9, 0.85, 0.8), 4, 90.0, 0.2, true)
