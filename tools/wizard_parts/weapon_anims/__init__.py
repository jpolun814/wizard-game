"""The animations that belong to one weapon each: one file per weapon, and every file owns its own code. Where two weapons move alike, the code is
copied into both files and NOT shared (owner, 2026-11-28), so that one can be changed later without touching the other.

A file's ANIMS lists rows like poses_extra.EXTRA: (name, frames, pose function, fps, loop). The game finds them by name, with no table:
    lift_<weapon>     once, as the drawing of a spell begins (may be left out)
    draw_<weapon>     the loop while a spell is drawn, in place of "cast"
    release_<weapon>  once, as the spell goes off, in place of "release" (a spell with a casting style of its own keeps that: scripts/wizard/cast_styles.gd)
A weapon with no file plays the shared "cast" and "release"."""
from . import athame, bare_hands, bone_flute, book, candelabra, censer, classic_wand, lightsaber, orb_hand, rapier, scythe, tarot_fan, wand

ANIMS = (tarot_fan.ANIMS + athame.ANIMS + rapier.ANIMS + lightsaber.ANIMS + book.ANIMS
         + censer.ANIMS + bare_hands.ANIMS + candelabra.ANIMS + bone_flute.ANIMS
         + wand.ANIMS + classic_wand.ANIMS + orb_hand.ANIMS + scythe.ANIMS)
