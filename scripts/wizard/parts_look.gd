class_name PartsLook
extends RefCounted

## A wizard made of parts: skin, outfit and its color, hair, beard, hat and a weapon. The whole
## choice is kept as one String, the look, which is what
## the game passes around everywhere (the settings, the network, the epilogue). "parts:3:" and then
## the values in ORDER, joined with dots. (Looks of "parts:1:" and "parts:2:", from before the
## voices, the trim and the boots were chosen, are still read: see `decode`.)
## The parts themselves, and what each can be, are in res://art/parts/manifest.json (see
## PartFrames).

const PREFIX := "parts:4:"
const ORDER := ["skin", "outfit", "color", "trim", "hair", "hair_color", "beard", "beard_color",
	"hat", "hat_color", "boots", "weapon", "extra", "voice"]
## The orders of the looks of the older games, and what each is missing.
const ORDER_3 := ["skin", "outfit", "color", "trim", "hair", "hair_color", "beard", "beard_color",
	"hat", "hat_color", "boots", "weapon", "voice"]
const ORDER_2 := ["skin", "outfit", "color", "hair", "hair_color", "beard", "beard_color", "hat",
	"hat_color", "weapon", "voice"]
const ORDER_1 := ["skin", "outfit", "color", "hair", "hair_color", "beard", "beard_color", "hat",
	"hat_color", "weapon"]
## Beards that were taken out because they looked like another, and the one each is read as.
const BEARD_NOW := {"braided": "short", "wispy": "goatee"}
## Values of the other options that were taken out for the same reason, and the one each is read as:
## option -> {old value -> value now}.
const TAKEN_OUT := {"outfit": {"ceremonial": "robe"}, "hair": {"straight": "long"},
	"weapon": {"staff_root": "staff_branch", "sickle": "scythe", "carved_wand": "wand",
		"rose_wand": "wand", "bone_wand": "wand", "staff_moon": "staff_orb",
		"staff_lantern": "staff_orb"},
	"beard": {"forked": "short", "soul_patch": "none"}}
## What an outfit of the older games was edged in: gold, but silver (here the nearest, ivory) for
## these colors.
const SILVER_TRIMMED := ["charcoal", "black", "lavender", "gold"]
## The voices (not art, so not in the manifest): the sounds a wizard makes when it jumps and when it
## is hurt. See WizardLook.jump_sound and hurt_sound.
## voice_1 and voice_3 are men, voice_4 and voice_5 women (NOX SOUND's Voices Essentials, CC0).
## (There is no voice_2: it was taken out, and a look that had it speaks with voice_1. The numbers a
## player sees are counted without the gap.)
const VOICES := ["voice_1", "voice_3", "voice_4", "voice_5"]
const DEFAULT := {
	"skin": "tan", "outfit": "coat", "color": "blue", "trim": "charcoal", "hair": "short",
		"hair_color": "auburn", "beard": "short",
	"beard_color": "auburn", "hat": "wide", "hat_color": "blue", "boots": "brown",
		"weapon": "staff_orb", "extra": "none", "voice": "voice_1",
}


# hats with no color of their own (keep in step with tools/wizard_parts/parts.py)
const HAT_NO_COLOR := ["none", "skull", "laurel", "flower_crown", "antlers", "halo", "ram_horns"]
# DEFAULT, written down
const DEFAULT_LOOK := (
	"parts:4:tan.coat.blue.charcoal.short.auburn.short.auburn.wide.blue.brown.staff_orb.none."
	+ "voice_1"
)


## Every option and the values it can have: the parts' (from the manifest) and the voices.
static func options_of_all() -> Dictionary:
	var options: Dictionary = (PartFrames.manifest()["options"] as Dictionary).duplicate()
	options["voice"] = VOICES
	return options


## What a person starting out wears: the character the art was first made with.
static func default_config() -> Dictionary:
	return DEFAULT.duplicate()


static func default_look() -> String:
	return DEFAULT_LOOK


## True for a look made of parts, valid or not.
static func is_parts(look: String) -> bool:
	return look.begins_with("parts:")


## True for a look made of parts whose every value is one the parts have. A look arrives over the
## network, so this is what is trusted.
static func is_valid(look: String) -> bool:
	return not decode(look).is_empty()


## The look for a choice (see decode for what a choice holds).
static func encode(config: Dictionary) -> String:
	var values := PackedStringArray()
	for option: String in ORDER:
		values.append(str(config.get(option, "")))
	return PREFIX + ".".join(values)


## The choice in a look, as option -> value, or empty when the look is not one of parts or holds a
## value there is no part for.
static func decode(look: String) -> Dictionary:
	var values: PackedStringArray
	var order: Array = ORDER
	if look.begins_with(PREFIX):
		values = look.substr(PREFIX.length()).split(".")
	elif look.begins_with("parts:3:"):
		values = look.substr(8).split(".")
		order = ORDER_3
	elif look.begins_with("parts:2:"):
		values = look.substr(8).split(".")
		order = ORDER_2
	elif look.begins_with("parts:1:"):
		values = look.substr(8).split(".")
		order = ORDER_1
	else:
		return {}
	if values.size() != order.size():
		return {}
	var options := options_of_all()
	var config := {}
	for k in order.size():
		config[order[k]] = values[k]
	if config.get("voice") == "voice_2":
		config["voice"] = "voice_1"
	for option: String in TAKEN_OUT:
		if config.has(option):
			config[option] = (TAKEN_OUT[option] as Dictionary).get(config[option], config[option])
	# a look from an older game: what it had not yet chosen is what it was drawn with
	if order != ORDER:
		if not config.has("extra"):
			config["extra"] = "none"
		if order != ORDER_3:
			config["trim"] = "ivory" if SILVER_TRIMMED.has(config["color"]) else "gold"
			config["boots"] = "brown"
			config["beard"] = BEARD_NOW.get(config["beard"], config["beard"])
			config["beard_color"] = (config["beard_color"]
				if (options["beard_color"] as Array).has(config["beard_color"]) else config["hair_color"])
			if not config.has("voice"):
				config["voice"] = VOICES[0]
	if config.get("hat") == "goggles":
		config["hat"] = "none"
		if config.get("extra", "none") == "none":
			config["extra"] = "goggles"
	for option: String in ORDER:
		var val: String = config[option]
		var is_hex: bool = (option in ["color", "trim", "hat_color", "hair_color", "beard_color", "boots"]
			and val.begins_with("#") and val.length() == 7 and val.substr(1).is_valid_hex_number())
		if not is_hex and not (options[option] as Array).has(val):
			return {}
	return config


## A choice made at random: every combination of parts is a good one.
static func random_config(rng: RandomNumberGenerator) -> Dictionary:
	var options := options_of_all()
	var config := {}
	for option: String in ORDER:
		var values: Array = options[option]
		config[option] = values[rng.randi() % values.size()]
	return tied(config)


## A beard is the color of the hair. (The hat has a color of its own.)
static func tied(config: Dictionary) -> Dictionary:
	config["beard_color"] = config["hair_color"]
	return config


## The look of a wizard nobody chose (a seat's, a brain's): the same on every machine for the same
## seed.
static func seeded_look(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return encode(random_config(rng))


## The look with one option set to another value (the creator changes one at a time).
static func with_option(look: String, option: String, value: String) -> String:
	var config := decode(look)
	if config.is_empty():
		config = default_config()
	config[option] = value
	return encode(tied(config))


## The value of one option in a look (the default's when the look is not valid).
static func option_of(look: String, option: String) -> String:
	var config := decode(look)
	if config.is_empty():
		config = DEFAULT
	return config[option]
