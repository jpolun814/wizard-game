class_name SecondChance
extends RefCounted

## The second chance a chant arms: it waits in the wizard's book and, at the door of death, brings
## them back. Each function takes the wizard it is about (`w`) first.

const SHARE := 0.3  # a wizard brought back has this share of the most it could have
const GRACE := 1.5  # seconds no blow lands after it


## Arms a second chance. One at a time: another does nothing while one is waiting.
static func arm(w: Wizard) -> bool:
	if w.ledger.armed:
		FloatText.spawn(w.get_parent(), w.center() + Vector2(0, -44), "Already armed",
			Color.GRAY, 0.9)
		return false
	w.ledger.armed = true
	var parent := w.get_parent()
	if parent != null and w.is_inside_tree():
		Fx.burst(parent, w.center() + Vector2(0.0, -20.0), Mending.TINT, 14, 60.0, 0.6, true)
	return true


## Death is at the door: a wizard with a second chance armed is brought back, at a share of what
## they could have, to the last safe place they stood, and
## no blow lands for a moment. True when they were saved. Works against every way of dying, since
## every way ends in this question.
static func rescue(w: Wizard) -> bool:
	if not w.ledger.armed or w.dead or w.is_likeness():
		return false
	w.ledger.armed = false
	w.mending.end()
	Substances.relieve(w)
	w.lungs.smother(false)
	w.lungs.air = Lungs.BREATH
	w.max_stamina = roundf(Wizard.MAX_STAMINA * SHARE)
	w.stamina = w.max_stamina
	if w.safe_place.at() != Vector2.INF:
		w.global_position = w.safe_place.at()
		w.reset_physics_interpolation()
	w.velocity = Vector2.ZERO
	WizardBody.give_grace(w, GRACE)
	var at := w.center()
	Fx.pop(w.get_parent(), at, "magic_02", Color("#fff2b0"), 90.0, 0.8, 1.6, 2.0)
	Fx.burst(w.get_parent(), at, Color("#fff2b0"), 24, 200.0, 0.6, true)
	FloatText.spawn(w.get_parent(), at + Vector2(0, -50), "Second chance", Color("#fff2b0"), 1.2,
		1.6)
	return true
