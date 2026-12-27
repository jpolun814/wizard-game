class_name PixelArt

## The size and frame count of each strip in art/fx. The effects' lines are the ones
## tools/make_effect_art.py prints (tornado and portal: their own tools).
## CHARACTERS: each one's frame size in pixels, and the box around its body measured from its anchor
## (the
## bottom middle of the frame). FX: each effect strip's frame size and count.

const CHARACTERS := {
	"skeleton": {"size": Vector2(114, 79), "body": Rect2(-12.0, -58.0, 31.0, 58.0)},
	"goblin": {"size": Vector2(72, 48), "body": Rect2(-10.0, -36.0, 20.0, 36.0)},
	"golem": {"size": Vector2(152, 112)},  # (its body, and the bear's, is FormBody's)
	"giant": {"size": Vector2(292, 192), "body": Rect2(-46.2, -184.0, 100.0, 184.0)},
	"knight": {"size": Vector2(182, 76), "body": Rect2(-13.7, -64.0, 22.0, 64.0)},
	"bear": {"size": Vector2(150, 112)},
}

const FX := {
"fire_32": {"size": Vector2(14, 32), "frames": 8},
	"fire_32_b": {"size": Vector2(14, 32), "frames": 8},
	"fire_40": {"size": Vector2(16, 40), "frames": 8},
	"fire_40_b": {"size": Vector2(16, 40), "frames": 8},
	"fire_48": {"size": Vector2(20, 48), "frames": 8},
	"fire_48_b": {"size": Vector2(20, 48), "frames": 8},
	"fire_56": {"size": Vector2(22, 56), "frames": 8},
	"fire_56_b": {"size": Vector2(22, 56), "frames": 8},
	"fire_64": {"size": Vector2(26, 64), "frames": 8},
	"fire_64_b": {"size": Vector2(26, 64), "frames": 8},
	"fire_80": {"size": Vector2(32, 80), "frames": 8},
	"fire_80_b": {"size": Vector2(32, 80), "frames": 8},
	"fire_96": {"size": Vector2(38, 96), "frames": 8},
	"fire_96_b": {"size": Vector2(38, 96), "frames": 8},
	"fire_112": {"size": Vector2(44, 112), "frames": 8},
	"fire_112_b": {"size": Vector2(44, 112), "frames": 8},
	"fire_124": {"size": Vector2(50, 124), "frames": 8},
	"fire_124_b": {"size": Vector2(50, 124), "frames": 8},
	"fire_wall": {"size": Vector2(84, 154), "frames": 8},
	"ember": {"size": Vector2(7, 9), "frames": 1},
	"fireball": {"size": Vector2(64, 32), "frames": 9},
	"magic_bolt": {"size": Vector2(32, 32), "frames": 6},
	"laser_bolt": {"size": Vector2(96, 20), "frames": 4},
	"blast_ring": {"size": Vector2(64, 64), "frames": 8},
	"dark_orb_16": {"size": Vector2(16, 16), "frames": 6},
	"dark_orb_32": {"size": Vector2(32, 32), "frames": 6},
	"dark_orb_48": {"size": Vector2(48, 48), "frames": 6},
	"wind_bolt": {"size": Vector2(32, 32), "frames": 6},
	"shield": {"size": Vector2(96, 96), "frames": 6},
	"shield_bear": {"size": Vector2(132, 132), "frames": 6},
	"shield_golem": {"size": Vector2(156, 156), "frames": 6},
	"vortex": {"size": Vector2(300, 300), "frames": 24},
	"ring": {"size": Vector2(120, 120), "frames": 15},
	"rocket": {"size": Vector2(48, 20), "frames": 4},
	"firework_burst": {"size": Vector2(220, 220), "frames": 14},
	"blast_small": {"size": Vector2(64, 64), "frames": 8},
	"lightning_100": {"size": Vector2(50, 100), "frames": 7},
	"lightning_140": {"size": Vector2(70, 140), "frames": 7},
	"lightning_200": {"size": Vector2(100, 200), "frames": 7},
	"lightning_300": {"size": Vector2(150, 300), "frames": 7},
	"lightning_440": {"size": Vector2(220, 440), "frames": 7},
	"ice_burst_100": {"size": Vector2(100, 100), "frames": 24},
	"ice_burst_200": {"size": Vector2(200, 200), "frames": 24},
	"bubbles": {"size": Vector2(56, 40), "frames": 32},
	"tornado": {"size": Vector2(288, 288), "frames": 60},
	"portal_purple": {"size": Vector2(128, 128), "frames": 24},
}
