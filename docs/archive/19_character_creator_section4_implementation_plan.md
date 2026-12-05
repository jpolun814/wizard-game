# Cut from 19_character_creator.md on 2026-12-04: the implementation plan (built long ago)

## 4. Implementation plan in the game

### 4.1 Put the files in the project

- (Done.) The sheets are in `art_source/parts_sheets/` and made into `res://art/parts/` by `atlas.py` and `tools/make_part_frames.gd`;
  the shader is `res://scripts/fx/magic_ramp.gdshader`. `python tools/wizard_parts/rebuild_all.py` redoes all of it.
- **Import settings for the sheets:** they are read as images to blend, not drawn directly, so import them **lossless**,
  **no mipmaps**, not VRAM-compressed (compression would break the exact key grays of `magic`). Check the `.import` files
  after the first editor scan. (Or load them with `Image.load_from_file()` from a non-imported folder; but exported builds
  need them imported, so prefer import + `Texture2D.get_image()`.)
- Record the provenance in `docs/handoff/04_art_and_assets.md` (section 2 above).

### 4.2 How a custom wizard is named: the look string

The game already passes a wizard's look around everywhere as one `String` (`wizard.look`, `GameSettings "look"`,
`Net.look_of()`, `Net._said_style` RPC, `match_end` / epilogue, the arena's seats). The least invasive design is to **keep
that plumbing and encode the whole config in the look string**:

```
"parts:1:" + values joined with "." in the manifest's option order
e.g. "parts:1:tan.coat.blue.short.auburn.short.auburn.wide.blue.staff_orb"
order: skin.outfit.color.hair.hair_color.beard.beard_color.hat.hat_color.weapon
```

The `1` is a format version (add options later without breaking saved looks). Write one helper (suggested: a new
`scripts/wizard/parts_look.gd`, `class_name PartsLook`) with `encode(config) -> String`, `decode(look) -> Dictionary`
(empty if invalid), `is_parts(look) -> bool`, `random_config(rng) -> Dictionary` and `default_config()`. Validate every value
against `manifest.options`, because a look arrives over the network.

**Default config** (what a new player starts with, and must not resemble the sample wizard): the test character,
`tan.coat.blue.short.auburn.short.auburn.wide.blue.staff_orb`.

### 4.3 Building the frames: a `PartFrames` builder (new file, next to `char_frames.gd`)

