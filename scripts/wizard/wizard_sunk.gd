class_name WizardSunk
extends RefCounted

## How a wizard stuck in the ground is drawn: cut off at the waist (see the shader's cut), with the
## cut on the ground, in whatever shape it has. Each function takes the wizard it is about (`w`).

const WIZARD_HEIGHT := 138.0  # a frame of a wizard made of parts
const WIZARD_DROP := 57.0  # how far such a wizard is drawn below where it stands
const WAIST := 0.3  # how far up its frame a body is cut


## Draws the wizard sunk in the ground to the waist, or standing on it again, whole.
static func sink(w: Wizard, down: bool) -> void:
	w.sunk = down
	# where the waist is, from the sprite's own middle
	var cut := w.sprite.offset.y + (0.5 - WAIST) * _height(w) if down else 1.0e9
	w.body_material.set_shader_parameter("cut", cut)
	w.magic.set_cut(cut)
	w.sprite.position = Vector2(0, depth(w)) if down else Vector2.ZERO


## A wizard that changes shape while stuck is cut off at its new body's waist: the cut of the old
## one hid a bear entirely.
static func redraw(w: Wizard) -> void:
	if w.sunk:
		sink(w, true)


## How far a stuck body is drawn below where it stands. A bear or a golem is lower than a wizard:
## as deep as one, hardly any of it was left over the ground.
static func depth(w: Wizard) -> float:
	return WIZARD_DROP if WizardShow.uses_parts(w) else WAIST * _height(w)


static func _height(w: Wizard) -> float:
	return WIZARD_HEIGHT if WizardShow.uses_parts(w) else float(PixelArt.CHARACTERS[w.art]["size"].y)
