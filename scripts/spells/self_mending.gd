class_name SelfMending
extends RefCounted

## The heals a wizard works on themselves, cast with a drawn shape: Cauterize (a sear, all at once,
## and a burn after), Breathe (air, a little at a time for a few
## seconds) and Mud Mask (mud, a little at a time for longer). Each pays its price in stamina when
## drawn, as every spell does, and heals maximum stamina.
## How a heal over time goes on, and what ends it, is `Mending`.

const CAUTERIZE_GIVES := 55.0


## Sears the wounds shut: at once, and then the wizard burns (the law of fire: a wet body cannot be
## lit, so the sear does nothing for a wizard who is wet).
static func cauterize(wizard: Wizard, gives := CAUTERIZE_GIVES) -> void:
	if wizard.is_wet():
		FloatText.spawn(wizard.get_parent(), wizard.center() + Vector2(0, -44), "Too wet", Color.GRAY,
			0.9)
		Fx.smoke(wizard.get_parent(), wizard.center(), Color(0.88, 0.92, 0.96, 0.5), 3, 18.0, 36.0)
		return
	Fx.burst(wizard.get_parent(), wizard.center(), Color("#ff9a3a"), 20, 170.0, 0.5, true)
	Sfx.cue("Cauterize", "mend", wizard.center(), -4.0)
	wizard.mending.give_at_once(gives)
	Substances.ignite(wizard, Damage.burn_seconds_for("Cauterize"), wizard)


## Breathes deeply: a mend of a few seconds that any blow ends.
static func breathe(wizard: Wizard, rate := -1.0) -> void:
	wizard.mending.begin("breathe", rate)
	Sfx.cue("Breathe", "mend", wizard.center(), -4.0)
	aura(wizard, "breathe")


## Covers the wizard in healing mud: a mend of some seconds that nothing ends.
static func mud_mask(wizard: Wizard, rate := -1.0) -> void:
	wizard.mending.begin("mud_mask", rate)
	Sfx.cue("Mud Mask", "mend", wizard.center(), -4.0)
	aura(wizard, "mud_mask")


## The marks of the heals over time that have motes, as they are on the machine that drives this
## wizard (see WizardNet.tell_others).
static func marks_of(wizard: Wizard) -> int:
	return ((Wizard.BREATHING if wizard.mending.is_on("breathe") else 0)
		| (Wizard.MUDDY if wizard.mending.is_on("mud_mask") else 0))


## Whether a heal with motes is on the wizard here: by its own mending, or, for one another machine
## drives, by what that machine says. (A person's own wizard under the dedicated server is told of
## its heal by the snapshot: Mending.follow.)
static func showing(wizard: Wizard, kind: String) -> bool:
	if wizard.is_likeness() and not WizardNet.is_mine(wizard):
		return wizard.marks & (Wizard.BREATHING if kind == "breathe" else Wizard.MUDDY) != 0
	return wizard.mending.is_on(kind)


## A likeness shows the motes of the heals its driver says are on it, however late it came to be.
static func follow(wizard: Wizard) -> void:
	for kind: String in ["breathe", "mud_mask"]:
		if showing(wizard, kind) and not wizard.get_children().any(func(child: Node) -> bool:
				return child is MendAura and child.kind == kind and not child.is_queued_for_deletion()):
			aura(wizard, kind)


## Motes that go about the wizard for as long as their heal goes on (Breathe's or Mud Mask's).
static func aura(wizard: Wizard, kind: String) -> void:
	for old in wizard.get_children():
		if old is MendAura and old.kind == kind:
			old.queue_free()
	var motes := MendAura.new()
	motes.kind = kind
	motes.color = Color(0.92, 0.97, 1.0, 0.55) if kind == "breathe" else Color(0.42, 0.3, 0.2, 0.9)
	motes.texture_name = "smoke_01" if kind == "breathe" else "dirt_01"
	wizard.add_child(motes)
