# Interface theme (owner, 2026-11-20: the buttons, bars and boxes looked flat next to the world and the menu book)

**Done: the game's interface is our own skin** (`ui/theme_gothic.tres`, set as `gui/theme/custom`). It replaced the AbyssOwl pack (2026-12-17) because every picture in the interface is now drawn by our own script, `tools/make_ui_skin.py`. Five skins were tried earlier; the owner chose the dark gothic look and the rest were removed.

## How it is made

`python -I tools/make_ui_skin.py` draws every piece into `art/ui/skins/gothic/*.png` and writes `ui/theme_gothic.tres`: the game's own `ui/theme.tres` (fonts, colors, type variations) with these replaced by textured styles. The look was approved on the button (2026-12-17):

- **Buttons** (`Choice`, `Back`, `OptionButton`): a convex silver-rimmed bow with a violet gem and silver scrolls at each end; the dark violet plate fills the whole curved shape.
- **Panels** (`Plate`, `Parchment`, `Chant`, `Hint`): a violet (parchment for the controls sheet) plate with a double silver rule and corner scrolls.
- **Small pieces** (fields, dropdowns, bars, check boxes, slider): silver-rimmed dark boxes with a violet gem where there is one.

The new pieces are drawn at 1x (one art pixel is one world pixel), finer than the 2x the rest of the UI art uses; the owner approved the button at this size. Drawing them at 2x is the owner's call. A new screen takes the look by using one of the type variations in `ui/theme.tres`; a panel built in code
with a `StyleBoxFlat` will not (that is how the pause sheet, settings plate, chant box and tutorial hints were moved onto the theme).

Pictures of every screen under a theme: `godot --path . --audio-driver Dummy tests/looks/ui_look.tscn -- theme=project out=DIR` (`theme=res://ui/other.tres` merges another theme over the project's).

## Not skinned yet

Enemy health bars (`scripts/creatures/mob.gd`), the Library's shelf ribbons, key caps. The F1 debug panel stays plain on purpose; the menu book and
the spellbook are their own art and are left alone.
