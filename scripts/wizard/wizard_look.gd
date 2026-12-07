class_name WizardLook
extends RefCounted

## What a wizard can look like: it is made of parts (see PartsLook). This also holds the sets of
## colors, which turn two groups of a figure's colors in
## the sprite's shader (see wizard_body.gdshader); a wizard made of parts has the colors of its
## parts, so it always wears the first set.

## Each figure's two groups of colors: the hue at the middle of the group and how far either side of
## it the group reaches (both in turns of the
## color wheel), and the least color a pixel must have to be counted. A fourth number, for the
## figures drawn in dark colors, is how much brighter that group is made when a set of colors
## recolors it, and a fifth is the brightest a pixel can be and still count (to keep skin out of a
## group of browns). The first is the robe, the second the trim.
const GROUPS := {
	# the purple hood and cloak, and the gold edging
	"wizard": [[0.75, 0.14, 0.25], [0.125, 0.04, 0.35]],
}

## A figure whose cloak is drawn in plain black has no hue to turn, so in a set of colors its black
## becomes a very dark shade of the robe's hue:
## how much color, and how bright.
const BLACK_CLOAKS := {}

## The sets of colors, the same for every figure: a name, the hue the robe turns to and how much
## color it keeps, and the same for the trim. The
## first leaves the figure as it was drawn. (A hue of -1 leaves a group alone.)
const PALETTES := [
	{"name": "Original", "robe": [-1.0, 1.0], "trim": [-1.0, 1.0]},
	{"name": "Indigo", "robe": [0.66, 1.0], "trim": [0.13, 1.0]},
	{"name": "Azure", "robe": [0.57, 1.0], "trim": [0.5, 0.3]},
	{"name": "Teal", "robe": [0.48, 0.9], "trim": [0.08, 0.9]},
	{"name": "Emerald", "robe": [0.36, 0.95], "trim": [0.13, 1.0]},
	{"name": "Amber", "robe": [0.08, 1.0], "trim": [0.75, 0.9]},
	{"name": "Rose", "robe": [0.9, 1.0], "trim": [0.14, 0.9]},
	{"name": "Ash", "robe": [-1.0, 0.0], "trim": [-1.0, 0.0]},
]

## The color shown on the button for a set of colors: the robe's, as that figure would wear it.
static func swatch(look: String, palette: int) -> Color:
	var groups: Array = GROUPS.get(look, GROUPS["wizard"])
	var colors: Dictionary = PALETTES[clampi(palette, 0, PALETTES.size() - 1)]
	var hue: float = groups[0][0] if colors["robe"][0] < 0.0 else colors["robe"][0]
	return Color.from_hsv(hue, 0.65 * float(colors["robe"][1]), 0.78)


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


## Sets a sprite's material to show a look in a set of colors. A material that is already on it
## keeps its other work.
static func paint(material: ShaderMaterial, look: String, palette: int) -> void:
	if PartsLook.is_parts(look):
		palette = 0  # the colors of a wizard made of parts are its parts': nothing is turned
	var groups: Array = GROUPS.get(look, GROUPS["wizard"])
	var colors: Dictionary = PALETTES[clampi(palette, 0, PALETTES.size() - 1)]
	var robe: Array = groups[0]
	var trim: Array = groups[1]
	material.set_shader_parameter("robe_group",
		Vector4(robe[0], robe[1], robe[2], robe[3] if robe.size() > 3 else 0.0))
	material.set_shader_parameter("trim_group",
		Vector4(trim[0], trim[1], trim[2], trim[3] if trim.size() > 3 else 0.0))
	var shade := Vector4(-1.0, 0.0, 0.0, 0.0)
	if BLACK_CLOAKS.has(look) and colors["robe"][0] >= 0.0:
		shade = Vector4(colors["robe"][0], BLACK_CLOAKS[look][0], BLACK_CLOAKS[look][1], 0.0)
	material.set_shader_parameter("shade", shade)
	material.set_shader_parameter("caps",
		Vector2(robe[4] if robe.size() > 4 else 1.0, trim[4] if trim.size() > 4 else 1.0))
	material.set_shader_parameter("robe_goal", Vector4(colors["robe"][0], colors["robe"][1], 0.0, 0.0))
	material.set_shader_parameter("trim_goal", Vector4(colors["trim"][0], colors["trim"][1], 0.0, 0.0))


## Dresses a sprite that is not a wizard's own (a cut-scene's, a decoy's) in a look, to the same
## height as a wizard. A look that is none of parts is shown as the
## default one. Returns the layer of magic to lay over it, which the caller adds beside the sprite,
## in the color of the spell it is to show.
static func dress_sprite(sprite: AnimatedSprite2D, look: String, _palette: int) -> MagicLayer:
	var shown := look if PartsLook.is_valid(look) else PartsLook.DEFAULT_LOOK
	var body := sprite as PartsSprite
	body.wear(shown)
	sprite.scale = Vector2.ONE
	body.shade(material_for(shown, 0))
	var layer := MagicLayer.new()
	layer.attach(sprite, PartsLook.option_of(shown, "weapon"))
	return layer


## A material with the wizard's shader, showing a look in a set of colors: for a figure drawn
## outside a wizard (a cut-scene's, or a portrait's).
static func material_for(look: String, palette: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://scripts/fx/wizard_body.gdshader")
	paint(material, look, palette)
	return material
