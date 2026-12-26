"""Which file of which source pack each of the early sounds was copied from. A record only: it writes nothing.

The downloads folder held the unzipped sound packs listed in art/CREDITS.md (the OpenGameArt sound packs). Each name here
was one shared sound. Since every sound has one owner (audio/<owner>__<event>, see docs/handoff/05_audio.md) each was copied
to several owners, and many of those have been given other sounds since, so copying these names again would only add files
nothing plays. The pixel art (characters, levels, spell effects) is built by tools/prepare_gothic_art.py.
"""

import sys


# Sound name as it was -> file in the downloads folder.
SOUNDS = {
    "cast_fire": "oga/80-CC0-RPG-SFX_0/spell_fire_04.ogg",
    "fire_hit": "oga/80-CC0-RPG-SFX_0/spell_fire_07.ogg",
    "volcano": "oga/105016__julien-matthey__jm-fx-fireball-01.wav",
    "stones_1": "oga/80-CC0-RPG-SFX_0/stones_01.ogg",
    "stones_2": "oga/80-CC0-RPG-SFX_0/stones_02.ogg",
    "stones_3": "oga/80-CC0-RPG-SFX_0/stones_04.ogg",
    "summon": "oga/magical_6_0.ogg",
    "cast_ice": "oga/icespells/ice.wav",
    "ice_shatter_1": "oga/100-CC0-SFX_0/glass_01.ogg",
    "ice_shatter_2": "oga/100-CC0-SFX_0/glass_02.ogg",
    "ice_shatter_3": "oga/100-CC0-SFX_0/glass_03.ogg",
    "freeze": "oga/freeze.wav",
    "barrier": "scifi/Audio/forceField_002.ogg",
    "gravity": "oga/magical_4.ogg",
    "thunder": "oga/sfx_100_v2/sfx100v2_thunder_01.ogg",
    "explosion": "oga/100-CC0-SFX_0/explosion.ogg",
    "misfire": "oga/100-CC0-SFX_0/weird_03.ogg",
    "mob_hurt_1": "oga/80-CC0-creature-SFX_0/hurt_01.ogg",
    "mob_hurt_3": "oga/80-CC0-creature-SFX_0/hurt_01.ogg",
    "mob_die_1": "oga/80-CC0-RPG-SFX_0/creature_die_01.ogg",
    "mob_die_2": "oga/80-CC0-creature-SFX_0/monster_05.ogg",
    "mob_shoot": "platformer/Sounds/sfx_throw.ogg",
    "player_hurt": "platformer/Sounds/sfx_hurt.ogg",
    "portal_open": "oga/magical_3.ogg",
    "portal_enter": "oga/magical_1_0.ogg",
    "book_open": "rpg_audio/Audio/bookOpen.ogg",
    "book_close": "rpg_audio/Audio/bookClose.ogg",
    "page_1": "oga/80-CC0-RPG-SFX_0/book_04.ogg",
    "page_2": "rpg_audio/Audio/bookFlip2.ogg",
    "game_over": "oga/100-CC0-SFX_0/gong_01.ogg",
    "ui_click": "ui_sounds/Audio/click_001.ogg",
}


if __name__ == "__main__":
    sys.exit("prepare_art.py: SOUNDS is a record of where sounds came from; it writes nothing.")
