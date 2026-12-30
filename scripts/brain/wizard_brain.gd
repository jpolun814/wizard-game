class_name WizardBrain
extends RefCounted

## A rival wizard's mind. It plays the way a player would: it sees what is on its screen, remembers
## it, and casts only the spells whose pages it has found,
## each drawn as a real gesture and read by the same recognizer as a person's.
##
## It decides by one method (docs/handoff/25_ai_decisions.md; read it before changing anything
## here):
## sense its eyes and memory (`BrainSight`, `BrainNotice`, `BrainExplore`), what it believes of each
## rival (`BrainBelief`)
##   picture  all of that, in one shared place (`BrainPicture`)
## score every thing its hands could do (`HandOptions`), every place its feet could make for
## (`BrainPlaces`), every errand (`BrainGoals`), all in one
## currency, from the same models (`AttackModel`, `ThreatModel`, `SelfModel`, `StaminaValue`)
##   do       the best of each (`BrainHand`, `BrainChant`, `BrainTravel`, `MoveDo`)
## A level (`BrainLevel`) changes only what a person's body would: how quick, how true, how much it
## remembers.

const WALK_SPEED := 300.0     # the most it asks for while placing its feet just so (see flat_out)
const SWIM_ARRIVE := 48.0     # pixels from the place it swims to at which it has got there
# seconds a new page is looked at before its spell is drawn (the middle half of the recordings)
const READ_MIN := 0.87
const READ_MAX := 1.55
const VALUE_EVERY := 1.0      # and between workings of what stamina is worth (warm-started)

## How many frames it waits between its looking and deciding (its feet are used every frame): six, a
## tenth of a second. People take in a scene and choose what to do a
## few times a second (their reaction to something new takes 0.2 to 0.5 s, but that is a delay, not
## how often they look: `BrainPicture` applies it to what it is shown).
## Each wizard does it on its own frame of the few (its name settles which), so no two of a match
## think at once: time slicing, as game AI does it
## (https://github-wiki-see.page/m/libgdx/gdx-ai/wiki/Scheduling).
const THINK_EVERY := 6

var wizard: Wizard            # the body it plays
var skill := 0.6              # 0 to 1: how quick its reactions are and how true its aim is
# how long it keeps a rival's place and spells in mind, against the usual (see BrainLevel)
var memory := 1.0
var level := BrainLevel.DEFAULT
# asleep: it does nothing (the sparring partner of the waiting room, when nobody is there to spar
# with)
var dormant := false
# how much slower than the usual it reacts (see BrainLevel); under 1 only at the top two levels
var slow := 1.0
# how much wider than the usual its aim and its hand stray (see BrainLevel); never under 1
var clumsy := 1.0
# what a point of a rival's strength is worth to it against a point of its own (for the recorder)
var strength := 0.5
# what stamina is wanted for just now besides what the hands weigh: name -> [stamina, points it
# would bring] (see StaminaValue)
var uses := {}
var cast_cooldown := 0.0     # seconds until its hands are looked to again
var recharging := false      # something is worth casting, and the stamina for it is wanted more
var jump_cooldown := 0.0
var clock := 0.0                 # seconds this brain has been thinking
# the pages it has set eyes on, and not read (id -> true): it goes only for those
var seen_pages := {}
var rng := RandomNumberGenerator.new()
var hand: BrainHand
var hands: HandOptions
var places: BrainPlaces
var goals: BrainGoals
var belief: BrainBelief
var creatures: CreatureBelief
var picture: BrainPicture
var trails: BrainTrails  # what it makes of the strokes it watches
var attack: AttackModel
var threat: ThreatModel
var throws: ThrowPrice
var self_model: SelfModel
var stamina_value: StaminaValue
var ground: BrainGround
var travel: BrainTravel
var breath: BrainBreath
var explore: BrainExplore
var go: MoveDo  # getting somewhere by its spells
var chant: BrainChant
var danger: BrainDanger
var sight: BrainSight
var notice: BrainNotice  # the obstacles and things about it that it has seen
var opponent: Wizard                 # the rival its eye is on, and that it aims at
var route := WizardRoute.new()
# what it is traveling to: "page", "foe", "portal", "exit", "explore", or "" for nothing
var goal := ""
var wise_to_mirages := false      # it has watched a mirage fade, and now sees the waver of the rest
# seconds it stands still while a chant is typed or a way over water grows
var settle := 0.0
# what the thinking about ways may take each physics tick, shared with the match's other wizards
# (see PlanBudget)
var plan_budget: PlanBudget
# granted round-robin by Minds so per-tick AI cost stays O(1)
var allow_slow := true
var turns := SlowTurn.new(THINK_EVERY)  # when its slow turn comes
# seconds that a Hunter's Mark lasts for it: a wizard faded from sight can be found
var scent := 0.0


