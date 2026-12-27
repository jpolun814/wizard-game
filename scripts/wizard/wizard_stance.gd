class_name WizardStance
extends RefCounted

## Which way a wizard's body is turned, and where that has its mouth and the end of its staff, wand
## or blade: what the picture shows (WizardShow) and what has to be where the picture has it, asked
## here by both. Each function takes the wizard it is about (`w`) first.


const PEN_BESIDE := 6.0  # how far to one side a stroke ends for the body to be turned to it


## The side of the body a stroke ends on, 1 or -1, and 0 when it ends over the body or there was
## none (`pen` not finite). A person's body is turned there as they draw, and a cast goes by it.
static func pen_side(w: Wizard, pen: Vector2) -> float:
	var across := pen.x - w.global_position.x
	return signf(across) if pen.is_finite() and absf(across) > PEN_BESIDE else 0.0


## Which way the body is turned, 1 or -1: the way it walks, but for a wizard made of parts that a
## cast, the pen, a pull or a shove has turned from it (`Wizard.look_dir`). The one answer for the
## picture and for everything that has to be where the picture has it (#429).
static func turned(w: Wizard) -> float:
	return w.look_dir if w.look_dir != 0.0 and WizardShow.uses_parts(w) else w.facing


## Which way it will be turned once a cast that turns it `toward` has gone off (0 turns it nowhere,
## see `SpellCast.turns_to`), asked before the cast: what `WizardPose.cast` then does. Someone who
## walks faces the way they go, whatever they cast.
static func turned_after(w: Wizard, toward: float) -> float:
	if w.pose.walks_off():
		return w.facing
	return toward if toward != 0.0 and WizardShow.uses_parts(w) else turned(w)


## Where the wizard's mouth is, for Fire Breath: turned the way the body is, or `facing` when that
## is given (1 or -1).
static func mouth(w: Wizard, facing := 0.0) -> Vector2:
	# at the front of the wizard, around the face
	return w.global_position + Vector2(26.0 * (facing if facing != 0.0 else turned(w)), -56.0)


## Where the end of the staff, wand or blade is right now, in the world: the place a stream of water
## or a beam leaves from. The rig that drew the weapon says where
## it is in every frame (`PartFrames.tip_of`). A wizard without parts, a bear or a golem has none
## and gives the mouth.
static func tip(w: Wizard) -> Vector2:
	if w.magic == null or not w.magic.visible or w.golem.shown or w.bear.on:
		return mouth(w)
	return _tip_at(w, String(w.magic.animation), w.magic.frame, w.magic.flip_h)


## Where the gem will be a moment from now, when the staff is thrust out as the spell goes off. A
## spell is made the instant the stroke ends, before the
## body has changed to that pose, so what leaves the staff leaves from here and not from wherever
## the staff was held while drawing. `facing` asks where it would be turned that way (1 or -1).
static func launch_tip(w: Wizard, facing := 0.0) -> Vector2:
	var way := facing if facing != 0.0 else turned(w)
	if w.magic == null or not w.magic.visible or w.golem.shown or w.bear.on:
		return mouth(w, way)
	return thrust_tip(w, way)


## `launch_tip` by the staff they hold, shown or not (a bear and a golem hide it): where their gem
## is thrust to as a wizard.
static func thrust_tip(w: Wizard, way: float) -> Vector2:
	if w.magic == null:
		return mouth(w, way)
	var thrown := PartFrames.weapon_anim(w.magic.weapon, "release")
	return _tip_at(w, thrown, 1, way < 0.0)


## The weapon's tip in one frame, in the world, as the body is placed now (turned the way `flipped`
## says).
static func _tip_at(w: Wizard, anim: String, frame: int, flipped: bool) -> Vector2:
	var spot: Variant = PartFrames.tip_of(w.magic.weapon, anim, frame)
	if spot == null:
		return mouth(w, -1.0 if flipped else 1.0)
	var local: Vector2 = spot
	if flipped:
		local.x = -local.x
	return w.magic.to_global(local + w.magic.offset)
