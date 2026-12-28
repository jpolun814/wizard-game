class_name WizardBody
extends RefCounted

## A wizard's stamina, its death and its sleep, and the timers that run each physics tick. These
## were Wizard's own methods; each takes the wizard it is about (`w`) first.

## A grace that does not run out: the winner of a decided match has it (see MatchEnd).
const FOR_GOOD := 1.0e9


## Spend stamina if there is enough. Returns false and spends nothing otherwise.
static func spend(w: Wizard, amount: float, makes_wait := true) -> bool:
	if w.infinite_time > 0.0:
		return true
	if w.stamina < amount:
		return false
	drain(w, amount, makes_wait)
	return true


## Take stamina even if it's short (misfire penalty); never goes below zero.
## `makes_wait` is false for what the body does (a step, a jump): it does not put off the stamina
## coming back.
static func drain(w: Wizard, amount: float, makes_wait := true) -> void:
	if w.infinite_time > 0.0 or w.is_likeness():
		return
	w.stamina = maxf(w.stamina - amount, 0.0)
	if makes_wait:
		w.since_spend = 0.0


## Pays for a spell in maximum stamina, which only healing brings back. Never takes the last of it:
## false, and nothing paid, if the
## wizard could not live through it.
static func pay_max(w: Wizard, amount: float) -> bool:
	if w.dead or w.max_stamina <= amount or w.is_likeness():
		return false
	w.max_stamina -= amount
	w.stamina = minf(w.stamina, w.max_stamina)
	w.flash = 0.3
	w.since_spend = 0.0
	FloatText.spawn(w.get_parent(), w.center() + Vector2(0, -24), "-%d max" % roundi(amount),
		Color("#ff6b7a"), 1.0)
	return true


## Takes this much off the most stamina the wizard can have, whatever stands between (no veil, no
## grace, no armor): a breath run out, say. It can kill. (A wager lost shows as a hurt does: see
## `Wizard.lose_wager`.)
static func lose_max(w: Wizard, amount: float) -> void:
	take_off(w, amount, false)
	check_death(w)


## The loss itself, by a blow or a breath run out: the stamina goes down with the maximum, and a
## Recovery can bring back what the wizard lost. That is never more than they had, and nothing while
## they are a bear, whose strength is its own (see WildShape).
static func take_off(w: Wizard, amount: float, blow := true) -> void:
	if not w.bear.on:
		w.mending.lost(minf(amount, w.max_stamina), blow)
	w.max_stamina -= amount
	w.stamina = minf(w.stamina, maxf(w.max_stamina, 0.0))


## The breath has run out under water: the most stamina goes, until the wizard breathes again.
static func drown(w: Wizard, amount: float) -> void:
	var had := maxf(w.max_stamina, 0.0)
	take_off(w, amount, false)
	# (told before the death is decided: the person's play log closes as they fall)
	if not w.is_likeness():
		w.lungs.tell_loss(had - maxf(w.max_stamina, 0.0), w.max_stamina <= 0.0)
	check_death(w)
	var shade := ShadowSelf.of(w.get_parent(), w)
	if shade != null:
		shade.caster_hurt(amount)


## Puts the wizard to sleep: down on the ground as in a Faint, but with their stamina as it was,
## until something wakes them (a Long Rest: see Mending).
static func fall_asleep(w: Wizard) -> void:
	if w.dead or w.fainted or w.is_likeness():
		return
	w.bear.end()
	w.golem.end()
	w.fainted = true
	w.asleep = true
	w.faint_left = 1.0e9
	w.pen.drop()


## The sleeper wakes and stands.
static func wake(w: Wizard) -> void:
	if not w.asleep:
		return
	w.asleep = false
	w.fainted = false
	w.faint_left = 0.0


## A person beaten in an earlier world of the match, on any machine but their own, or the dedicated
## server's own wizard: it is out, unseen, as a person is on their own machine.
static func stay_fallen(w: Wizard) -> void:
	w.dead = true
	w.passed = true
	w.collision_layer = 0
	w.gone = true


## The person who played this wizard has left the game: it falls where it stands and fades, and
## nothing more is heard from it.
static func abandon(w: Wizard) -> void:
	var sync := w.get_node_or_null("Sync")
	if sync != null:
		sync.queue_free()
	w.dead = true
	w.shown_anim = &"death"
	pass_away(w)
	w.create_tween().tween_property(w, "modulate:a", 0.0, 0.8).set_delay(1.2)


## Seconds left in the ice.
static func frozen_left(w: Wizard) -> float:
	return w.frozen_time


## A grace in which no blow lands. (Not the pause after a hit, `Wizard.grace`, which many blows are
## meant to get through.)
static func give_grace(w: Wizard, seconds: float) -> void:
	w.untouchable = maxf(w.untouchable, seconds)