var baits := BrainBaits.new()  # the false pages it has laid (see BrainBaits)
# page -> the time on clock until which it is still reading it (see _note_new_pages)
var _read_until := {}
var _pages_noted := -1
var _ledger_noted: Ledger
var _value_in := 0.0

# whether it was a bear, and a golem, when it last looked (see _heed_its_shape)
var _shape := [false, false]
# which build of the ways its list of pages it cannot reach belongs to
var _nav_version := -1
var _hurt_age := 99.0            # seconds since it was last hurt


var _feet_free := false   # whether the last thinking left the feet to be used


func _init(body: Wizard, match_dice: Dice = null, shared_budget: PlanBudget = null) -> void:
	wizard = body
	# (the thinking about ways it may share each tick: the match's, or its own alone)
	plan_budget = shared_budget if shared_budget != null else PlanBudget.new()
	rng = (match_dice if match_dice != null else Dice.at(body)).of(["brain", String(body.name),
		Vector2i(body.position)])
	skill = GameSettings.rival_skill()
	hand = BrainHand.new(self, body)
	go = MoveDo.new(self, body)
	travel = BrainTravel.new(self, body)
	breath = BrainBreath.new(self, body)
	explore = BrainExplore.new(self, body)
	chant = BrainChant.new(self, body)
	danger = BrainDanger.new(self, body)
	sight = BrainSight.new(self, body)
	notice = BrainNotice.new(self, body)
	ground = BrainGround.new(self, body)
	belief = BrainBelief.new(self, body)
	creatures = CreatureBelief.new(body)
	picture = BrainPicture.new(self, body)
	trails = BrainTrails.new(self, body)
	attack = AttackModel.new(self, body)
	threat = ThreatModel.new(self, body)
	throws = ThrowPrice.new(self, body)
	self_model = SelfModel.new(self, body)
	stamina_value = StaminaValue.new(body)
	hands = HandOptions.new(self, body)
	places = _new_places()
	goals = _new_goals()


func _new_places() -> BrainPlaces:
	return BrainPlaces.new(self, wizard)


func _new_goals() -> BrainGoals:
	return BrainGoals.new(self, wizard)


## Plays at one of the nine levels (see BrainLevel).
func set_level(new_level: int) -> void:
	level = clampi(new_level, 1, BrainLevel.LEVELS)
	skill = BrainLevel.skill_of(level)
	memory = BrainLevel.memory_of(level)
	slow = BrainLevel.slow_of(level)
	clumsy = BrainLevel.clumsy_of(level)


## How long it takes to answer something it has seen: the middle half of the reactions recorded from
## people runs from a quarter of a second to over three
## quarters (tools/measure_human.py); a skilled wizard is at the quick end of that.
func reaction_time() -> float:
	return (lerpf(0.45, 0.25, skill) + 0.1) * slow


## Seconds it takes to draw a spell: as long as a person takes over it.
func draw_time(spell_name: String) -> float:
	return BrainStrokes.skilled_stroke(spell_name, skill, slow)


## A Hunter's Mark was cast: for a while it can find a wizard who has faded from sight.
func catch_scent(seconds: float) -> void:
	scent = maxf(scent, seconds)


## Called when the wizard takes damage (a real hit while it draws breaks its spell, for anyone: see
## `Wizard.take_damage`); it looks at its footing afresh once it can.
func on_hurt(_amount: int) -> void:
	_hurt_age = 0.0
	# a blow startles: a person does not answer it in the same instant
	cast_cooldown = maxf(cast_cooldown, reaction_time())


