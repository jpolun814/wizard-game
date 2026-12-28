class_name PartFrames
extends RefCounted

## The art of a custom wizard: for each part, a SpriteFrames over a trimmed texture atlas
## (res://art/parts/<slot>/<variant>.res, made by tools/wizard_parts/atlas.py
## and tools/make_part_frames.gd; manifest.json there says what the parts are). A wizard is its
## parts stacked as sprites (see PartsSprite): nothing is composed here.

const DIR := "res://art/parts/"
## Where a frame is drawn from the wizard's feet: its middle is half a frame up, less the one row
## under the boots that the art leaves empty (the first wizard's boots
## were on the bottom row, these are on the one above), so the boots stand on the ground and not
## over it.
const OFFSET := Vector2(0.0, -68.0)
## What a weapon may move in its own way, and what a weapon with no way of its own plays instead.
## Its own is the animation called <kind>_<weapon>, found by name
## (tools/wizard_parts/weapon_anims: one file per weapon).
const WEAPON_KINDS := {"lift": "", "draw": "cast", "release": "release"}

static var _manifest: Dictionary
static var _clock: SpriteFrames

# weapon -> animation -> the place a shot leaves it in each frame (tips.json, written by the rig)
static var _tips := {}


## Where a shot leaves a weapon in one frame of an animation, from the middle of the picture (x runs
## forward when the wizard faces right), or null where the
## wizard holds nothing (the shot then leaves the mouth). The rig knows this exactly (`head_point`
## in tools/wizard_parts/parts.py); nothing is guessed from the picture.
static func tip_of(weapon: String, anim: String, frame: int) -> Variant:
	if _tips.is_empty():
		_tips = JSON.parse_string(FileAccess.get_file_as_string(DIR + "tips.json"))
	var spots: Array = _tips.get(weapon, {}).get(anim, [])
	if spots.is_empty():
		return null
	var spot: Variant = spots[clampi(frame, 0, spots.size() - 1)]
	return null if spot == null else Vector2(spot[0], spot[1])


## The animation a weapon plays for one of WEAPON_KINDS: its own where it has one, else the shared
## one ("" where there is none to play).
static func weapon_anim(weapon: String, kind: String) -> String:
	var own := "%s_%s" % [kind, weapon]
	return own if (manifest()["animations"] as Dictionary).has(own) else str(WEAPON_KINDS[kind])


static func manifest() -> Dictionary:
	if _manifest.is_empty():
		_manifest = JSON.parse_string(FileAccess.get_file_as_string(DIR + "manifest.json"))
	return _manifest


## True where there is an animation of this name.
static func has(anim: String) -> bool:
	return (manifest()["animations"] as Dictionary).has(anim)


## The file of a slot under a choice of parts, or "" where that choice draws nothing in the slot.
static func layer_path(slot: Dictionary, config: Dictionary) -> String:
	var name: String = slot["name"]
	var values := PackedStringArray()
	for option: String in slot["depends_on"]:
		var val: String = config[option]
		# every boot color (named or custom hex dye) shares the recolorable "boot" sprite
		if option == "boots" and val != "bare":
			val = "boot"
		values.append(val)
	var key := "-".join(values)
	# choices that draw the same picture share a file
	key = (slot.get("alias", {}) as Dictionary).get(key, key)
	if not (slot["variants"] as Array).has(key):
		return ""
	return DIR + name + "/" + key + ".res"


## The 4-color ramp (light, mid, dark, deep) for a palette option and value, or empty if none.
## Also accepts a `#rrggbb` hex string for the custom dye strip (zero art rebuilds).
static func palette_colors(option: String, value: String) -> Array[Color]:
	var out: Array[Color] = []
	if value.begins_with("#") and value.length() == 7:
		var c := Color.html(value)
		return [c.lightened(0.30), c, c.darkened(0.28), c.darkened(0.55)]
	var palettes: Dictionary = manifest().get("palettes", {})
	var table: Dictionary = palettes.get(option, {})
	if not table.has(value):
		return out
	for rgb: Array in table[value]:
		out.append(Color8(int(rgb[0]), int(rgb[1]), int(rgb[2])))
	return out


## The 4-color ramp that recolors `slot_name` for `config`, or empty if the slot is not recolored.
static func slot_palette(slot_name: String, config: Dictionary) -> Array[Color]:
	var map: Dictionary = manifest().get("slot_palette", {})
	if not map.has(slot_name):
		return []
	var opt: String = map[slot_name]
	var value: String = config.get(opt, "")
	if opt == "boots" and value == "bare":
		opt = "skin"
		value = config.get("skin", "")
	return palette_colors(opt, value)


## The frames and palette info of every part of a look's body, back to front.
static func layer_specs(look: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var config := PartsLook.decode(look)
	var magic_slot: String = manifest()["magic"]["slot"]
	for slot: Dictionary in manifest()["slots"]:
		var sname: String = slot["name"]
		if sname == magic_slot:
			continue
		var path := layer_path(slot, config)
		if path != "":
			out.append({"name": sname, "frames": load(path), "palette": slot_palette(sname, config)})
	return out


## The frames of every part of a look's body, back to front.
static func layers(look: String) -> Array[SpriteFrames]:
	var parts: Array[SpriteFrames] = []
	for path: String in _layer_paths(look):
		parts.append(load(path))
	return parts


## Every file a wizard of this look wears, for loading ahead.
static func files(look: String) -> PackedStringArray:
	var paths := _layer_paths(look)
	var config := PartsLook.decode(look)
	if not config.is_empty():
		paths.append(_magic_path(config["weapon"]))
	return paths


static func _layer_paths(look: String) -> PackedStringArray:
	var paths := PackedStringArray()
	var config := PartsLook.decode(look)
	for slot: Dictionary in manifest()["slots"]:
		if slot["name"] == manifest()["magic"]["slot"]:
			continue
		var path := layer_path(slot, config)
		if path != "":
			paths.append(path)
	return paths


static func _magic_path(weapon: String) -> String:
	return DIR + "magic/" + weapon + ".res"


## The magic layer of a weapon: the gem, its glow and every effect, in key grays (see
## magic_ramp.gdshader).
static func magic(weapon: String) -> SpriteFrames:
	return load(_magic_path(weapon))


## Every animation with its length, speed and looping, and no pictures: what the body of a wizard
## made of parts plays while its parts follow it.
static func clock() -> SpriteFrames:
	if _clock == null:
		_clock = SpriteFrames.new()
		_clock.remove_animation("default")
		for anim: String in manifest()["animations"]:
			var spec: Dictionary = manifest()["animations"][anim]
			_clock.add_animation(anim)
			_clock.set_animation_speed(anim, spec["fps"])
			_clock.set_animation_loop(anim, spec["loop"])
			for k in int(spec["count"]):
				_clock.add_frame(anim, null)
	return _clock


## The ramp of four colors that turns the magic layer's key grays into a color: nearly white at the
## heart of a glow, down to a deep shade at its edge.
## (The one formula the art was made with: see docs/handoff/19_character_creator.md.)
static func ramp(color: Color) -> Array[Color]:
	return [color.lerp(Color.WHITE, 0.75), color.lerp(Color.WHITE, 0.35), color,
		Color(color.r * 0.5, color.g * 0.5, color.b * 0.5)]
