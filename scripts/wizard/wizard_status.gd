class_name WizardStatus
extends RefCounted

## The conditions a wizard is under and the boons that grant them, as one place that reads and
## writes a Wizard's own state. Each function takes the wizard it is about (`w`) first. They were
## Wizard's own methods; they live here so that Wizard stays small enough to read in one go, and
## they touch only what Wizard shows to the rest of the game.


## True while the wizard has a shield up: a Barrier, or a shield another machine reports.
static func has_shield(w: Wizard) -> bool:
	return w.marks & Wizard.SHIELDED != 0 if w.is_likeness() else w.shield_time > 0.0


## True while the wizard is faded from sight.
static func is_faded(w: Wizard) -> bool:
	return w.marks & Wizard.FADED != 0 if w.is_likeness() else w.fade_time > 0.0


## Whether this screen shows anything of this wizard that would tell where they are: not faded,
## and not one it is told nothing of (`Wizard.out_of_sight`). Every light they give asks this.
static func is_shown(w: Wizard) -> bool:
	return not is_faded(w) and not w.out_of_sight


## True when this wizard cannot be seen by anyone else: faded from sight, and not the body at this
## machine (whose own wizard sees themselves faintly).
## Rivals' brains, mobs, Insight and the Hunter's Mark all pass over a wizard like this, and nothing
## of it is drawn.
static func is_unseen(w: Wizard) -> bool:
	return is_faded(w) and not w.is_in_group("player")


## True when `viewer` can make this one out: not faded, or hexed by the viewer (the dark star floats
## over their head for the one who cast it, and
## for nobody else: owner, 2026-12-04). Nothing is seen by bumping into a faded wizard. The person
## at this machine is hidden from every brain and
## creature like anyone else: only their own screen shows them faintly (see is_unseen). A null
## viewer (a creature) sees only the unfaded.
static func is_seen_by(w: Wizard, viewer: Node) -> bool:
	return not is_faded(w) or (w.is_inside_tree() and Hex.on_for(w.get_tree(), w, viewer) != null)


## True while the wizard can cast nothing by a rite: fainted, or silenced.
static func is_muted(w: Wizard) -> bool:
	return w.fainted or w.silenced()


static func is_rooted(w: Wizard) -> bool:
	return w.marks & Wizard.ROOTED != 0 if w.is_likeness() else w.root_time > 0.0


## True while the wizard cannot leave the spot: rooted, or set in ice. For the machine that moves
## the body (the driver's, or the one that predicts it): a likeness has no such timers.
static func is_held_fast(w: Wizard) -> bool:
	return w.root_time > 0.0 or w.frozen_time > 0.0


static func is_slowed(w: Wizard) -> bool:
	return w.marks & Wizard.SLOWED != 0 if w.is_likeness() else w.slow_time > 0.0


## Whether a kind of harm that lies in the way does nothing to it now.
static func proof_against(w: Wizard, kind: String) -> bool:
	return (kind == "heat" and w.lava_proof()) or (kind == "breath" and w.deep_breath_time > 0.0)


## Blessing of Skystep: one extra jump in the air, for a while.
static func grant_haste(w: Wizard, seconds: float) -> void:
	w.haste_time = maxf(w.haste_time, seconds)


static func grant_air_jump(w: Wizard, seconds: float) -> void:
	w.air_jump_time = maxf(w.air_jump_time, seconds)
	w.air_jump_ready = true


static func grant_unlimited(w: Wizard, seconds: float) -> void:
	w.infinite_time = maxf(w.infinite_time, seconds)
	w.stamina = w.max_stamina


static func grant_adrenaline(w: Wizard, seconds: float) -> void:
	w.adrenaline_time = maxf(w.adrenaline_time, seconds)
	w.haste_time = maxf(w.haste_time, seconds)


static func fade_from_sight(w: Wizard, seconds: float) -> void:
	w.fade_time = maxf(w.fade_time, seconds)


## A spell or a chant ends Sneak: a wizard out of sight can do one thing, and doing it shows them.
static func break_sneak(w: Wizard) -> void:
	if w.fade_time > 0.0:
		w.fade_time = 0.0


static func raise_obsidian(w: Wizard, seconds: float) -> void:
	w.obsidian_time = maxf(w.obsidian_time, seconds)
	Sfx.cue("Obsidian Armor", "barrier", w.center())


static func raise_shield(w: Wizard, seconds: float) -> void:
	w.shield_time = maxf(w.shield_time, seconds)
	Sfx.cue("Barrier", "barrier", w.center())


## A wave takes hold of the wizard and carries them, whichever way it runs.
static func start_surf(w: Wizard, direction: float, seconds: float) -> void:
	w.surf_dir = signf(direction) if direction != 0.0 else w.facing
	w.surf_time = seconds


## Frozen, fainted or asleep: a swing already begun is stopped, and does not land afterwards.
static func stops_swing(w: Wizard) -> bool:
	return w.fainted or w.asleep or w.is_frozen()