## A person cannot type a chant on the move, in the air or under blows, and stops when any of them
## happens.
func _typing_disturbed() -> bool:
	return (
		not wizard.is_on_floor() or _hurt_age < reaction_time()
		or (absf(wizard.velocity.x) > BrainPriors.MOVING and chant.age > BrainChant.STOPPING)
		or wizard.pen.active() or wizard.is_frozen() or wizard.lungs.holding()
		or threat.hazard_at(wizard.global_position)
		* maxf(chant.typing_time(chant.last) - chant.age, 0.0)
		> maxf(self_model.chant_value(chant.last), 0.0)
	)


func think(delta: float) -> void:
	var since := turns.tick(delta, allow_slow)
	if since >= 0.0:
		_think_slowly(since)
	_think_quickly(delta)


## Looking about and deciding, which is done every few frames: nothing here needs to be quicker than
## a person's eyes and mind.
func _think_slowly(delta: float) -> void:
	_feet_free = false
	if dormant:
		wizard.pad.walk = 0.0
		wizard.pen.drop()
		return
	picture.forget_gone()
	PerfTimer.begin(&"brain_clocks")
	_run_clocks(delta)
	PerfTimer.end(&"brain_clocks")
	PerfTimer.begin(&"brain_sense")
	_sense(delta)
	PerfTimer.end(&"brain_sense")
	# the chant box is open: it can only type, or close the box to do something else (see
	# BrainChant.while_typing)
	if chant.is_typing():
		chant.while_typing()
		return
	_heed_news()
	goals.tick()
	BrainSacrifice.consider(self)
	PerfTimer.begin(&"brain_hands")
	_use_hands()
	PerfTimer.end(&"brain_hands")
	_feet_free = true


## The feet, every frame: stepping, steering along a way, a jump at its moment (a hand on the
## controls is as quick as the frame).
func _think_quickly(delta: float) -> void:
	picture.forget_gone()  # (its feet may choose a place or an errand between two looks about)
	chant.type_tick(delta)
	if wizard.nav != null and not dormant:
		# (a little of the thinking about a way by its spells each frame, so that no frame has much of it)
		go.tick_thought(delta)
	if _feet_free:
		PerfTimer.begin(&"steering")
		_use_feet(delta)
		PerfTimer.end(&"steering")


## What it has just set eyes on that harms: ways thought without it are thought again, and when it
## lies on the way it is going, so is that (as incremental
## planners replan only for a change on the path: https://en.wikipedia.org/wiki/D*#D*_Lite), once
## its feet are on something.
func _heed_news() -> void:
	if notice.news.is_empty() or go.committed() or not wizard.is_on_floor():
		return
	go.forget_thoughts()
	if MoveQueries.crossed_by(self, notice.news):
		go.stop()
		route.clear()
		goal = ""
	notice.news.clear()


## What runs out as time goes.
func _run_clocks(delta: float) -> void:
	_hurt_age += delta
	_note_new_pages(delta)
	travel.dash -= delta
	hand.tick(delta)
	if chant.is_typing() and _typing_disturbed():  # it breaks off the chant
		chant.close()
		chant.said_failed[chant.last] = reaction_time()
	if not wizard.pen.active() and hand.pending.is_empty():
		cast_cooldown -= delta
	jump_cooldown -= delta
	settle -= delta
	scent -= delta
	_value_in -= delta
	chant.tick(delta)
	explore.note_sights(delta)
	_heed_its_shape()
	if wizard.nav != null and wizard.nav.version != _nav_version:
		_nav_version = wizard.nav.version
		go.forget_failures()
		# the ground has changed: pages that could not be reached may be reachable now
		goals.progress.forget_failures()


## A bear and a golem draw nothing, and a golem leaps less far: when its shape changes, the way it
## was on was another body's, and it looks for its way again.
func _heed_its_shape() -> void:
	var now := [wizard.bear.on, wizard.golem.on]
	if now == _shape:
		return
	_shape = now
	go.stop()
	go.forget_thoughts()
	route.clear()
	goals.ways.forget()
	explore.weigh_again()
	goal = ""