Sketch (adapt to the codebase's style; it is not tested in the game):

```gdscript
class_name PartFrames
## Builds a custom wizard's animations by stacking the part sheets in res://art/parts (see manifest.json).
## Built once per look string and shared by everyone wearing that look, like CharFrames.

const DIR := "res://art/parts/"
static var _manifest: Dictionary
static var _body_cache := {}   # look -> SpriteFrames (all slots but magic)
static var _magic_cache := {}  # weapon -> SpriteFrames (the magic layer)

static func manifest() -> Dictionary:
	if _manifest.is_empty():
		_manifest = JSON.parse_string(FileAccess.get_file_as_string(DIR + "manifest.json"))
	return _manifest

static func _sheet_path(slot: Dictionary, config: Dictionary) -> String:
	var name: String = slot["name"]
	var key: String
	if name == "hat" and (config["hat"] == "none" or config["hat"] == "circlet"):
		key = config["hat"]
	else:
		var values: PackedStringArray = []
		for option: String in slot["depends_on"]:
			values.append(config[option])
		key = "-".join(values)
	if not (slot["variants"] as Array).has(key):
		return ""  # this choice draws nothing in this slot
	return DIR + name + "/" + key + ".png"

static func body(look: String) -> SpriteFrames:
	if _body_cache.has(look):
		return _body_cache[look]
	var config := PartsLook.decode(look)
	var m := manifest()
	var size: Array = m["sheet_size"]
	var sheet := Image.create(int(size[0]), int(size[1]), false, Image.FORMAT_RGBA8)
	for slot: Dictionary in m["slots"]:
		if slot["name"] == m["magic"]["slot"]:
			continue
		var path := _sheet_path(slot, config)
		if path == "":
			continue
		var part := (load(path) as Texture2D).get_image()
		part.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i.ZERO)
	var frames := _cut(ImageTexture.create_from_image(sheet))
	_body_cache[look] = frames
	return frames

static func magic(weapon: String) -> SpriteFrames:
	if not _magic_cache.has(weapon):
		_magic_cache[weapon] = _cut(load(DIR + "magic/" + weapon + ".png"))
	return _magic_cache[weapon]

static func _cut(texture: Texture2D) -> SpriteFrames:
	var m := manifest()
	var w: int = m["frame_size"][0]
	var h: int = m["frame_size"][1]
	var cols: int = m["columns"]
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for anim: String in m["animations"]:
		var a: Dictionary = m["animations"][anim]
		frames.add_animation(anim)
		frames.set_animation_speed(anim, a["fps"])
		frames.set_animation_loop(anim, a["loop"])
		for k in range(int(a["start"]), int(a["start"]) + int(a["count"])):
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2((k % cols) * w, (k / cols) * h, w, h)
			frames.add_frame(anim, atlas)
	return frames
```

Notes:
- **fps/loop:** the manifest copies `wizard.gd ANIMATIONS` for the core 8 (`cast` loops at 8, `release` once at 16, and so on).
  If the game wants different speeds, override them in code like `ANIMATIONS` does now; don't edit the manifest by hand.
- **Memory:** one composed sheet is 2286 x 3726 RGBA = about 34 MB of texture. A match with 8 different custom wizards
  is about 270 MB. If that's too much: cache by look (identical looks share), drop cached sheets after a match, or
  build only the core 8 animations eagerly and the rest when first played (blend only those rows: frames 0-44 are the
  core 8). The magic sheets are shared per weapon (5 at most).
- **Building is a one-time cost** per look (16 blends of a 2286 x 3726 image). Do it when the look is chosen or the
  match loads, not mid-fight. Clients build the other players' looks from the string they received.

### 4.4 Dressing the wizard (`scripts/wizard/wizard.gd -> dress()`)

Now: `look == "wizard"` uses `art/chars/wizard`, otherwise `Mob.KINDS[look]`. Add a branch first:

```gdscript
if PartsLook.is_parts(look) and not bear.on:
	_sprite.sprite_frames = PartFrames.body(look)
	_sprite.scale = Vector2.ONE
	_sprite.offset = Vector2(0, -PixelArt.CHARACTERS["wizard"]["size"].y * 0.5)
	_art = "parts"
	_magic_sprite.sprite_frames = PartFrames.magic(PartsLook.decode(look)["weapon"])
	_magic_sprite.visible = true
	...
```

- **The magic sprite:** add a child `AnimatedSprite2D` (`_magic_sprite`) above `_sprite`, with the same offset and
  `flip_h`, and a `ShaderMaterial` using `magic_ramp.gdshader`. Every frame, in `_animate()`, copy the body's animation and
  frame into it (`_magic_sprite.animation = _sprite.animation; _magic_sprite.frame = _sprite.frame;` and the same
  `speed_scale`/pause handling, so frozen stays frozen). Hide it for the old looks and the bear. Apply the same
  `modulate` (hit flash, blink, Sneak fade) and the `keep` cut (stuck in the ground) as the body, or it will show alone.
- **Color the magic from the spell (the game's job, at runtime):** the possible magic colors are exactly the game's
  **7 schools**, `SpellData.SCHOOL_COLORS` (Fire, Water, Air, Earth, Flora, Shadow, Blood). The wizard already has
  `cast_color` (the school being drawn). Turn that one color into the shader's four with **exactly this formula** (it is
  the one the art session used for `manifest.magic.example_spells` and `art_source/wizard_parts_preview/gifs/spell_colors.gif`, so the game will match):
  ```gdscript
  static func magic_ramp(c: Color) -> Array[Color]:
  	return [c.lerp(Color.WHITE, 0.75), c.lerp(Color.WHITE, 0.35), c, Color(c.r * 0.5, c.g * 0.5, c.b * 0.5)]
  # material.set_shader_parameter("near_white", r[0]); ("light", r[1]); ("mid", r[2]); ("deep", r[3])
  ```
  If a school color ever changes in `spell_data.gd`, nothing in the art needs rebuilding; only
  `tools/wizard_parts/parts.py SCHOOL_COLORS` (used for the preview GIFs) should be kept in step.
  When no spell is being cast, use the last spell's school, or the player's most-used school, for the idle gem glow. Some frames
  carry non-spell effects in this layer (the dazed stars, the thaw ice shards, the clap shockwave): set a fitting ramp
  for those animations (yellow for dazed, pale blue for thaw/frozen). The key grays are 236 / 190 / 128 / 70 (pure white
  255 stays white); the shader's thresholds are written for exactly those, so keep the sheets lossless.
- **The body material** (`wizard_body.gdshader`) still applies: `keep`, `obsidian` and `aura` work as before. **Turn the
  robe/trim recolor off** for parts looks: there is no `WizardLook.GROUPS` entry, so make `WizardLook.paint()` set the
  groups to hue -1 for a parts look (and ignore `palette`). The outfit color comes from the parts.
- `WizardLook.scale_of()` must return 1.0 for a parts look; `WizardLook.is_look()` must accept a valid parts string
  (this is what `Net.look_of()` and `Net._said_style` use to validate, so network play keeps working).
- **Bear (Wild Shape)** keeps its own art, as now.

### 4.5 Every place that reads a look (all need the parts branch)

Found by `grep -rn "art/chars\|\.look\b\|is_look\|PixelArt.CHARACTERS" scripts`:

| File | What to do |
|---|---|
| `scripts/wizard/wizard_look.gd` | `is_look`, `scale_of`, `paint`, `swatch`, `jump_sound`, `hurt_sound` handle parts strings (the voice is a look option again, four recordings, 2026-11-19). The 7 old looks can stay as presets or be retired; ask the owner. |
| `scripts/core/net.gd` | `look_of` / `_said_style` validate through `WizardLook.is_look`. `rival_look(seat)` chooses a brain's look: give brains `PartsLook.encode(PartsLook.random_config(rng_seeded_by_seat))` so AI wizards are varied too (and never two alike). |
| `scripts/core/game_settings.gd` | `"look"` already stores a String: the parts string fits. `"palette"` becomes unused for parts looks. |
| `scripts/wizard/wizard.gd` | `dress()`, `_animate()` (section 7), the magic sprite. |
| `scripts/wizard/char_frames.gd` | unchanged; `PartFrames` sits beside it. |
| `scripts/screens/likeness_panel.gd` | becomes the creator UI (section 6). Its portraits load `art/chars/<look>/idle_0.png`; for parts, show frame 0 of `PartFrames.body(look)`'s `idle`. |
| `scripts/spells/decoy.gd` | builds the caster's frames with `CharFrames`: use `PartFrames.body(look)` for a parts look (and the magic sprite, or none). |
| `scripts/screens/epilogue.gd`, `scripts/arena/match_end.gd` | the winner's look/palette are passed along: the parts string just works once the epilogue builds frames through the same branch. |
| `scripts/screens/intro.gd` | the intro's eight wizards are fixed old looks; fine to leave, or swap in parts presets. |
| `scripts/screens/menu.gd` | loads `art/chars/wizard/idle_*.png` for the menu figure; leave, or show the player's own look. |
| `scripts/arena/insight_tip.gd` | checks `Mob.KINDS.has(look)`, which is false for parts: fine. |
| `tests/checks/intro_check.gd`, `tests/checks/likeness_check.gd`, `tests/looks/look_palettes.gd` | assume `res://art/chars/<look>/`; update them for parts looks, and add the checks in section 9. |

### 4.6 Network

Only the look string travels (as now, through `_said_style(look, palette)`). Each machine builds the frames locally from
the same files, so every machine sees the same pixels. `shown_anim` already carries the animation name to the other
machines (`_animate()` sets it); the new animation names travel the same way. **A likeness (`is_likeness()`) plays
`shown_anim`**, so the other machines need the new animations too, which they have, since every parts look has all 46.
Old looks don't: see the fallback in section 7.3.

---