## Ends the wizard's life when its stamina is gone: a bear is beaten and not the wizard, a second
## chance may be armed, and a wizard no person plays here falls where it stands.
static func check_death(w: Wizard) -> void:
	if w.is_likeness():
		# (the machine that drives it says when it falls: this one may have run its breath out a moment
		# early, and does not know of a second chance)
		return
	if w.bear.on and w.max_stamina <= 0.0 and not w.dead:
		w.bear.end(true)  # the bear is beaten, and not the wizard
		return
	if w.max_stamina <= 0.0 and not w.dead:
		var world := w.get_tree().get_first_node_in_group(&"world") as World
		# who goes on to the next world, or who won, is settled: no one is beaten after that
		if world != null and (world.leaving or world.match_end.won):
			w.max_stamina = 1.0
			return
		if SecondChance.rescue(w):  # a second chance, armed: every way of dying comes to this question
			return
		w.max_stamina = 0.0
		w.dead = true
		w.movement_enabled = false
		w.pen.drop()
		w.died.emit()
		if not WizardNet.is_person(w):
			pass_away(w)


## A wizard no person plays here (a brain's, or a likeness of another machine's) falls where it
## stands: spells pass through it, and it
## fades after its death tumble. (A person's own wizard stays, for the game-over screen and the
## camera.)
static func pass_away(w: Wizard) -> void:
	if w.passed:
		return
	w.passed = true
	w.layer_alive = w.collision_layer
	w.set_deferred("collision_layer", 0)
	Sfx.cue("wizard", "die", w.center())
	Fx.burst(w.get_parent(), w.center(), Color("#d8d0e8"), 18, 180.0, 0.6, true)
	Fx.smoke(w.get_parent(), w.center(), Color(0.25, 0.2, 0.3, 0.6), 5, 30.0)
	# (a fall far off shakes nobody's screen)
	GameCamera.shake_near(w.get_tree(), w.global_position, 0.18, Wizard.FALL_SHAKE_REACH)


## One tick less of everything that turns a blow away: the pause after a hit, the safety after a
## second chance, and a Crimson Veil's pause.
static func tick_safety(w: Wizard, delta: float) -> void:
	w.grace = maxi(w.grace - 1, 0)
	w.untouchable = maxf(w.untouchable - delta, 0.0)
	for id: int in w.source_grace.keys():
		w.source_grace[id] -= 1
		if w.source_grace[id] <= 0:
			w.source_grace.erase(id)
	w.veil_cool -= delta


## One tick less of what has been put on a body and holds it: a faint (a sleeper's waits to be
## woken), a rage, a fright, and the ground a stomp drove it into. Like the safety, these are
## counted by the clock of what put them there: what rages, frightens or roots ends on the server's
## ticks.
static func tick_holds(w: Wizard, delta: float) -> void:
	if w.fainted:
		w.faint_left -= delta
		if w.faint_left <= 0.0:
			w.fainted = false
			# up again (with no more than the most they have)
			w.stamina = maxf(w.stamina, minf(Wizard.GET_UP, w.max_stamina))
	w.rage_time = maxf(w.rage_time - delta, 0.0)
	w.fear_time = maxf(w.fear_time - delta, 0.0)
	if w.stuck_time > 0.0:
		w.stuck_time -= delta
		if w.stuck_time <= 0.0:
			WizardMotion.unstick(w)


## The timers and the stamina of a frame: what runs out, what comes back, the breath.
static func tick_timers(w: Wizard, delta: float) -> void:
	if w.fainted:
		w.since_spend = 0.0  # nothing comes back while they are down
	if not WizardNet.runs_on_records(w):
		# (else once a tick of the server's: see Wizard._physics_process)
		tick_safety(w, delta)
		tick_holds(w, delta)
	w.lungs.tick(delta)
	w.coat.tick(delta)
	w.safe_place.tick(delta)
	w.mending.tick(delta)
	w.bubbles.tick()
	w.feathers.emitting = w.feather_time > 0.0
	w.swim_time = maxf(w.swim_time - delta, 0.0)
	if w.is_on_floor():
		w.air_jump_ready = true
	if w.infinite_time > 0.0:
		w.stamina = w.max_stamina
	# a hold stops stamina coming back from its first moment (owner, 2026-12-18): while the buttons
	# are down the
	# delay is kept at zero, so it runs its full REGEN_DELAY after the release
	if w.casting:
		w.since_spend = 0.0
	w.since_spend += delta
	if w.golem.on:
		w.golem.tick(delta)
	w.punch.tick(delta)
	if w.bear.on:
		w.bear.tick(delta)
	# it comes back the moment the wizard stops moving their body
	elif w.since_spend >= Wizard.REGEN_DELAY and not w.stepping and not w.casting:
		_restore_stamina(w, Wizard.STAMINA_REGEN * delta)
	if w.sprite == null or w.sprite.is_on_screen():
		w.queue_redraw()
	w.barrier.show_for(w.shield_time)


static func _restore_stamina(w: Wizard, amount: float) -> void:
	w.stamina = minf(w.stamina + amount, w.max_stamina)