## Looking about, and writing what it sees into the picture.
func _sense(delta: float) -> void:
	belief.tick(delta)
	sight.look_about(delta)
	sight.notice_decoys(delta)
	opponent = sight.lure.caster if sight.lure != null else sight.nearest_foe()
	picture.refresh()
	goals.feel_the_shaking()
	if _value_in <= 0.0:
		_value_in = VALUE_EVERY
		stamina_value.update(reaction_time() + draw_time(hands.chose), picture.to_be_had())
		strength = threat.worth_now()


## The hands: when they are free, everything they could do is weighed and the best done.
func _use_hands() -> void:
	if cast_cooldown > 0.0 or wizard.pen.active() or not hand.pending.is_empty() or go.committed():
		return
	var prev_chose := hands.chose
	var did := hands.choose()
	if did and (wizard.pen.active() or not hand.pending.is_empty()):
		cast_cooldown = maxf(reaction_time(),
			BrainStrokes.cast_gap(hands.chose != prev_chose, skill, slow))
	else:
		cast_cooldown = reaction_time()


## The feet: a way by its spells that it is in the middle of, standing while it must, or the best
## place.
func _use_feet(delta: float) -> void:
	var run := 0.0
	var free := false  # whether the feet were left to stand
	if go.committed() or (go.active() and (go.chasing or go.fleeing)):
		PerfTimer.begin(&"steer_way")
		run = go.go(delta)
		PerfTimer.end(&"steer_way")
	elif settle <= 0.0 and not hand.hold_still > 0.0:
		PerfTimer.begin(&"steer_places")
		run = places.step(delta)
		PerfTimer.end(&"steer_places")
		free = true
	if wizard.flying:
		return
	WizardMotion.walk(wizard, run)
	if free and run == 0.0:
		turn_to_rival()


## A wizard faces the way it walks and has no other way to turn, as a person has none: standing
## free, with a rival on the other side, it takes a step toward them. It
## does not turn while its hands are busy (a stroke drawn, one about to be, a chant typed: a step
## would drag the one and break the other), nor while it takes hold of a vine (a step sideways
## lets go of it), nor in the air, nor when
## the rival is nearer than the step is long (it would pass them and turn back).
func turn_to_rival() -> void:
	if (opponent == null or picture.foes.is_empty() or not (wizard.is_on_floor() or wizard.flying)
			or wizard.pen.active() or not hand.pending.is_empty() or chant.is_typing()
			or wizard.pad.climb):
		return
	var across := sight.seen_center(opponent).x - wizard.global_position.x
	var pace := WizardMotion.walking_speed(wizard)
	if (signf(across) != 0.0 and signf(across) != WizardStance.turned(wizard) and absf(across) > pace
			* wizard.get_physics_process_delta_time()):
		WizardMotion.walk(wizard, signf(across) * pace)


## What to ask its legs for to walk as fast as its body can now: hurried, the haste is used (#416).
func flat_out() -> float:
	return WizardMotion.walking_speed(wizard)


## Whether it holds the page of a spell.
func knows(spell_name: String) -> bool:
	if spell_name.begins_with("chant:"):
		return wizard.ledger.knows_chant(spell_name.substr(6))
	return wizard.ledger.knows_spell(spell_name)


## What it is doing, for a report.
func status() -> String:
	return "%s (%s) %s" % [goal if goal != "" else "nothing", route.status(),
		places.choice.get("kind", "")]


## How worn it is, 0 to 1 (for the recorder).
func caution() -> float:
	return 1.0 - wizard.max_stamina / Wizard.MAX_STAMINA


## The tile a body stands in, from its feet.
func tile_of(feet: Vector2) -> Vector2i:
	return Vector2i(floori(feet.x / WizardRoute.TILE), floori((feet.y - 1.0) / WizardRoute.TILE))


## True when it can make out another wizard: on its screen, in plain sight, not faded from sight.
func eyes_see(other: Wizard) -> bool:
	return wizard.eyes.sees_wizard(other)


