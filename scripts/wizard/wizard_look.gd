class_name WizardLook
extends RefCounted

## What a wizard can look like: it is made of parts (see PartsLook), and has the colors of its
## parts.

## The sound of a jump, in the wizard's own voice (the voice a look carries: a man or a woman, one
## of four recordings).
static func jump_sound(look: String) -> String:
	return "jump_" + _voice_of(look)


## The sound of being hurt, in the same voice.
static func hurt_sound(look: String) -> String:
	return "hurt_" + _voice_of(look)


static func _voice_of(look: String) -> String:
	var voice := PartsLook.option_of(look, "voice")
	return voice if PartsLook.VOICES.has(voice) else PartsLook.VOICES[0]


## True for a look the game accepts: a wizard made of parts, every value of it a part there is. (A
## look comes over the network, so it is checked here.)
static func is_look(look: String) -> bool:
	return PartsLook.is_valid(look)


## Dresses a sprite that is not a wizard's own (a cut-scene's, a decoy's) in a look, to the same
## height as a wizard. A look that is none of parts is shown as the
## default one. Returns the layer of magic to lay over it, which the caller adds beside the sprite,
## in the color of the spell it is to show.
static func dress_sprite(sprite: AnimatedSprite2D, look: String) -> MagicLayer:
	var shown := look if PartsLook.is_valid(look) else PartsLook.DEFAULT_LOOK
	var body := sprite as PartsSprite
	body.wear(shown)
	sprite.scale = Vector2.ONE
	body.shade(material())
	var layer := MagicLayer.new()
	layer.attach(sprite, PartsLook.option_of(shown, "weapon"))
	return layer


## A material with the wizard's shader: for a figure drawn outside a wizard (a cut-scene's, or a
## portrait's).
static func material() -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("res://scripts/fx/wizard_body.gdshader")
	return made