## The wizard its eye is on.
func foe() -> Wizard:
	return opponent


## The pull of gravity on a stroke it draws now: the screen follows a wizard that falls, and drags
## the stroke with it. (In deep water it sinks, slower and no faster than so much: see
## WizardMotion.fall.)
func drag_gravity() -> float:
	if wizard.swim_time > 0.0 and not wizard.is_on_floor():
		return Wizard.SWIM_GRAVITY if wizard.velocity.y < Wizard.SINK_SPEED else 0.0
	return 0.0 if wizard.is_on_floor() else wizard.gravity


## Where the rival it aims at will be by the time a spell lands, judged with the wizard's skill: a
## skilled wizard leads them well.
func predict(seconds: float) -> Vector2:
	var other: Wizard = opponent
	var moving := sight.seen_velocity(other)
	var lead: Vector2 = moving * seconds * skill
	var here: Vector2 = sight.seen_center(other)
	if sight.looks_grounded(other):
		lead.y = 0.0
	# a rival in the air comes down: where it will be is on the arc of its jump, and no lower than the
	# ground under it
	else:
		var rise: float = moving.y * seconds + 0.5 * other.gravity * seconds * seconds
		var floor_at := SpellTargets.ground_below(wizard.get_world_2d(), here + Vector2(lead.x, 0.0),
			900.0)
		# (the middle of a taller body is farther over the ground it comes down on, a bear's less)
		var taller := (FormBody.height(picture.form_of_rival(other)) - Wizard.BODY_HEIGHT) * 0.5
		lead.y = minf(rise, floor_at.y - 22.0 - taller - here.y)
	# one that mostly steps the same way from a shot is led there: with that share of the odds it runs
	# that way once it has had time to react
	var lean := belief.dodge_lean(other)
	lead.x += ((lean * picture.pace_of_rival(other) - absf(lean) * moving.x)
			* maxf(seconds - AttackModel.reaction_median(), 0.0) * skill)
	return here + lead


## A brain that has watched a mirage fade learns to see the waver of the next, and does not go for
## it.
func saw_a_mirage_fade() -> void:
	wise_to_mirages = true


## A page newly in its book is looked at before its spell can be drawn: a person reads the picture
## first, about a second.
func _note_new_pages(delta: float) -> void:
	clock += delta
	if wizard.ledger == null:
		return
	var pages: Dictionary = wizard.ledger.pages
	# a book handed over whole (a new match, the waiting room's): its pages are known already
	var fresh := wizard.ledger != _ledger_noted
	if wizard.ledger.version == _pages_noted and not fresh:
		return
	_ledger_noted = wizard.ledger
	_pages_noted = wizard.ledger.version
	for page in pages:
		if not _read_until.has(page):
			_read_until[page] = 0.0 if fresh else clock + rng.randf_range(READ_MIN, READ_MAX)


## True while it stands still to draw.
func holds_still() -> bool:
	return hand.hold_still > 0.0


## Whether a Vacuum of its own still holds someone (any other spell it cast would let them go).
func smothering() -> bool:
	for vacuum: Vacuum in wizard.get_tree().get_nodes_in_group("vacuums"):
		if vacuum.caster == wizard:
			return true
	return false


## Whether it may cast a spell now: it holds the page, is not silenced, and has the strength (blood
## is paid in maximum stamina, and never to the last drop).
func ready_to_cast(spell_name: String) -> bool:
	if not knows(spell_name) or wizard.silenced() or wizard.rage_time > 0.0:
		return false
	if _read_until.get(spell_name, 0.0) > clock:
		return false  # a page just read: it is still looking at the picture
	var spell: Spell = SpellData.spells[spell_name]
	# the cost at the caster's own level, as the game charges it (scripts/arena/casting.gd)
	var cost := spell.cost_at({}, wizard.ledger.level(spell_name))
	var paid := wizard.max_stamina > cost if spell.pays_max() else wizard.stamina >= cost
	# (the place is asked last: a form's room is a question for the physics space)
	return (paid and SpellLimits.refusal(wizard, spell_name) == ""
			and not SpellLimits.fizzles(wizard, spell_name))
